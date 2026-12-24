// eenat-L00 pilot (docs/ee-native-plan.md L00 item 7): two L01 functions written by L00 only to prove the harness end to
// end (fuzz, capture, replay, resume test). Lent from L01: NOT L01's lot file (that is port/eenat/lots/l01.inc on branch
// eenat-L01); L01 may take these bodies over. Built only by `harness.sh l01 --lots tools/eenat/pilot`.
#if defined(EENAT_CODE)
static constexpr bool kDefaultOn = false;

// 0x2813A8 (4 instr, leaf): v0 = *(s32 *)(a0 + 0xA0); f0 = *(float *)(v0 + 0x20) in the jr delay slot; return
template <class Env> static void nat_2813A8(Env &env, R5900Context *ctx)
{
    ctx->pc = 0x2813a8u;
    uint64_t v0;
    auto sync = [&] { ee1::setLo(ctx, 2, v0); };
    auto none = [] {};
    v0 = ee1::s32(env.template rd<uint32_t>((uint32_t)GPR_U32(ctx, 4) + 160u, 0x2813a8u, none));
    ee1::setLo(ctx, 2, v0);
    ctx->pc = 0x2813ACu;
    const uint32_t ra = GPR_U32(ctx, 31);
    ctx->pc = 0x2813B0u;
    ctx->in_delay_slot = true;
    ctx->branch_pc = 0x2813ACu;
    const uint32_t bits = env.template rd<uint32_t>((uint32_t)v0 + 32u, ee1::kNoPc, sync);
    std::memcpy(&ctx->f[0], &bits, 4);
    ctx->in_delay_slot = false;
    ctx->pc = ra;
}

// 0x13BEF8 (21 instr, leaf, resume PC 0x13BF08 after the checkpoint of the loop back-edge 0x13BF10 -> 0x13BF08):
// v0 = a0; a0 = *(s16 *)(v0 + 0x60); if (a0 >= 0) { v1 = *(s32 *)(v0 + 0x18) (bgezl delay slot); if v1 != 0 and
// a1 = *(v1 + 0x104) != 0: v0 = *(a1 + (a0 >> 5) * 4 + 0x68) & (1 << (a0 & 31)) } else v0 = 1; v1 == 0 loops back to
// the return with a 4-cycle checkpoint (as the generated code).
template <class Env> static void nat_13BEF8(Env &env, R5900Context *ctx)
{
    uint64_t v0 = GPR_U64(ctx, 2), v1 = GPR_U64(ctx, 3), a0 = GPR_U64(ctx, 4), a1 = GPR_U64(ctx, 5);
    auto sync = [&] { ee1::setLo(ctx, 2, v0); ee1::setLo(ctx, 3, v1); ee1::setLo(ctx, 4, a0); ee1::setLo(ctx, 5, a1); };
    if (ctx->pc == 0x13bf08u) goto ret1;
    ctx->pc = 0x13bef8u;
    v0 = a0;
    a0 = ee1::s32((uint32_t)(int32_t)(int16_t)env.template rd<uint16_t>((uint32_t)v0 + 96u, 0x13befcu, sync));
    if ((int64_t)a0 < 0) goto ret1;
    ctx->pc = 0x13BF04u;
    ctx->in_delay_slot = true;
    ctx->branch_pc = 0x13BF00u;
    v1 = ee1::s32(env.template rd<uint32_t>((uint32_t)v0 + 24u, ee1::kNoPc, sync));
    ctx->in_delay_slot = false;
    if (v1 == 0)
    {
        ctx->pc = 0x13BF08u;
        sync();
        if (env.checkpoint(4u)) return;
        goto ret1;
    }
    a1 = ee1::s32(env.template rd<uint32_t>((uint32_t)v1 + 260u, 0x13bf18u, sync));
    v1 = ee1::s32((uint32_t)a0 >> 5);
    if (a1 == 0)
    {
        ctx->pc = 0x13BF44u;
        sync();
        ctx->pc = GPR_U32(ctx, 31);
        ee1::setLo(ctx, 2, 1u);
        return;
    }
    v0 = 1u;
    v1 = ee1::s32((uint32_t)v1 << 2);
    a0 = a0 & 31u;
    v1 = ee1::s32((uint32_t)a1 + (uint32_t)v1);
    v0 = ee1::s32(1u << ((uint32_t)a0 & 0x1Fu));
    v1 = ee1::s32(env.template rd<uint32_t>((uint32_t)v1 + 104u, 0x13bf38u, sync));
    ctx->pc = 0x13BF3Cu;
    v0 = v1 & v0;
    sync();
    ctx->pc = GPR_U32(ctx, 31);
    return;
ret1:
    ctx->pc = 0x13BF08u;
    sync();
    ctx->pc = GPR_U32(ctx, 31);
    ee1::setLo(ctx, 2, 1u);
}
// 0x14C610 (18 instr, one call, resume PC 0x14C638): sp -= 0x30; f0 = 0.5f (lui at 0x3F00; mtc1); sq s0 / sd ra; s0 = a0;
// a0 = sp; f12 = *(float *)(s0 + 0xF8) * f0 (jal 0x18B0E0, delay slot mul.s); after it f0 = f0 / *(float *)sp /
// *(float *)(s0 + 0xFC); lq s0 / ld ra; return with sp += 0x30
template <class Env> static void nat_14C610(Env &env, R5900Context *ctx)
{
    uint64_t at = GPR_U64(ctx, 1), a0 = GPR_U64(ctx, 4), s0 = GPR_U64(ctx, 16), sp = GPR_U64(ctx, 29), ra = GPR_U64(ctx, 31);
    auto sync = [&] { ee1::setLo(ctx, 1, at); ee1::setLo(ctx, 4, a0); ee1::setLo(ctx, 16, s0); ee1::setLo(ctx, 29, sp); ee1::setLo(ctx, 31, ra); };
    auto rdf = [&](uint32_t addr, uint32_t pc) { const uint32_t bits = env.template rd<uint32_t>(addr, pc, sync); float f; std::memcpy(&f, &bits, 4); return f; };
    if (ctx->pc == 0x14c638u) goto after;
    ctx->pc = 0x14c610u;
    sp = ee1::s32((uint32_t)sp - 0x30u);
    at = ee1::s32(0x3F00u << 16);
    { const uint32_t bits = (uint32_t)at; std::memcpy(&ctx->f[0], &bits, 4); }
    env.sq((uint32_t)sp + 32u, GPR_VEC(ctx, 16), 0x14c61cu, sync);
    env.template wr<uint64_t>((uint32_t)sp + 16u, ra, 0x14c620u, sync);
    s0 = a0;
    a0 = sp;
    ctx->f[12] = rdf((uint32_t)s0 + 248u, 0x14c62cu);
    ctx->pc = 0x14C630u;
    ra = 0x14C638u;
    ctx->f[12] = FPU_MUL_S(ctx->f[12], ctx->f[0]);
    ctx->pc = 0x18B0E0u;
    sync();
    if (!env.call(0x18B0E0u, 0x14C630u, 0x14C638u)) return;
    ctx->pc = 0x14C638u;
after:
    sp = GPR_U64(ctx, 29); s0 = GPR_U64(ctx, 16); at = GPR_U64(ctx, 1); a0 = GPR_U64(ctx, 4); ra = GPR_U64(ctx, 31);
    ctx->f[1] = rdf((uint32_t)sp, 0x14c638u);
    ctx->f[2] = rdf((uint32_t)s0 + 252u, 0x14c63cu);
    ctx->f[0] = ps2FpuDivide(ctx->fcr31, ctx->f[0], ctx->f[1]);
    {
        const __m128i q = env.lq((uint32_t)sp + 32u, 0x14c644u, sync);
        ctx->r[16] = q; s0 = GPR_U64(ctx, 16);
    }
    ra = env.template rd<uint64_t>((uint32_t)sp + 16u, 0x14c648u, sync);
    ctx->f[0] = ps2FpuDivide(ctx->fcr31, ctx->f[0], ctx->f[2]);
    ctx->pc = 0x14C650u;
    const uint32_t target = (uint32_t)ra;
    sp = ee1::s32((uint32_t)sp + 48u);
    sync();
    ctx->pc = target;
}
#elif defined(EENAT_TABLE)
EENAT_FN(14C610)
EENAT_FN(2813A8)
EENAT_FN(13BEF8)
#endif
