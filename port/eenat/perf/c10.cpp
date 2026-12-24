// bench: comb10's runner functions (register locals, direct calls) for the same entries
#include <stdexcept>
#include "ps2_runtime_macros.h"
#include "ps2_runtime.h"
#include "ps2_register_locals.h"
#include "sub_00166D50_0x166d50.cpp"
#include "sub_00165960_0x165960.cpp"
#include "sub_001660A0_0x1660a0.cpp"
#include "sub_00167960_0x167960.cpp"
#include "sub_001658F0_0x1658f0.cpp"
#include "sub_00166AE8_0x166ae8.cpp"
#include "sub_001665D0_0x1665d0.cpp"
#include "sub_00167DA8_0x167da8.cpp"
#include "sub_001680A0_0x1680a0.cpp"
#include "sub_00168050_0x168050.cpp"
extern "C" {
struct BFn { uint32_t entry; void (*fn)(uint8_t *, R5900Context *, PS2Runtime *); };
BFn bench_fns[] = {{0x166D50u, sub_00166D50_0x166d50}, {0x165960u, sub_00165960_0x165960}, {0x1660A0u, sub_001660A0_0x1660a0}, {0x167960u, sub_00167960_0x167960},
  {0x1658F0u, sub_001658F0_0x1658f0}, {0x166AE8u, sub_00166AE8_0x166ae8}, {0x1665D0u, sub_001665D0_0x1665d0}, {0x167DA8u, sub_00167DA8_0x167da8}, {0x1680A0u, sub_001680A0_0x1680a0}, {0x168050u, sub_00168050_0x168050}};
int bench_nfns = 10;
}
