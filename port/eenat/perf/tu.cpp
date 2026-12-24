// eenat-PERF prototype TU: one lot under RealEnv, compiled with the Switch runner flags (asm comparison only)
#include <stdexcept>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <type_traits>
#include "ps2_runtime_macros.h"
#include "ps2_runtime.h"
#include <ps2_recompiled_functions.h>
#include "eenat_dry.h"
#include "realenv.h"
namespace eenat { namespace l08 {
#define EENAT_CODE
#include "l08.inc"
#undef EENAT_CODE
} }
#define R(X) void real_##X(uint8_t *rdram, R5900Context *ctx, PS2Runtime *runtime) { ee1::RealEnv env{rdram, ctx, runtime}; eenat::l08::nat_##X(env, ctx); }
R(166D50) R(165960) R(1660A0) R(167960) R(1658F0) R(166AE8) R(1665D0) R(167DA8) R(1680A0) R(168050)
