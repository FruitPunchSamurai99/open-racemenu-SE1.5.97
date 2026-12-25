#!/usr/bin/env python3
"""
Address Library format 1 / format 2 reader+writer + backport generator.

Format (from CommonLibSSE-NG include/REL/ID.h + src/REL/ID.cpp):
  Header:
    i32 format           (1 = legacy SE "version-*", 2 = "versionlib-*")
    i32 version[4]       (game version, e.g. 1,5,97,0)
    i32 nameLen; bytes name[nameLen]     (ignored by reader)
    i32 pointerSize      (8)
    i32 addressCount     (N)
  Entries (N x delta-encoded (id, offset)):
    u8 type
      lo nibble = id encoding:
        0: u64 id (absolute)
        1: id = prevID + 1
        2: id = prevID + u8
        3: id = prevID - u8
        4: id = prevID + u16
        5: id = prevID - u16
        6: id = u16 (absolute)
        7: id = u32 (absolute)
      hi nibble = offset encoding (format 2 only: bit 8 = divide/multiply by pointerSize):
        0: u64 offset (absolute)
        1: offset = tmp + 1
        2: offset = tmp + u8
        3: offset = tmp - u8
        4: offset = tmp + u16
        5: offset = tmp - u16
        6: offset = u16 (absolute)
        7: offset = u32 (absolute)
        where tmp = prevOffset (fmt1) or prevOffset/ptrsize when bit8 set (fmt2)
"""
import struct, csv, sys

def read_bin(path):
    data = open(path, 'rb').read()
    off = 0
    fmt, v0, v1, v2, v3, nameLen = struct.unpack_from('<iiiiii', data, off)
    off += 24
    name = data[off:off+nameLen].decode('ascii', 'replace')
    off += nameLen
    ptrSize, count = struct.unpack_from('<ii', data, off)
    off += 8
    entries = []
    prevID = 0
    prevOffset = 0
    for _ in range(count):
        t = data[off]; off += 1
        lo = t & 0xF; hi = t >> 4
        if lo == 0:   ident = struct.unpack_from('<Q', data, off)[0]; off += 8
        elif lo == 1: ident = prevID + 1
        elif lo == 2: ident = prevID + data[off]; off += 1
        elif lo == 3: ident = prevID - data[off]; off += 1
        elif lo == 4: ident = prevID + struct.unpack_from('<H', data, off)[0]; off += 2
        elif lo == 5: ident = prevID - struct.unpack_from('<H', data, off)[0]; off += 2
        elif lo == 6: ident = struct.unpack_from('<H', data, off)[0]; off += 2
        elif lo == 7: ident = struct.unpack_from('<I', data, off)[0]; off += 4
        else: raise ValueError(f'bad id type {lo}')
        tmp = (prevOffset // ptrSize) if (hi & 8) else prevOffset
        h = hi & 7
        if h == 0:   offset = struct.unpack_from('<Q', data, off)[0]; off += 8
        elif h == 1: offset = tmp + 1
        elif h == 2: offset = tmp + data[off]; off += 1
        elif h == 3: offset = tmp - data[off]; off += 1
        elif h == 4: offset = tmp + struct.unpack_from('<H', data, off)[0]; off += 2
        elif h == 5: offset = tmp - struct.unpack_from('<H', data, off)[0]; off += 2
        elif h == 6: offset = struct.unpack_from('<H', data, off)[0]; off += 2
        elif h == 7: offset = struct.unpack_from('<I', data, off)[0]; off += 4
        else: raise ValueError(f'bad offset type {h}')
        if hi & 8:
            offset *= ptrSize
        entries.append((ident, offset))
        prevID, prevOffset = ident, offset
    assert off == len(data), f'trailing bytes: read {off} of {len(data)}'
    return dict(fmt=fmt, version=(v0, v1, v2, v3), name=name, ptrSize=ptrSize,
                entries=entries)

def _enc_id(id_, prevID):
    if id_ == prevID + 1: return (1, b'')
    d = id_ - prevID
    if 0 <= d <= 0xFF: return (2, bytes([d]))
    if 0 <= d <= 0xFFFF: return (4, struct.pack('<H', d))
    if -0xFF <= d < 0: return (3, bytes([-d]))
    if -0xFFFF <= d < 0: return (5, struct.pack('<H', -d))
    if 0 <= id_ <= 0xFFFF: return (6, struct.pack('<H', id_))
    if 0 <= id_ <= 0xFFFFFFFF: return (7, struct.pack('<I', id_))
    return (0, struct.pack('<Q', id_))

def _enc_off(off_, prevOff):
    if off_ == prevOff + 1: return (1, b'')
    d = off_ - prevOff
    if 0 <= d <= 0xFF: return (2, bytes([d]))
    if 0 <= d <= 0xFFFF: return (4, struct.pack('<H', d))
    if -0xFF <= d < 0: return (3, bytes([-d]))
    if -0xFFFF <= d < 0: return (5, struct.pack('<H', -d))
    if 0 <= off_ <= 0xFFFF: return (6, struct.pack('<H', off_))
    if 0 <= off_ <= 0xFFFFFFFF: return (7, struct.pack('<I', off_))
    return (0, struct.pack('<Q', off_))

def write_bin(path, version, name, entries, fmt=2):
    """entries: list of (id, offset), will be sorted by id."""
    entries = sorted(entries, key=lambda e: e[0])
    out = bytearray()
    out += struct.pack('<iiiiii', fmt, version[0], version[1], version[2],
                       version[3], len(name))
    out += name.encode('ascii')
    out += struct.pack('<ii', 8, len(entries))
    prevID = 0; prevOff = 0
    for id_, off_ in entries:
        lo, idata = _enc_id(id_, prevID)
        hi, odata = _enc_off(off_, prevOff)
        assert not (fmt == 2 and (hi & 8)), 'encoder never sets ptrsize flag'
        out.append((hi << 4) | lo)
        out += idata + odata
        prevID, prevOff = id_, off_
    open(path, 'wb').write(bytes(out))
    return len(out)

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'info':
        h = read_bin(sys.argv[2])
        print(f"fmt={h['fmt']} version={'.'.join(map(str,h['version']))} "
              f"name={h['name']!r} ptrSize={h['ptrSize']} entries={len(h['entries'])}")
        es = h['entries']
        print(f"  id range: {es[0][0]} .. {es[-1][0]}  offset range: {hex(es[0][1])} .. {hex(max(o for _,o in es))}")
        print(f"  sorted by id: {es == sorted(es, key=lambda e: e[0])}")


def read_bin5(path):
    """Format 5 'versionlib' (dense array): fmt,ver[4],name[64],ptrSize,datafmt,count
    followed by count x u32 offsets indexed directly by id."""
    import struct as _s
    data = open(path, 'rb').read()
    fmt = _s.unpack_from('<i', data, 0)[0]
    ver = _s.unpack_from('<4i', data, 4)
    name = data[20:84].split(b'\x00')[0].decode('ascii', 'replace')
    ptr, datafmt, count = _s.unpack_from('<iii', data, 84)
    assert fmt == 5, f'not a format-5 file: fmt={fmt}'
    assert ptr == 8
    assert len(data) == 96 + 4 * count, f'size mismatch {len(data)} vs {96+4*count}'
    entries = [(i, _s.unpack_from('<I', data, 96 + 4 * i)[0])
               for i in range(count)
               if _s.unpack_from('<I', data, 96 + 4 * i)[0] != 0]
    return dict(fmt=fmt, version=ver, name=name, ptrSize=ptr, datafmt=datafmt,
                count=count, entries=entries)
