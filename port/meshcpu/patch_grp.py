# gow2-meshcpu: two-pass alpha-test batches whose parts come from the GPU mesh path and from CPU kicks, drawn as
# deferred fail passes (GOW_GS_HW_MESHGRP=1): pass(part 1) pass(part 2) ... fail(part 1) fail(part 2) ...
import sys
p = sys.argv[1]
s = open(p, newline='').read()
def rep(old, new, cnt=1):
    global s
    n = s.count(old)
    assert n == cnt, (old[:90], n)
    s = s.replace(old, new)

# --- members (after pullSegs, so PullSeg / HwVertex are known)
rep("    std::vector<PullSeg> pullSegs;\n", r'''    std::vector<PullSeg> pullSegs;
    // gow2-meshcpu (docs/gpu-mesh.md section 28): GOW_GS_HW_MESHGRP=1: a two-pass alpha-test batch (ATST not NEVER /
    // ALWAYS, AFAIL != KEEP) that the CPU path draws as one batch (a pass draw over all of it, then a fail draw over all
    // of it) but whose primitives come partly from GPU mesh commands and partly from CPU kicks of the same state is drawn
    // as a group of parts: each part's pass draw when the next part starts (drawPhase 1), all parts' fail draws in order
    // when the batch ends (drawPhase 2: grpFinish). Before, such mesh commands joined the CPU kicks as CPU vertices
    // (join / tocpu, gow2-gpu9). A part is the pending batch's members moved into a GrpPart (grpSave) and moved back for
    // its fail draw. Taken only where every part's alpha plan is a form of the two passes (Z written: no AllPass / Select /
    // state PassOnly), no self-read / counting / sprite / mip state; a mesh command whose tag slots would lap, or whose pool
    // segment changes generation while a deferred mesh part reads it, goes on as CPU vertices (a CPU part).
    const bool grpOn = [] { const char *e = std::getenv("GOW_GS_HW_MESHGRP"); return e && e[0] == '1'; }();
    int drawPhase = 0;         // 0 both passes, 1 the pass draw only, 2 the fail draw only
    bool grpContinue = false;  // flushPendingDraw: the pending batch is a part of a group that goes on
    struct GrpPart
    {
        GSDrawState st{};
        uint64_t serial = 0, ringFirst = UINT64_MAX;
        bool have = false, mesh = false, isRaw = false, sprPull = false, direct = false, rawSparse = false, hostSub = false, famMixed = false, outOk = false;
        GLint directFirst = 0;
        size_t directCount = 0;
        float maxX = -INFINITY, maxY = -INFINITY;
        double firstZ = 0.0;
        uint32_t slot0 = 0, fam = 0, outUsed = 0, halves = 0, quarters = 0, outQ = 0;
        std::vector<HwVertex> verts;
        std::vector<GSVertex> raw, ref;
        std::vector<uint32_t> idx, slots;
        std::vector<PullSeg> segs;
        std::vector<const gsmesh::Cmd *> cmds;
    };
    std::vector<GrpPart> grpParts;
    GrpPart grpStash;
    size_t grpN = 0;
    uint32_t grpHalves = 0, grpQuarters = 0, grpOutQ = 0, flushHalves = 0, flushQuarters = 0, flushOutQ = 0;
    bool grpMesh = false;
    uint64_t grpRingFirst = UINT64_MAX;
    struct GrpDiag { uint64_t groups = 0, parts = 0, meshParts = 0, cpuParts = 0, joinGrp = 0, tocpuGrp = 0, guardCpu = 0, bad = 0, other = 0, refused[8] = {}; } grpDiag;
''')

# --- helpers (before meshCenClass)
rep("    int meshCenClass(const GSDrawState &s, bool primCmd)\n", r'''    // gow2-meshcpu: 0 = a batch of state s can be drawn as a group of parts (above), else why not
    int grpRefuse(const GSDrawState &s)
    {
        if (!grpOn || shadow)
            return 1;
        const uint64_t t = s.context.test;
        if (!((t & 1u) != 0u && ((t >> 1) & 7u) >= 2u && ((t >> 12) & 3u) != 0u))
            return 2;
        if (meshWrapState(s) || readsOwnTarget(s))
            return 3;
        if (s.context.zbuf.zmask)
            return 4; // (no Z write: alphaPlanFor may pick AllPass / Select / PassOnly for the state, not part by part)
        if (s.prim.type != GS_PRIM_TRISTRIP && s.prim.type != GS_PRIM_TRIFAN && s.prim.type != GS_PRIM_TRIANGLE)
            return 5;
        if (mipActive(s) || failSplitEnabled() || bisect.enabled || stencilVolEnabled())
            return 6;
        return 0;
    }
    // a mesh command of the group's state may go on the GPU path while deferred mesh parts still read their slots / pool
    bool grpMeshGuard(const gsmesh::Cmd &cmd) const
    {
        if (!grpMesh)
            return true;
        if (meshSlot + cmd.nTags > gsmesh::kSlots || meshSlot > gsmesh::kSlots - gsmesh::kSlots / 4u)
            return false; // (a lap: earlyLap or the ring's end)
        const uint32_t h = cmd.poolBase / gsmesh::kSegVerts;
        return !(meshGenOf[h] != ~0u && meshGenOf[h] != cmd.gen && (grpHalves & (1u << h)) != 0u);
    }
    void grpSwap(GrpPart &p)
    {
        std::swap(p.st, pendingState), std::swap(p.serial, pendingSerial), std::swap(p.ringFirst, pendingRingFirst);
        std::swap(p.have, havePending), std::swap(p.mesh, pendingMesh), std::swap(p.isRaw, pendingIsRaw), std::swap(p.sprPull, pendingSprPull);
        std::swap(p.direct, pendingDirect), std::swap(p.rawSparse, pendingRawSparse), std::swap(p.hostSub, pendingHostSub);
        std::swap(p.famMixed, pendingFamMixed), std::swap(p.outOk, pendingOutOk), std::swap(p.directFirst, directFirst), std::swap(p.directCount, directCount);
        std::swap(p.maxX, rawMaxX), std::swap(p.maxY, rawMaxY), std::swap(p.firstZ, firstRawZ), std::swap(p.slot0, pendingSlot0);
        std::swap(p.fam, pendingFam), std::swap(p.outUsed, pendingOutUsed);
        p.verts.swap(pending), p.raw.swap(pendingRaw), p.ref.swap(pullRef), p.idx.swap(pendingIdx), p.slots.swap(pendingSlots);
        p.segs.swap(pullSegs), p.cmds.swap(pendingCmds);
    }
    static void grpClear(GrpPart &p)
    {
        p.st = GSDrawState{}, p.serial = 0, p.ringFirst = UINT64_MAX, p.have = p.mesh = p.isRaw = p.sprPull = p.direct = p.rawSparse = p.hostSub = p.famMixed = p.outOk = false;
        p.directFirst = 0, p.directCount = 0, p.maxX = p.maxY = -INFINITY, p.firstZ = 0.0, p.slot0 = p.fam = p.outUsed = p.halves = p.quarters = p.outQ = 0;
        p.verts.clear(), p.raw.clear(), p.ref.clear(), p.idx.clear(), p.slots.clear(), p.segs.clear(), p.cmds.clear();
    }
    // the drawn pending batch (its pass draw done) becomes the group's next part; a direct batch's vertices are copied
    // (its stream range may be reused before the fail draw), a ring run stays held (ringRetire)
    void grpSave(const RawSpan &span, bool mesh)
    {
        if (grpN == grpParts.size())
            grpParts.emplace_back();
        GrpPart &p = grpParts[grpN++];
        grpClear(p);
        if (pendingDirect)
        {
            pendingRaw.assign(span.p, span.p + span.n);
            pendingDirect = false, directCount = 0;
        }
        grpSwap(p);
        p.have = true, p.mesh = mesh;
        p.halves = flushHalves, p.quarters = flushQuarters, p.outQ = flushOutQ;
        grpHalves |= p.halves, grpQuarters |= p.quarters, grpOutQ |= p.outQ;
        grpMesh = grpMesh || mesh;
        grpRingFirst = std::min(grpRingFirst, p.ringFirst);
        ++grpDiag.parts, ++(mesh ? grpDiag.meshParts : grpDiag.cpuParts);
    }
    // the group's fail draws, part by part in order (the pending batch's members kept aside meanwhile)
    void grpFinish()
    {
        if (grpN == 0u)
            return;
        ++grpDiag.groups;
        grpClear(grpStash);
        grpSwap(grpStash); // (the current members aside: empty ones when called after grpSave)
        for (size_t i = 0; i < grpN; ++i)
        {
            GrpPart &p = grpParts[i];
            grpSwap(p);
            havePending = false;
            RawSpan span;
            if (pendingIsRaw)
                span = {pendingRaw.data(), pendingRaw.size()};
            meshDrawing = p.mesh;
            if (p.mesh)
                u1i(locMeshSlot0, static_cast<GLint>(pendingSlot0));
            drawPhase = 2;
            draw(pendingState, pending, pendingIdx, pendingIsRaw ? &span : nullptr);
            drawPhase = 0;
            meshDrawing = false;
            grpSwap(p);
            grpClear(p);
        }
        grpSwap(grpStash);
        grpN = 0;
        if ((grpHalves | grpQuarters | grpOutQ) != 0u && meshCpu)
        {
            const uint64_t open = gl().GpuSerialOpen();
            for (uint32_t q = 0; q < 4u; ++q)
            {
                if (grpOutQ & (1u << q))
                    meshOutQuarterSerial[q] = open;
                if (grpQuarters & (1u << q))
                    meshQuarterSerial[q] = open;
            }
            for (uint32_t h = 0; h < gsmesh::kPoolSegs; ++h)
                if (grpHalves & (1u << h))
                    meshHalfSerial[h] = open;
        }
        grpHalves = grpQuarters = grpOutQ = 0u;
        grpMesh = false;
        grpRingFirst = UINT64_MAX;
    }
    int meshCenClass(const GSDrawState &s, bool primCmd)
''')

# --- ringRetire holds the group's ring runs
rep("        const uint64_t safe = std::min(ringProcessed, pendingRingFirst);\n",
    "        const uint64_t safe = std::min({ringProcessed, pendingRingFirst, grpRingFirst}); // (gow2-meshcpu: + the group's parts)\n")

# --- flushPending: the masks for grpSave
rep("""        meshPendHalves = meshPendQuarters = meshPendOutQuarters = 0u;
        flushPendingDraw();""", """        meshPendHalves = meshPendQuarters = meshPendOutQuarters = 0u;
        flushHalves = halves, flushQuarters = quarters, flushOutQ = outQuarters; // gow2-meshcpu (grpSave)
        flushPendingDraw();""")

# --- flushPendingDraw
rep("""    void flushPendingDraw()
    {
        ++batchSerial; // the next sprite starts a new batch: no seam with the previous one""", """    void flushPendingDraw()
    {
        const bool grpCont = grpContinue; // gow2-meshcpu
        grpContinue = false;
        if (grpN && havePending && !grpCont && !((pendingSerial != 0u && pendingSerial == grpParts[0].serial) || sameState(grpParts[0].st, pendingState))) [[unlikely]]
            grpFinish(), ++grpDiag.other; // (not expected: a group's next part is always pending)
        ++batchSerial; // the next sprite starts a new batch: no seam with the previous one""")
rep("""        if (!havePending || (mesh ? pendingIdx.empty() : (pendingCount() == 0u && pullSegs.empty())))
        {
            havePending = false;""", """        if (!havePending || (mesh ? pendingIdx.empty() : (pendingCount() == 0u && pullSegs.empty())))
        {
            if (!grpCont && grpN)
            {
                havePending = false;
                clearPending();
                grpFinish();
            }
            havePending = false;""")
rep("""        if (!ensure())
        {
            clearPending();
            return;
        }
        const auto drawStart = timedNow();""", """        if (!ensure())
        {
            clearPending();
            grpN = 0, grpHalves = grpQuarters = grpOutQ = 0u, grpMesh = false, grpRingFirst = UINT64_MAX;
            return;
        }
        const auto drawStart = timedNow();""")
rep("""        mipDirect = pendingDirect ? span : RawSpan{}; // gow2-cmp5: the direct batch's vertices for mipLevel()'s Q range
        draw(pendingState, pending, pendingIdx, pendingIsRaw ? &span : nullptr);
        mipDirect = RawSpan{};""", """        mipDirect = pendingDirect ? span : RawSpan{}; // gow2-cmp5: the direct batch's vertices for mipLevel()'s Q range
        const bool grpHere = grpCont || grpN != 0u; // gow2-meshcpu: a part of a group: its pass draw now, its fail draw at the end
        if (grpHere)
            drawPhase = 1;
        draw(pendingState, pending, pendingIdx, pendingIsRaw ? &span : nullptr);
        drawPhase = 0;
        mipDirect = RawSpan{};
        if (grpHere)
        {
            grpSave(span, mesh);
            if (!grpCont)
                grpFinish();
        }""")

# --- draw(): phases
rep("""                         !noFailPass && bisect.mode != BisectNoFail && aplan.failPass && aplan.kind == AlphaPlan::TwoPass &&
                         !wrapGroupsBuilt && !barrierRun && !failSplit && !traceThis && !meshRunChk && !meshChk.on;""",
"""                         !noFailPass && bisect.mode != BisectNoFail && aplan.failPass && aplan.kind == AlphaPlan::TwoPass &&
                         !wrapGroupsBuilt && !barrierRun && !failSplit && !traceThis && !meshRunChk && !meshChk.on && drawPhase == 0;
        if (drawPhase != 0 && (barrierRun || wrapGroupsBuilt || failSplit)) [[unlikely]]
            ++grpDiag.bad; // (gow2-meshcpu: a group part needs the plain pass / fail draws)""")
rep("""            ++pullDiag.fallback;
            pullSegs.clear();""", """            ++pullDiag.fallback;
            grpDiag.bad += drawPhase != 0; // (gow2-meshcpu: not expected in a group part)
            pullSegs.clear();""")
rep("""                meshStoreNow = failReuse; // gpu-sh8: the pass draw stores its vertex outputs for the fail draw
                useDrawProgram(dualSource), drawBatch(), ++stats.glDraws;""", """                meshStoreNow = failReuse; // gpu-sh8: the pass draw stores its vertex outputs for the fail draw
                if (drawPhase != 2) // gow2-meshcpu: a group part's fail-only draw skips its pass draw
                    useDrawProgram(dualSource), drawBatch(), ++stats.glDraws;""")
rep("""        if (ate && afail != 0u && !noFailPass && bisect.mode != BisectNoFail && aplan.failPass)
        {
            // failing fragments: 1 FB_ONLY""", """        if (drawPhase != 1 && ate && afail != 0u && !noFailPass && bisect.mode != BisectNoFail && aplan.failPass)
        {
            // failing fragments: 1 FB_ONLY""")

# --- beginPending: CPU kicks after a pending mesh part of the same state
rep("""        if (havePending && pendingMesh && (sameSerial || sameState(pendingState, s)))
            meshToCpu(MeshCpuCen::ToCpu);""", """        if (havePending && pendingMesh && (sameSerial || sameState(pendingState, s)))
        {
            const int why = grpRefuse(s);
            if (why == 0) // gow2-meshcpu: the mesh part's pass draw now, the CPU kicks a new part
                grpContinue = true, flushPending(), ++grpDiag.tocpuGrp;
            else
                meshToCpu(MeshCpuCen::ToCpu), ++grpDiag.refused[why & 7];
        }""")

# --- submitMesh: a mesh command after pending CPU kicks of the same state
rep("""        {
            gpu = false, ++meshDiag.joinCpu, why = MeshCpuCen::Join;
            if (meshCen.on && !shadow) [[unlikely]]
                joinCls = meshCenClass(s, primCmd);
        }""", """        {
            const int gwhy = grpRefuse(s);
            if (gwhy == 0 && !primCmd && grpMeshGuard(cmd)) // gow2-meshcpu: the CPU kicks' pass draw now, this command a new part
                grpContinue = true, flushPending(), ++grpDiag.joinGrp;
            else
            {
                gpu = false, ++meshDiag.joinCpu, why = MeshCpuCen::Join;
                ++grpDiag.refused[gwhy == 0 ? 7 : gwhy & 7];
                if (meshCen.on && !shadow) [[unlikely]]
                    joinCls = meshCenClass(s, primCmd);
            }
        }
        // gow2-meshcpu: a mesh command of a group's pending mesh part that cannot be added while deferred mesh parts read
        // their slots / pool: the pending part's pass draw now, this command as CPU vertices (a CPU part)
        if (gpu && grpN && grpMesh && havePending && pendingMesh && ((serial != 0u && serial == pendingSerial) || sameState(pendingState, s)) &&
            !grpMeshGuard(cmd)) [[unlikely]]
        {
            grpContinue = true, flushPending();
            gpu = false, why = MeshCpuCen::Split, ++grpDiag.guardCpu;
        }""")

# --- the 10 s line
rep("""            meshDiag = MeshDiag{}, meshDiagT0 = now;
        }""", """            if (grpOn) // gow2-meshcpu
            {
                std::fprintf(stderr, "[gs-hw-grp] groups %llu parts %llu (mesh %llu cpu %llu) | split at join %llu at cpu kicks %llu | guard to cpu %llu | refused join/tocpu: off %llu not two-pass %llu self/count %llu no zwrite %llu prim %llu mip/debug %llu guard %llu | bad %llu other %llu\\n",
                             (unsigned long long)grpDiag.groups, (unsigned long long)grpDiag.parts, (unsigned long long)grpDiag.meshParts, (unsigned long long)grpDiag.cpuParts,
                             (unsigned long long)grpDiag.joinGrp, (unsigned long long)grpDiag.tocpuGrp, (unsigned long long)grpDiag.guardCpu,
                             (unsigned long long)grpDiag.refused[1], (unsigned long long)grpDiag.refused[2], (unsigned long long)grpDiag.refused[3],
                             (unsigned long long)grpDiag.refused[4], (unsigned long long)grpDiag.refused[5], (unsigned long long)grpDiag.refused[6],
                             (unsigned long long)grpDiag.refused[7], (unsigned long long)grpDiag.bad, (unsigned long long)grpDiag.other);
                grpDiag = GrpDiag{};
            }
            meshDiag = MeshDiag{}, meshDiagT0 = now;
        }""")
open(p, 'w', newline='').write(s)
print("patched")
