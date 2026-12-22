"""gow2-vu1vis: replay records (tools/vu1/harness, GOW_VU1N_REPLAY) from a console log's GOW_VU1PKT_DECLDUMP blocks
([vu1pkt-code] begin ... pc / top / itop, the code and data hex lines). The packet path's family runs start from zeroed
registers (vu1pkt::runFamilyRegs: vf0 = (0,0,0,1), top / itop / pc from the run), so code + data + those fields are the
whole input. Record = Vu1nRecord (ps2_vu1_native.inl): magic 'VU1N', maxCycles 65536, hash 0 (the replay's family mode
compares the family with the exact engine and does not use it), VU1State (664 bytes), code, data.
usage: decl2rec.py <out.rec> <log.txt>..."""
import re
import struct
import sys

out = open(sys.argv[1], 'wb')
n = 0
for fn in sys.argv[2:]:
    t = open(fn, 'rb').read().decode('latin1')
    for m in re.finditer(r'\[vu1pkt-code\] begin kind (-?\d+) reason (\d+) entry ([0-9a-f]+) h16k [0-9a-f]+ pc ([0-9a-f]+) top (\d+) itop (\d+)\r?\n(.*?)\[vu1pkt-code\] end', t, re.S):
        kind, reason, entry, pc, top, itop, body = m.groups()
        mem = {'code': bytearray(16384), 'data': bytearray(16384)}
        cnt = {'code': 0, 'data': 0}
        for tag, off, hx in re.findall(r'\[vu1pkt-(code|data)\] ([0-9a-f]{4}) ([0-9a-f]{128})', body):
            o = int(off, 16)
            mem[tag][o:o + 64] = bytes.fromhex(hx)
            cnt[tag] += 1
        if cnt['code'] != 256 or cnt['data'] != 256:
            print('skip (incomplete)', fn, entry, cnt)
            continue
        st = bytearray(664)
        struct.pack_into('<4f', st, 0, 0.0, 0.0, 0.0, 1.0)
        struct.pack_into('<I', st, 608, int(pc, 16))
        struct.pack_into('<II', st, 640, int(top), int(itop))
        out.write(struct.pack('<IIQ', 0x4e315556, 65536, 0) + st + mem['code'] + mem['data'])
        n += 1
        print('record', n, fn, 'kind', kind, 'reason', reason, 'entry', entry, 'pc', pc, 'top', top, 'itop', itop)
print(n, 'records')
