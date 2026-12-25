// sw-bat (2026-12-25): read-only battery health reader. psm getters, ts temperatures and MAX17050 fuel-gauge
// register READS over i2c (register pointer sent, two bytes read: the same command list as the Status Monitor overlay
// and ps2_switch_power.inl's fgRead). No register of the fuel gauge or the charger is written, no psm setter is called.
// Writes sdmc:/switch/0swbat/bat.txt (one snapshot, 30 one-second current / voltage samples, a second snapshot), then
// keeps showing the values until it is closed from HOME (or + is pressed).
#include <stdarg.h>
#include <stdio.h>
#include <sys/stat.h>
#include <string.h>
#include <switch.h>

#define NSAMPLES 30
static const double kMaPerLsb = 1.5625 / (5.0 * 1.99993); // 5 mOhm sense resistor, CGAIN 1.99993 (Switch board)
static const double kMvPerLsb = 0.625 / 8.0;               // VCELL bits 15:3, 0.625 mV
static FILE *g_log;

static void out(const char *fmt, ...) __attribute__((format(printf, 1, 2)));
static void out(const char *fmt, ...)
{
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    printf("%s", buf);
    if (g_log)
        fputs(buf, g_log), fflush(g_log);
}

static bool fgRead(u8 reg, u16 *val)
{
    struct { u8 send, sendLength, sendData, receive, receiveLength; } cmd = {
        (u8)(0u | (I2cTransactionOption_Start << 6)), 1u, reg, (u8)(1u | (I2cTransactionOption_All << 6)), 2u};
    I2cSession s;
    if (R_FAILED(i2cOpenSession(&s, I2cDevice_Max17050)))
        return false;
    u16 v = 0;
    Result rc = i2csessionExecuteCommandList(&s, &v, sizeof(v), &cmd, sizeof(cmd));
    i2csessionClose(&s);
    if (R_FAILED(rc))
        return false;
    *val = v;
    return true;
}

static float tsTemp(u32 code)
{
    TsSession s;
    float t = -999.0f;
    if (R_SUCCEEDED(tsOpenSession(&s, code)))
    {
        if (R_FAILED(tsSessionGetTemperature(&s, &t)))
            t = -999.0f;
        tsSessionClose(&s);
    }
    return t;
}

static const struct { u8 reg; const char *name; } kRegs[] = {
    {0x00, "Status"}, {0x05, "RepCap"}, {0x06, "RepSOC"}, {0x07, "Age"}, {0x08, "Temp"}, {0x09, "VCELL"},
    {0x0A, "Current"}, {0x0B, "AvgCurrent"}, {0x0D, "SOCMix"}, {0x0E, "SOCAV"}, {0x0F, "RemCapMix"},
    {0x10, "FullCAP"}, {0x11, "TTE"}, {0x16, "AvgTA"}, {0x17, "Cycles"}, {0x18, "DesignCap"}, {0x19, "AvgVCELL"},
    {0x1A, "MaxMinTemp"}, {0x1B, "MaxMinVolt"}, {0x1C, "MaxMinCurr"}, {0x1D, "Config"}, {0x1E, "ICHGTerm"},
    {0x1F, "RemCapAV"}, {0x21, "Version"}, {0x23, "FullCAPNom"}, {0x2E, "CGAIN"}, {0x35, "FullCAP0"},
    {0x3C, "V_empty"}, {0xFB, "VFOCV"}, {0xFF, "VFSOC"}};
#define NREGS (sizeof(kRegs) / sizeof(kRegs[0]))

static void snapshot(const char *tag)
{
    u64 t = armTicksToNs(armGetSystemTick()) / 1000000ull;
    out("=== snapshot %s (uptime %llu ms)\n", tag, (unsigned long long)t);
    u32 pct = 0;
    double raw = -1, age = -1;
    PsmChargerType ch = 0;
    PsmBatteryVoltageState vs = 0;
    bool enough = false, chgEn = false;
    out("psm pct rc=%x %u %%\n", psmGetBatteryChargePercentage(&pct), pct);
    out("psm raw rc=%x %.3f %%\n", psmGetRawBatteryChargePercentage(&raw), raw);
    out("psm age rc=%x %.3f %%\n", psmGetBatteryAgePercentage(&age), age);
    out("psm charger rc=%x %d  vstate rc=%x %d\n", psmGetChargerType(&ch), (int)ch, psmGetBatteryVoltageState(&vs), (int)vs);
    out("psm enoughPower rc=%x %d  chargingEnabled rc=%x %d\n", psmIsEnoughPowerSupplied(&enough), enough,
        psmIsBatteryChargingEnabled(&chgEn), chgEn);
    PsmBatteryChargeInfoFields f;
    memset(&f, 0, sizeof(f));
    Result rc = psmGetBatteryChargeInfoFields(&f);
    out("psm info rc=%x: in_lim %u mA boost_lim %u mA fastchg_lim %u mA chg_v_lim %u mV charger %d hiz %u charging %d "
        "temp %.3f C rawcharge %.3f %% vavg %u mV age %.3f %% role %u usbtype %u chg_in_v %u mV chg_in_i %u mA fast %d\n",
        rc, f.input_current_limit, f.boost_mode_current_limit, f.fast_charge_current_limit, f.charge_voltage_limit,
        (int)f.charger_type, f.hi_z_mode, f.battery_charging, f.temperature_celcius / 1000.0,
        f.battery_charge_percentage / 1000.0, f.battery_charge_milli_voltage, f.battery_age_percentage / 1000.0,
        f.usb_power_role, f.usb_charger_type, f.charger_input_voltage_limit, f.charger_input_current_limit,
        f.fast_battery_charging);
    out("ts soc(ext) %.1f C  pcb(int) %.1f C\n", tsTemp(TsDeviceCode_LocationExternal), tsTemp(TsDeviceCode_LocationInternal));
    u16 v[NREGS];
    bool okr[NREGS];
    for (size_t i = 0; i < NREGS; ++i)
    {
        v[i] = 0;
        okr[i] = fgRead(kRegs[i].reg, &v[i]);
        out("fg 0x%02X %-10s %s 0x%04X (%u)\n", kRegs[i].reg, kRegs[i].name, okr[i] ? "ok " : "ERR", v[i], v[i]);
    }
    // decoded (MAX17050 datasheet LSBs; capacities with the Switch's /2 convention = 5 mOhm x CGAIN 2)
#define R(n) v[n]
    out("decoded: RepCap %.0f mAh, RepSOC %.2f %%, Age %.2f %%, Temp %.2f C, VCELL %.4f V, Current %+.1f mA, "
        "AvgCurrent %+.1f mA, FullCAP %.0f mAh, FullCAPNom %.0f mAh, FullCAP0 %.0f mAh, DesignCap %.0f mAh, "
        "Cycles %.2f, TTE %.0f s, AvgVCELL %.4f V, RemCapMix %.0f mAh, RemCapAV %.0f mAh, VFOCV %.4f V, VFSOC %.2f %%\n",
        R(1) / 2.0, R(2) / 256.0, R(3) / 256.0, (s16)R(4) / 256.0, R(5) * kMvPerLsb / 1000.0, (s16)R(6) * kMaPerLsb,
        (s16)R(7) * kMaPerLsb, R(11) / 2.0, R(24) / 2.0, R(26) / 2.0, R(15) / 2.0, R(14) / 100.0, R(12) * 5.625,
        R(16) * kMvPerLsb / 1000.0, R(10) / 2.0, R(22) / 2.0, R(28) * kMvPerLsb / 1000.0, R(29) / 256.0);
    out("decoded: MaxMinTemp max %d min %d C, MaxMinVolt max %.2f min %.2f V, MaxMinCurr max %+.0f min %+.0f mA\n",
        (s8)(R(17) >> 8), (s8)(R(17) & 0xFF), (R(18) >> 8) * 0.02, (R(18) & 0xFF) * 0.02,
        (s8)(R(19) >> 8) * 0.4 / 0.005 / 1.99993, (s8)(R(19) & 0xFF) * 0.4 / 0.005 / 1.99993);
#undef R
}

int main(int argc, char **argv)
{
    (void)argc, (void)argv;
    consoleInit(NULL);
    padConfigureInput(1, HidNpadStyleSet_NpadStandard);
    PadState pad;
    padInitializeDefault(&pad);
    mkdir("sdmc:/switch/0swbat", 0777);
    g_log = fopen("sdmc:/switch/0swbat/bat.txt", "w");
    out("sw-bat battery reader (read only)\n");
    out("psmInitialize rc=%x i2cInitialize rc=%x tsInitialize rc=%x\n", psmInitialize(), i2cInitialize(), tsInitialize());
    consoleUpdate(NULL);
    snapshot("A");
    consoleUpdate(NULL);
    for (int i = 0; i < NSAMPLES; ++i)
    {
        u16 c = 0, a = 0, vc = 0, av = 0;
        bool ok = fgRead(0x0A, &c) && fgRead(0x0B, &a) && fgRead(0x09, &vc) && fgRead(0x19, &av);
        out("s%02d %s cur %+.1f mA avg %+.1f mA vcell %.4f V avg %.4f V\n", i, ok ? "ok" : "ERR", (s16)c * kMaPerLsb,
            (s16)a * kMaPerLsb, vc * kMvPerLsb / 1000.0, av * kMvPerLsb / 1000.0);
        consoleUpdate(NULL);
        svcSleepThread(1000000000ll);
    }
    snapshot("B");
    out("DONE\n");
    if (g_log)
        fclose(g_log), g_log = NULL;
    consoleUpdate(NULL);
    while (appletMainLoop())
    {
        padUpdate(&pad);
        if (padGetButtonsDown(&pad) & HidNpadButton_Plus)
            break;
        consoleUpdate(NULL);
        svcSleepThread(50000000ll);
    }
    tsExit();
    i2cExit();
    psmExit();
    consoleExit(NULL);
    return 0;
}
