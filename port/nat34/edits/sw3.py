W = 'C:/Users/lovas/Claude/God Of War II/ext/PS2Recomp-nat34/ps2xRuntime/src/lib/'
EDITS = [
(W + 'vu/ps2_vu1_pkt.inl',
'''    inline Game &game()
    {
        static Game g;
        return g;
    }
''',
'''    inline Game g_game; // gow2-nat34: a namespace-scope object (a function-local one with std::map members is guarded)
    inline Game &game() { return g_game; }
'''),
]
