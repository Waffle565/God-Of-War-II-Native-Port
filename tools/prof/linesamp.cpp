// GoW II gpu-wk: external sampling profiler for one named thread (Windows), line level with inline frames.
// Usage: linesamp <pid> <delay s> <seconds> <thread name> <out.txt> [top=60]
// Waits <delay> s, then for <seconds> suspends the thread named <thread name> (SetThreadDescription) every ~1 ms, reads
// its RIP and resumes it. Reports: the thread's CPU time (GetThreadTimes) over the window, then the samples by outer
// function, by innermost inline function and by innermost file:line (DbgHelp inline trace; the exe needs its PDB).
// Rate 0 (env LINESAMP_RATE=0): no sampling, only the CPU time (non-intrusive ms/f measurement).
// Callers of leaf functions: every sample also records the qword at RSP (<out>.ret: "rip ret count"); the report lists,
// for samples in functions named by LINESAMP_LEAF (comma list, default memcpy,memmove,memset), the caller's file:line
// and function from that word (right for leaves that push nothing, as vcruntime's memcpy / memmove / memset).
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <tlhelp32.h>
#include <dbghelp.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include <unordered_map>
#include <vector>
#pragma comment(lib, "dbghelp.lib")
#pragma comment(lib, "winmm.lib")

static int symbolize(const char *raw, const char *outPath, size_t top, bool append);
static uint64_t ft(const FILETIME &f) { return (uint64_t(f.dwHighDateTime) << 32) | f.dwLowDateTime; }

static HANDLE findThread(DWORD pid, const wchar_t *name)
{
    HANDLE found = nullptr;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
    THREADENTRY32 e{};
    e.dwSize = sizeof(e);
    for (BOOL ok = Thread32First(snap, &e); ok && !found; ok = Thread32Next(snap, &e))
        if (e.th32OwnerProcessID == pid)
            if (HANDLE h = OpenThread(THREAD_SUSPEND_RESUME | THREAD_GET_CONTEXT | THREAD_QUERY_LIMITED_INFORMATION, FALSE, e.th32ThreadID))
            {
                PWSTR d = nullptr;
                if (SUCCEEDED(GetThreadDescription(h, &d)) && d && wcscmp(d, name) == 0)
                    found = h;
                else
                    CloseHandle(h);
                if (d)
                    LocalFree(d);
            }
    CloseHandle(snap);
    return found;
}

int main(int argc, char **argv)
{
    if (argc >= 4 && std::strcmp(argv[1], "--sym") == 0) // --sym <raw> <out> [top]
        return symbolize(argv[2], argv[3], argc > 4 ? std::strtoul(argv[4], nullptr, 10) : 60u, false);
    if (argc < 6)
    {
        std::fprintf(stderr, "usage: linesamp <pid> <delay s> <seconds> <thread name> <out.txt> [top]\n");
        return 2;
    }
    const DWORD pid = static_cast<DWORD>(std::strtoul(argv[1], nullptr, 10));
    const double delay = std::strtod(argv[2], nullptr), seconds = std::strtod(argv[3], nullptr);
    wchar_t wname[128];
    MultiByteToWideChar(CP_UTF8, 0, argv[4], -1, wname, 128);
    FILE *out = std::fopen(argv[5], "w");
    if (!out)
        return 1;
    const size_t top = argc > 6 ? std::strtoul(argv[6], nullptr, 10) : 60u;
    const char *re = std::getenv("LINESAMP_RATE");
    const bool sample = !(re && re[0] == '0');
    timeBeginPeriod(1);
    Sleep(static_cast<DWORD>(delay * 1000.0));
    HANDLE th = nullptr;
    for (int i = 0; i < 50 && !(th = findThread(pid, wname)); ++i)
        Sleep(200);
    if (!th)
    {
        std::fprintf(out, "thread not found in pid %lu; threads:", pid);
        HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
        THREADENTRY32 e{};
        e.dwSize = sizeof(e);
        for (BOOL ok = Thread32First(snap, &e); ok; ok = Thread32Next(snap, &e))
            if (e.th32OwnerProcessID == pid)
            {
                HANDLE h = OpenThread(THREAD_QUERY_LIMITED_INFORMATION, FALSE, e.th32ThreadID);
                PWSTR d = nullptr;
                if (h && SUCCEEDED(GetThreadDescription(h, &d)) && d)
                    std::fprintf(out, " %lu:%ls", e.th32ThreadID, d), LocalFree(d);
                else
                    std::fprintf(out, " %lu:(open %d err %lu)", e.th32ThreadID, h != nullptr, GetLastError());
                if (h)
                    CloseHandle(h);
            }
        std::fprintf(out, "\n");
        return 1;
    }
    std::unordered_map<DWORD64, uint32_t> samples;
    std::map<std::pair<DWORD64, DWORD64>, uint32_t> rets;
    HANDLE proc = OpenProcess(PROCESS_VM_READ, FALSE, pid);
    FILETIME c0, e0, k0, u0, k1, u1;
    GetThreadTimes(th, &c0, &e0, &k0, &u0);
    LARGE_INTEGER f, w0, w1;
    QueryPerformanceFrequency(&f);
    QueryPerformanceCounter(&w0);
    const ULONGLONG begin = GetTickCount64();
    uint64_t n = 0;
    while (GetTickCount64() - begin < static_cast<ULONGLONG>(seconds * 1000.0))
    {
        if (sample && SuspendThread(th) != static_cast<DWORD>(-1))
        {
            CONTEXT ctx{};
            ctx.ContextFlags = CONTEXT_CONTROL;
            if (GetThreadContext(th, &ctx))
            {
                ++samples[ctx.Rip], ++n;
                DWORD64 ret = 0;
                SIZE_T got = 0;
                if (proc && ReadProcessMemory(proc, reinterpret_cast<LPCVOID>(ctx.Rsp), &ret, 8, &got) && got == 8)
                    ++rets[{ctx.Rip, ret}];
            }
            ResumeThread(th);
        }
        Sleep(sample ? 1 : 100);
    }
    QueryPerformanceCounter(&w1);
    GetThreadTimes(th, &c0, &e0, &k1, &u1);
    const double wall = double(w1.QuadPart - w0.QuadPart) / f.QuadPart;
    const double cpu = (ft(k1) - ft(k0) + ft(u1) - ft(u0)) / 1e7;
    std::fprintf(out, "window %.2f s cpu %.3f s (%.1f %%) samples %llu\n", wall, cpu, 100.0 * cpu / wall, (unsigned long long)n);
    if (!sample)
        return 0;
    // raw samples next to the report (<out>.raw: exe path, base, then "rip count"), symbolized offline (--sym)
    {
        char exe[MAX_PATH] = {};
        DWORD64 base = 0;
        HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, pid);
        MODULEENTRY32 m{};
        m.dwSize = sizeof(m);
        if (Module32First(snap, &m))
            base = reinterpret_cast<DWORD64>(m.modBaseAddr), std::snprintf(exe, sizeof exe, "%s", m.szExePath);
        CloseHandle(snap);
        const std::string rp = std::string(argv[5]) + ".raw";
        FILE *r = std::fopen(rp.c_str(), "w");
        std::fprintf(r, "%s\n%llx\n", exe, (unsigned long long)base);
        for (const auto &[pc, cnt] : samples)
            std::fprintf(r, "%llx %u\n", (unsigned long long)pc, cnt);
        std::fclose(r);
        if (FILE *q = std::fopen((std::string(argv[5]) + ".ret").c_str(), "w"))
        {
            for (const auto &[k, cnt] : rets)
                std::fprintf(q, "%llx %llx %u\n", (unsigned long long)k.first, (unsigned long long)k.second, cnt);
            std::fclose(q);
        }
        std::fclose(out);
        return symbolize(rp.c_str(), argv[5], top, true);
    }
}

static int symbolize(const char *raw, const char *outPath, size_t top, bool append)
{
    FILE *r = std::fopen(raw, "r");
    FILE *out = std::fopen(outPath, append ? "a" : "w");
    if (!r || !out)
        return 1;
    char exe[MAX_PATH] = {};
    unsigned long long base = 0;
    if (!std::fgets(exe, sizeof exe, r) || std::fscanf(r, "%llx", &base) != 1)
        return 1;
    exe[std::strcspn(exe, "\r\n")] = 0;
    std::unordered_map<DWORD64, uint32_t> samples;
    unsigned long long pc;
    unsigned c;
    uint64_t n = 0;
    while (std::fscanf(r, "%llx %u", &pc, &c) == 2)
        samples[pc] += c, n += c;
    std::fclose(r);
    HANDLE process = reinterpret_cast<HANDLE>(static_cast<uintptr_t>(0x5A5A));
    SymSetOptions(SYMOPT_UNDNAME | SYMOPT_LOAD_LINES);
    if (!SymInitialize(process, nullptr, FALSE) || !SymLoadModuleEx(process, nullptr, exe, nullptr, base, 0, nullptr, 0))
    {
        std::fprintf(out, "symbols: load of %s failed (%lu)\n", exe, GetLastError());
        return 1;
    }
    IMAGEHLP_MODULE64 mi{};
    mi.SizeOfStruct = sizeof(mi);
    SymGetModuleInfo64(process, base, &mi);
    std::fprintf(out, "symbols: %s type %d pdb %s\n", exe, (int)mi.SymType, mi.LoadedPdbName);
    alignas(SYMBOL_INFO) char buf[sizeof(SYMBOL_INFO) + 512];
    auto *sym = reinterpret_cast<SYMBOL_INFO *>(buf);
    std::map<std::string, uint64_t> byFn, byInl, byLine, byChain;
    for (const auto &[pc, cnt] : samples)
    {
        sym->SizeOfStruct = sizeof(SYMBOL_INFO), sym->MaxNameLen = 511;
        DWORD64 disp = 0;
        std::string fn = SymFromAddr(process, pc, &disp, sym) ? sym->Name : "?";
        byFn[fn] += cnt;
        std::string inl = fn, line = "?", chain;
        DWORD ictx = 0, idx = 0;
        const DWORD depth = SymAddrIncludeInlineTrace(process, pc);
        if (depth && SymQueryInlineTrace(process, pc, 0, pc, pc, &ictx, &idx))
        {
            // ictx = the innermost inline frame
            DWORD64 d2 = 0;
            sym->SizeOfStruct = sizeof(SYMBOL_INFO), sym->MaxNameLen = 511;
            if (SymFromInlineContext(process, pc, ictx, &d2, sym))
                inl = sym->Name;
            // chain: up to 3 inline levels outward
            for (DWORD k = 0; k < depth && k < 3; ++k)
            {
                sym->SizeOfStruct = sizeof(SYMBOL_INFO), sym->MaxNameLen = 511;
                if (SymFromInlineContext(process, pc, ictx + k, &d2, sym))
                    chain += (k ? " < " : "") + std::string(sym->Name);
            }
            IMAGEHLP_LINE64 ln{};
            ln.SizeOfStruct = sizeof(ln);
            DWORD dd = 0;
            if (SymGetLineFromInlineContext(process, pc, ictx, 0, &dd, &ln))
            {
                std::string file = ln.FileName;
                const size_t s = file.find_last_of("\\/");
                line = file.substr(s == std::string::npos ? 0 : s + 1) + ":" + std::to_string(ln.LineNumber);
            }
        }
        else
        {
            IMAGEHLP_LINE64 ln{};
            ln.SizeOfStruct = sizeof(ln);
            DWORD dd = 0;
            if (SymGetLineFromAddr64(process, pc, &dd, &ln))
            {
                std::string file = ln.FileName;
                const size_t s = file.find_last_of("\\/");
                line = file.substr(s == std::string::npos ? 0 : s + 1) + ":" + std::to_string(ln.LineNumber);
            }
            chain = fn;
        }
        byInl[inl] += cnt, byLine[line] += cnt, byChain[chain] += cnt;
    }
    auto dump = [&](const char *title, const std::map<std::string, uint64_t> &m) {
        std::vector<std::pair<uint64_t, std::string>> v;
        for (const auto &[k, c] : m)
            v.push_back({c, k});
        std::sort(v.rbegin(), v.rend());
        std::fprintf(out, "== %s\n", title);
        for (size_t i = 0; i < v.size() && i < top; ++i)
            std::fprintf(out, "%6.2f%% %7llu  %s\n", 100.0 * v[i].first / std::max<uint64_t>(1, n), (unsigned long long)v[i].first, v[i].second.c_str());
    };
    dump("outer function", byFn);
    dump("innermost inline function", byInl);
    dump("inline chain (innermost < outer, 3 levels)", byChain);
    dump("innermost file:line", byLine);
    // leaf callers from <raw minus .raw>.ret
    {
        std::string rp = raw;
        if (rp.size() > 4 && rp.compare(rp.size() - 4, 4, ".raw") == 0)
            rp.replace(rp.size() - 4, 4, ".ret");
        const char *lv = std::getenv("LINESAMP_LEAF");
        const std::string leaves = std::string(",") + (lv ? lv : "memcpy,memmove,memset") + ",";
        std::map<std::string, uint64_t> byCaller;
        uint64_t nl = 0;
        if (FILE *q = std::fopen(rp.c_str(), "r"))
        {
            unsigned long long a, b;
            unsigned cc;
            while (std::fscanf(q, "%llx %llx %u", &a, &b, &cc) == 3)
            {
                sym->SizeOfStruct = sizeof(SYMBOL_INFO), sym->MaxNameLen = 511;
                DWORD64 disp = 0;
                const std::string fn = SymFromAddr(process, a, &disp, sym) ? sym->Name : "?";
                if (leaves.find("," + fn + ",") == std::string::npos)
                    continue;
                nl += cc;
                std::string where = "?";
                const DWORD64 call = b - 1;
                DWORD ictx = 0, idx = 0;
                IMAGEHLP_LINE64 ln{};
                ln.SizeOfStruct = sizeof(ln);
                DWORD dd = 0;
                bool okl = false;
                std::string inl;
                if (SymAddrIncludeInlineTrace(process, call) && SymQueryInlineTrace(process, call, 0, call, call, &ictx, &idx))
                {
                    DWORD64 d2 = 0;
                    sym->SizeOfStruct = sizeof(SYMBOL_INFO), sym->MaxNameLen = 511;
                    if (SymFromInlineContext(process, call, ictx, &d2, sym))
                        inl = sym->Name;
                    okl = SymGetLineFromInlineContext(process, call, ictx, 0, &dd, &ln);
                }
                else
                {
                    sym->SizeOfStruct = sizeof(SYMBOL_INFO), sym->MaxNameLen = 511;
                    DWORD64 d3 = 0;
                    if (SymFromAddr(process, call, &d3, sym))
                        inl = sym->Name;
                    okl = SymGetLineFromAddr64(process, call, &dd, &ln);
                }
                if (okl)
                {
                    std::string file = ln.FileName;
                    const size_t s = file.find_last_of("\\/");
                    where = file.substr(s == std::string::npos ? 0 : s + 1) + ":" + std::to_string(ln.LineNumber);
                }
                byCaller[fn + " <- " + where + " " + inl] += cc;
            }
            std::fclose(q);
        }
        std::fprintf(out, "== leaf callers (%llu samples in the leaves)\n", (unsigned long long)nl);
        std::vector<std::pair<uint64_t, std::string>> v;
        for (const auto &[k, c] : byCaller)
            v.push_back({c, k});
        std::sort(v.rbegin(), v.rend());
        for (size_t i = 0; i < v.size() && i < top; ++i)
            std::fprintf(out, "%6.2f%% %7llu  %s\n", 100.0 * v[i].first / std::max<uint64_t>(1, n), (unsigned long long)v[i].first, v[i].second.c_str());
    }
    SymCleanup(process);
    return 0;
}
