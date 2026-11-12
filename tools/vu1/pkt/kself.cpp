// gow2-nat10: the typed kernels (ps2_vu1_pkt_vtx.inl) against their oracle kernels on random register files and VU memory
// (vu1pktKSelfTest in ps2_vu1_pkt.inl). usage (WSL root, built by build.sh <arch> <harness> kself): kself [iterations] [seed]
#include <cstdint>
#include <cstdio>
#include <cstdlib>

int vu1pktKSelfTest(uint32_t seed, int iters);

int main(int argc, char **argv)
{
    const int iters = argc > 1 ? std::atoi(argv[1]) : 20000;
    const uint32_t seed = argc > 2 ? static_cast<uint32_t>(std::strtoul(argv[2], nullptr, 0)) : 1u;
    const int bad = vu1pktKSelfTest(seed, iters);
    std::printf("kself: %d iterations, seed %u, %d differing\n", iters, seed, bad);
    return bad ? 1 : 0;
}
