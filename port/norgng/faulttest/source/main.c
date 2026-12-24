// nor-gng (docs/optimize-plan.md s. 13.8): console fault-resume test, a standalone NRO (hbmenu), touches nothing but
// its own file sdmc:/switch/0norgng/result.txt. A heap page is made read-only (svcSetMemoryPermission), written, the
// data abort caught by entry.s (unprotect + resume), the store checked; per fault the cost in ticks (19.2 MHz).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <switch.h>

volatile u8 *g_ngPage = NULL;
volatile u64 g_ngFaults = 0;
volatile u32 g_ngLastRc = 0;
u64 g_ngSave[9];
volatile u64 g_ngPost = 0; // v2: OR of x9-x17 right after the handler's svcSetMemoryPermission

#define N_FAULTS 20000
static u32 tFault[N_FAULTS], tProt[N_FAULTS], tPair[N_FAULTS];

static int cmpU32(const void *a, const void *b) { u32 x = *(const u32 *)a, y = *(const u32 *)b; return x < y ? -1 : x > y; }
static double us(u64 ticks) { return ticks * 1e6 / 19200000.0; }
static void stats(FILE *f, const char *name, u32 *v, int n)
{
    u64 sum = 0;
    for (int i = 0; i < n; ++i) sum += v[i];
    qsort(v, n, sizeof(u32), cmpU32);
    fprintf(f, "%s: n=%d mean=%.2f us median=%.2f p10=%.2f p90=%.2f p99=%.2f max=%.2f\n", name, n, us(sum) / n, us(v[n / 2]),
            us(v[n / 10]), us(v[n * 9 / 10]), us(v[n * 99 / 100]), us(v[n - 1]));
    printf("%s: mean %.2f us median %.2f p99 %.2f\n", name, us(sum) / n, us(v[n / 2]), us(v[n * 99 / 100]));
}
// registers / flags / a NEON register around a faulting store: 0 when all survived
static u64 regCheck(volatile u32 *p)
{
    u64 bad;
    __asm__ volatile(
        "mov x9, #0x1111\n mov x10, #0x2222\n mov x11, #0x3333\n mov x12, #0x4444\n mov x13, #0x5555\n"
        "mov x14, #0x6666\n mov x15, #0x7777\n mov x19, #0x8888\n mov x28, #0x9999\n"
        "movi v0.16b, #0x5a\n movi v31.16b, #0xa5\n"
        "mov x16, #1\n cmp x16, #2\n"          // N=1 Z=0 C=0 V=0
        "str w16, [%1]\n"                     // the faulting store
        "cset x17, lt\n"                      // 1 if the flags survived
        "eor x17, x17, #1\n"
        "mov x16, #0x1111\n eor x16, x9, x16\n orr x17, x17, x16\n"
        "mov x16, #0x2222\n eor x16, x10, x16\n orr x17, x17, x16\n"
        "mov x16, #0x3333\n eor x16, x11, x16\n orr x17, x17, x16\n"
        "mov x16, #0x4444\n eor x16, x12, x16\n orr x17, x17, x16\n"
        "mov x16, #0x5555\n eor x16, x13, x16\n orr x17, x17, x16\n"
        "mov x16, #0x6666\n eor x16, x14, x16\n orr x17, x17, x16\n"
        "mov x16, #0x7777\n eor x16, x15, x16\n orr x17, x17, x16\n"
        "mov x16, #0x8888\n eor x16, x19, x16\n orr x17, x17, x16\n"
        "mov x16, #0x9999\n eor x16, x28, x16\n orr x17, x17, x16\n"
        "umov x16, v0.d[0]\n mov x9, #0x5a5a\n movk x9, #0x5a5a, lsl 16\n movk x9, #0x5a5a, lsl 32\n movk x9, #0x5a5a, lsl 48\n eor x16, x16, x9\n orr x17, x17, x16\n"
        "umov x16, v31.d[1]\n mov x9, #0xa5a5\n movk x9, #0xa5a5, lsl 16\n movk x9, #0xa5a5, lsl 32\n movk x9, #0xa5a5, lsl 48\n eor x16, x16, x9\n orr x17, x17, x16\n"
        "mov %0, x17\n"
        : "=r"(bad)
        : "r"(p)
        : "x9", "x10", "x11", "x12", "x13", "x14", "x15", "x16", "x17", "x19", "x28", "v0", "v31", "cc", "memory");
    return bad;
}

int main(int argc, char *argv[])
{
    consoleInit(NULL);
    printf("nor-gng fault-resume test\n");
    consoleUpdate(NULL);
    FILE *f = fopen("sdmc:/switch/0norgng/result.txt", "w");
    if (!f) f = stdout;
    u8 *block = aligned_alloc(0x1000, 0x3000); // the middle page: no allocator data on it
    u8 *page = block + 0x1000;
    memset(block, 0, 0x3000);
    u32 cpuHz = 0;
    if (R_SUCCEEDED(clkrstInitialize()))
    {
        ClkrstSession s;
        if (R_SUCCEEDED(clkrstOpenSession(&s, PcvModuleId_CpuBus, 3)))
            clkrstGetClockRate(&s, &cpuHz), clkrstCloseSession(&s);
        clkrstExit();
    }
    AppletOperationMode mode = appletGetOperationMode();
    fprintf(f, "cpu_hz=%u op_mode=%d (0 handheld, 1 docked) applet_type=%d page=%p\n", cpuHz, (int)mode, (int)appletGetAppletType(), page);
    // 0: protect / unprotect pair without a fault (the per-page re-protect cost of the design)
    for (int i = 0; i < N_FAULTS; ++i)
    {
        u64 t0 = armGetSystemTick();
        svcSetMemoryPermission(page, 0x1000, Perm_R);
        u64 t1 = armGetSystemTick();
        svcSetMemoryPermission(page, 0x1000, Perm_Rw);
        u64 t2 = armGetSystemTick();
        tProt[i] = (u32)(t1 - t0);
        tPair[i] = (u32)(t2 - t0);
    }
    stats(f, "protect_RO_svc", tProt, N_FAULTS);
    stats(f, "protect_RO+RW_pair", tPair, N_FAULTS);
    // 1: the register check (one fault)
    g_ngPage = page;
    Result rc = svcSetMemoryPermission(page, 0x1000, Perm_R);
    u64 f0 = g_ngFaults;
    u64 bad = regCheck((volatile u32 *)(page + 64));
    fprintf(f, "v2 (x9-x17 saved/restored around svc 0x2): x9-x17 after svc 0x2, OR = 0x%llx\n", (unsigned long long)g_ngPost);
    fprintf(f, "regcheck: protect_rc=0x%x faults=%llu bad=0x%llx stored=%u\n", rc, (unsigned long long)(g_ngFaults - f0),
            (unsigned long long)bad, *(volatile u32 *)(page + 64));
    printf("regcheck faults %llu bad %llx\n", (unsigned long long)(g_ngFaults - f0), (unsigned long long)bad);
    consoleUpdate(NULL);
    // 2: N faults: protect, then the store (fault -> entry.s -> resume), timed from after the protect
    u32 wrong = 0;
    f0 = g_ngFaults;
    for (int i = 0; i < N_FAULTS; ++i)
    {
        svcSetMemoryPermission(page, 0x1000, Perm_R);
        volatile u32 *p = (volatile u32 *)(page + ((i * 4) & 0xFFC));
        u64 t0 = armGetSystemTick();
        *p = 0xC0DE0000u | (u32)i;
        u64 t1 = armGetSystemTick();
        tFault[i] = (u32)(t1 - t0);
        if (*p != (0xC0DE0000u | (u32)i)) ++wrong;
    }
    fprintf(f, "faults: wanted=%d got=%llu wrong_values=%u last_unprotect_rc=0x%x\n", N_FAULTS,
            (unsigned long long)(g_ngFaults - f0), wrong, g_ngLastRc);
    stats(f, "fault_store_resume", tFault, N_FAULTS);
    // 3: the same store with no protection (baseline)
    for (int i = 0; i < N_FAULTS; ++i)
    {
        volatile u32 *p = (volatile u32 *)(page + ((i * 4) & 0xFFC));
        u64 t0 = armGetSystemTick();
        *p = (u32)i;
        u64 t1 = armGetSystemTick();
        tFault[i] = (u32)(t1 - t0);
    }
    stats(f, "plain_store", tFault, N_FAULTS);
    g_ngPage = NULL;
    fprintf(f, "DONE\n");
    if (f != stdout) fclose(f);
    printf("DONE - exiting in 3 s\n");
    consoleUpdate(NULL);
    svcSleepThread(3000000000ull);
    consoleExit(NULL);
    return 0;
}
