import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()


def rep(a, b):
    global s
    assert s.count(a) == 1, a[:70]
    s = s.replace(a, b)


rep("if (Pair && half && gpuPos && vi5 >= 4) // gow2-gpu4", "if (Pair && half && gpuPos && vi5 >= 3) // gow2-gpu4")
rep("""                // XYZ with the weight / ADC word in w). Here no pass computes or stores anything for vertices 0 .. n-3: their
                // raw qwords stay in the packet and the NOP qword's w lane gets the marker (the GS side packs the raw lanes,
                // the vertex stage computes what the pass would have stored). Pass n-3 runs without its stores (its
                // registers start stale, its loads of vertex n-2 set up pass n-2), passes n-2 and n-1 run whole: their two
                // vertices are CPU vertices, and every register at exit is the CPU path's.""",
    """                // XYZ with the weight / ADC word in w). Here no pass computes or stores anything for vertices 0 .. n-2: their
                // raw qwords stay in the packet and the NOP qword's w lane gets the marker (the GS side packs the raw lanes,
                // the vertex stage computes what the pass would have stored). Pass n-2 runs without its stores (its
                // registers start stale; what pass n-1 reads from it comes from its own loads of vertex n-1: f1 / ACC from
                // the XYZ, f6 from the normal and weight, f8 / f10 from RGBA / ST), pass n-1 runs whole: vertex n-1 is a
                // CPU vertex, and every register at exit is the CPU path's. f9 goes into the block with its z lane only
                // (x / y hold the prime pass's ST, w is unused), so consecutive calls share their blocks.""")
rep("""                                                       n12, n13, n14, a15, n20, n21, n22, a23, f9};""",
    """                                                       n12, n13, n14, a15, n20, n21, n22, a23,
                                                       _mm_and_ps(f9, _mm_castsi128_ps(_mm_set_epi32(0, -1, 0, 0)))};""")
rep("                while (vi5 > 2)\n", "                while (vi5 > 1)\n")
rep("                    if (vi5 > 3)\n", "                    if (vi5 > 2)\n")
rep("// pass n-3: the pass without its stores", "// pass n-2: the pass without its stores")
rep("                while (vi5 != 0) // the last two passes whole", "                while (vi5 != 0) // the last pass whole")
rep("                        if (k < stN - 2)", "                        if (k < stN - 1)")
open(p, 'w', encoding='utf-8', newline='\n').write(s)
print('ok')
