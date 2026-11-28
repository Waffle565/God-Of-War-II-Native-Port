# gow2-meshcpu: census of the mesh batches that fall back to the CPU, by reason (GOW_GS_HW_MESHCEN=1)
import sys
p = sys.argv[1]
s = open(p, newline='').read()
def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (old[:80], n)
    s = s.replace(old, new)

rep("    } primCen;\n", r'''    } primCen;
    // gow2-meshcpu: GOW_GS_HW_MESHCEN=1: every mesh command that does not reach the GPU path, by reason, with its model
    // vertices (nVerts + extra), printed every 10 s as [gs-hw-meshcen] (the tee's shadow renderer not counted). Reasons:
    // gate = submitMesh's state gate (primitive / FST / FGE / frame format / COLCLAMP / Z alias / fail split / no
    // indices / mesh not ready), afail / tgt16 / cpuif (debug or old switches), join = a mesh command joining pending CPU
    // kicks of the same state, tocpu = pending mesh commands turned into CPU vertices because CPU kicks of their state
    // came next (beginPending), seam / split / wrap / twopass / mip = meshToCpu from those places, empty = no indices
    // (nothing drawn either way). join / tocpu also by class bits: 1 two-pass alpha test, 2 counting (wrap) state, 4 reads
    // its own target, 8 sprite / line command, 16 ABE, 32 alpha test on, 64 the CPU side is a raw / pulled batch,
    // 128 sprite primitive state.
    struct MeshCpuCen
    {
        bool on = [] { const char *e = std::getenv("GOW_GS_HW_MESHCEN"); return e && *e == '1'; }();
        enum Why { Gate, AFail, Tgt16, CpuIf, Join, ToCpu, Seam, Split, Wrap, TwoPass, Mip, Empty, kWhy };
        uint64_t b[kWhy] = {}, v[kWhy] = {}, gpuB = 0, gpuV = 0;
        uint64_t clsB[2][256] = {}, clsV[2][256] = {}, famV[2][32] = {};
        uint32_t gateBits = 0;
        std::chrono::steady_clock::time_point last = std::chrono::steady_clock::now();
        void add(int why, const gsmesh::Cmd &cmd, int cls = -1)
        {
            const uint64_t n = cmd.nVerts + cmd.extra;
            ++b[why], v[why] += n;
            if (cls >= 0 && (why == Join || why == ToCpu))
            {
                const int k = why == Join ? 0 : 1;
                ++clsB[k][cls & 255], clsV[k][cls & 255] += n, famV[k][cmd.family & 31u] += n;
            }
        }
        void report()
        {
            const auto now = std::chrono::steady_clock::now();
            if (now - last < std::chrono::seconds(10))
                return;
            static const char *wn[kWhy] = {"gate", "afail", "tgt16", "cpuif", "join", "tocpu", "seam", "split", "wrap", "twopass", "mip", "empty"};
            const double sec = std::chrono::duration<double>(now - last).count();
            char line[1024];
            int at = std::snprintf(line, sizeof(line), "[gs-hw-meshcen] %.1fs gpu %llu / %llu verts | cpu", sec, (unsigned long long)gpuB, (unsigned long long)gpuV);
            for (int i = 0; i < kWhy; ++i)
                if (b[i] && at < 900)
                    at += std::snprintf(line + at, sizeof(line) - at, " %s %llu / %llu", wn[i], (unsigned long long)b[i], (unsigned long long)v[i]);
            std::fprintf(stderr, "%s | gate bits %x\n", line, gateBits);
            for (int k = 0; k < 2; ++k)
            {
                for (int c = 0; c < 256; ++c)
                    if (clsB[k][c])
                        std::fprintf(stderr, "[gs-hw-meshcen] %.1fs %s class %02x batches %llu verts %llu\n", sec, k ? "tocpu" : "join", c,
                                     (unsigned long long)clsB[k][c], (unsigned long long)clsV[k][c]);
                at = std::snprintf(line, sizeof(line), "[gs-hw-meshcen] %.1fs %s families", sec, k ? "tocpu" : "join");
                for (int f = 0; f < 32 && at < 900; ++f)
                    if (famV[k][f])
                        at += std::snprintf(line + at, sizeof(line) - at, " %d:%llu", f, (unsigned long long)famV[k][f]);
                std::fprintf(stderr, "%s\n", line);
            }
            *this = MeshCpuCen{};
            on = true;
        }
    } meshCen;
''')

# class of a join / tocpu
rep("    bool readsOwnTarget(const GSDrawState &s)\n    {\n",
r'''    int meshCenClass(const GSDrawState &s, bool primCmd)
    {
        const uint64_t t = s.context.test;
        const bool twoPass = (t & 1u) != 0u && ((t >> 1) & 7u) >= 2u && ((t >> 12) & 3u) != 0u;
        return (twoPass ? 1 : 0) | (meshWrapState(s) ? 2 : 0) | (readsOwnTarget(s) ? 4 : 0) | (primCmd ? 8 : 0) | (s.prim.abe ? 16 : 0) |
               ((t & 1u) ? 32 : 0) | (havePending && !pendingMesh && pendingIsRaw ? 64 : 0) | (s.prim.type == GS_PRIM_SPRITE ? 128 : 0);
    }
    bool readsOwnTarget(const GSDrawState &s)
    {
''')

# meshToCpu with a reason
rep("    void meshToCpu()\n    {\n", "    void meshToCpu(int why = MeshCpuCen::ToCpu)\n    {\n")
rep("""        for (const gsmesh::Cmd *cmd : cmds)
        {
            cpuMesh(st, ser, *cmd);
            ++meshDiag.toCpu;
        }""", """        const bool cen = meshCen.on && !shadow;
        const int cls = cen && why == MeshCpuCen::ToCpu ? meshCenClass(st, false) : -1;
        for (const gsmesh::Cmd *cmd : cmds)
        {
            if (cen) [[unlikely]]
                meshCen.add(why, *cmd, cls);
            cpuMesh(st, ser, *cmd);
            ++meshDiag.toCpu;
        }""")
rep("            meshToCpu(), ++meshDiag.wrapCpu;", "            meshToCpu(MeshCpuCen::Wrap), ++meshDiag.wrapCpu;")
rep("""        if (twoPassCpu && havePending && pendingMesh && splitSensitive(pendingState)) [[unlikely]]
            meshToCpu();""", """        if (twoPassCpu && havePending && pendingMesh && splitSensitive(pendingState)) [[unlikely]]
            meshToCpu(MeshCpuCen::TwoPass);""")
rep("            meshToCpu(), ++mipDiag.meshCpu;", "            meshToCpu(MeshCpuCen::Mip), ++mipDiag.meshCpu;")
rep("            meshToCpu(), gpu = false, ++meshDiag.seamCpu;", "            meshToCpu(MeshCpuCen::Seam), gpu = false, ++meshDiag.seamCpu, why = MeshCpuCen::Seam;")
rep("""                if (splitCpu && sameBatch && splitSensitive(pendingState))
                {
                    meshToCpu();""", """                if (splitCpu && sameBatch && splitSensitive(pendingState))
                {
                    meshToCpu(MeshCpuCen::Split);
                    if (meshCen.on && !shadow) [[unlikely]]
                        meshCen.add(MeshCpuCen::Split, cmd);""")

# reasons in submitMesh
rep("""        if (!gpu) // gow2-gpu-kinds: why a batch did not reach the GPU path ([gs-hw-mesh] gate bits)
            meshDiag.gate |=""", """        int why = gpu ? -1 : MeshCpuCen::Gate; // gow2-meshcpu
        if (!gpu && meshCen.on)
            meshCen.gateBits |= (!primOk ? 4u : 0u) | (s.prim.fst && !partFam ? 8u : 0u) | (s.prim.fge ? 16u : 0u) |
                                (!(fpsm == GS_PSM_CT32 || fpsm == GS_PSM_CT24) ? 32u : 0u) | (!colclampOk ? 64u : 0u) | (zAlias ? 128u : 0u) |
                                (failSplitEnabled() ? 256u : 0u) | (cmd.idxCount == 0u ? 512u : 0u) | (meshFailed ? 1024u : 0u);
        if (!gpu) // gow2-gpu-kinds: why a batch did not reach the GPU path ([gs-hw-mesh] gate bits)
            meshDiag.gate |=""")
rep("            gpu = false, ++meshDiag.afail;", "            gpu = false, ++meshDiag.afail, why = MeshCpuCen::AFail;")
rep("                    gpu = false, meshDiag.partTgt16 += partFam;", "                    gpu = false, meshDiag.partTgt16 += partFam, why = MeshCpuCen::Tgt16;")
rep("""            if (has & cpuIf)
                gpu = false;""", """            if (has & cpuIf)
                gpu = false, why = MeshCpuCen::CpuIf;""")
rep("""            if (selfCpu)
                gpu = false;""", """            if (selfCpu)
                gpu = false, why = MeshCpuCen::CpuIf;""")
rep("""        if (gpu && havePending && !pendingMesh && ((serial != 0u && serial == pendingSerial) || sameState(pendingState, s)))
            gpu = false, ++meshDiag.joinCpu;""", """        int joinCls = -1;
        if (gpu && havePending && !pendingMesh && ((serial != 0u && serial == pendingSerial) || sameState(pendingState, s)))
        {
            gpu = false, ++meshDiag.joinCpu, why = MeshCpuCen::Join;
            if (meshCen.on && !shadow) [[unlikely]]
                joinCls = meshCenClass(s, primCmd);
        }""")
rep("""            if (cmd.idxCount == 0u && emptyMode == 1)
            {
                ++meshDiag.empty;
                return;
            }""", """            if (meshCen.on && !shadow) [[unlikely]]
            {
                meshCen.add(cmd.idxCount == 0u && emptyMode == 1 ? MeshCpuCen::Empty : why < 0 ? MeshCpuCen::Gate : why, cmd, joinCls);
                meshCen.report();
            }
            if (cmd.idxCount == 0u && emptyMode == 1)
            {
                ++meshDiag.empty;
                return;
            }""")
rep("""        meshDiag.primGpu += primCmd;
        flushShuffle();""", """        meshDiag.primGpu += primCmd;
        if (meshCen.on && !shadow) [[unlikely]]
            ++meshCen.gpuB, meshCen.gpuV += cmd.nVerts + cmd.extra, meshCen.report();
        flushShuffle();""")
# beginPending's meshToCpu
rep("""        if (havePending && pendingMesh && (sameSerial || sameState(pendingState, s)))
            meshToCpu();""", """        if (havePending && pendingMesh && (sameSerial || sameState(pendingState, s)))
            meshToCpu(MeshCpuCen::ToCpu);""")
open(p, 'w', newline='').write(s)
print("patched")
