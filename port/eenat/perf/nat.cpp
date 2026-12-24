// bench: the lot's natives under RealEnv (variant dir on -I), table for the driver
#include "tu.cpp"
extern "C" {
struct BFn { uint32_t entry; void (*fn)(uint8_t *, R5900Context *, PS2Runtime *); };
BFn bench_fns[] = {{0x166D50u, real_166D50}, {0x165960u, real_165960}, {0x1660A0u, real_1660A0}, {0x167960u, real_167960},
  {0x1658F0u, real_1658F0}, {0x166AE8u, real_166AE8}, {0x1665D0u, real_1665D0}, {0x167DA8u, real_167DA8}, {0x1680A0u, real_1680A0}, {0x168050u, real_168050}};
int bench_nfns = 10;
}
