"""Extract members of a PCSX2 .p2s savestate (zip with zstd members): python p2s.py <state.p2s> <outdir> [member ...]"""
import os, struct, sys, zipfile
import zstandard

def main():
    src, out = sys.argv[1], sys.argv[2]
    want = set(sys.argv[3:]) or {'eeMemory.bin', 'Scratchpad.bin', 'vu1Memory.bin', 'GS.bin'}
    os.makedirs(out, exist_ok=True)
    z = zipfile.ZipFile(src)
    raw = open(src, 'rb').read()
    for i in z.infolist():
        if i.filename not in want:
            continue
        o = i.header_offset
        n, e = struct.unpack('<HH', raw[o + 26:o + 30])
        data = raw[o + 30 + n + e:o + 30 + n + e + i.compress_size]
        if i.compress_type == 0:
            body = data
        elif i.compress_type == 93:
            body = zstandard.ZstdDecompressor().decompressobj().decompress(data)
        else:
            body = zipfile.ZipFile(src).read(i.filename)
        open(os.path.join(out, i.filename), 'wb').write(body)
        print(i.filename, len(body), i.file_size)

main()
