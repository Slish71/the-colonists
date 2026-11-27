"""Amstrad CPC disc images (.dsk): read, add, replace and delete files.

Handles standard ("MV - CPC") and extended ("EXTENDED CPC DSK") images in
AMSDOS DATA format (sectors #C1-#C9, 9 a track, 1K blocks, the directory in
blocks 0-1, 64 entries) - the format the game's disc is built in.

  d = Disk.open("game.dsk")
  d.files()                    -> ["COLONIST.BIN", "MAP0001.BIN", ...]
  d.read("MAP0001.BIN")        -> the file's data (without its AMSDOS header)
  d.write("MAP0003.BIN", data, load=0x2E00)   (binary file with a header)
  d.delete("MAP0003.BIN")
  d.free_k()                   -> 1K blocks free
  d.save()                     (back to the same file, or d.save(path))"""
import struct

SEC = 512
FIRST = 0xC1
PER_TRACK = 9
BLOCKS = 180                    # 40 tracks x 9 x 512 / 1024
DIR_BLOCKS = 2
ENTRIES = 64


def split_name(name):
    base, _, ext = name.upper().partition(".")
    return base[:8].ljust(8).encode("ascii"), ext[:3].ljust(3).encode("ascii")


def amsdos_header(name, data, load, exe=0, ftype=2):
    h = bytearray(128)
    base, ext = split_name(name)
    h[1:9] = base
    h[9:12] = ext
    h[18] = ftype
    struct.pack_into("<H", h, 21, load)
    struct.pack_into("<H", h, 24, len(data))
    struct.pack_into("<H", h, 26, exe)
    h[64:67] = len(data).to_bytes(3, "little")
    struct.pack_into("<H", h, 67, sum(h[0:67]) & 0xFFFF)
    return bytes(h)


class Disk:
    def __init__(self, raw, path=None):
        self.raw = bytearray(raw)
        self.path = path
        sig = bytes(self.raw[:8])
        self.extended = sig == b"EXTENDED"
        if not (self.extended or sig == b"MV - CPC"):
            raise ValueError("not a CPC disc image (.dsk)")
        ntracks, nsides = self.raw[0x30], self.raw[0x31]
        if nsides != 1:
            raise ValueError("only single-sided images are supported")
        self.sectors = {}                    # (track, id) -> offset in raw
        off = 0x100
        for t in range(ntracks):
            if self.extended:
                size = self.raw[0x34 + t] * 256
            else:
                size = struct.unpack_from("<H", self.raw, 0x32)[0]
            if size == 0:
                continue
            tr = off
            n = self.raw[tr + 0x15]
            p = tr + 0x100
            for i in range(n):
                info = tr + 0x18 + i * 8
                sid = self.raw[info + 2]
                ln = struct.unpack_from("<H", self.raw, info + 6)[0] if self.extended else (128 << self.raw[info + 3])
                if not ln:
                    ln = 128 << self.raw[info + 3]
                self.sectors[(self.raw[info], sid)] = p
                p += ln
            off += size
        if (0, FIRST) not in self.sectors:
            raise ValueError("this disc image is not in AMSDOS data format")

    @classmethod
    def open(cls, path):
        with open(path, "rb") as f:
            return cls(f.read(), path)

    def save(self, path=None):
        path = path or self.path
        tmp = path + ".new"
        with open(tmp, "wb") as f:
            f.write(self.raw)
        import os
        os.replace(tmp, path)

    # -- blocks and sectors
    def _sector(self, n):
        """Logical sector n (0 = track 0, #C1) -> offset."""
        return self.sectors[(n // PER_TRACK, FIRST + n % PER_TRACK)]

    def _read_block(self, b):
        a, c = self._sector(b * 2), self._sector(b * 2 + 1)
        return bytes(self.raw[a:a + SEC] + self.raw[c:c + SEC])

    def _write_block(self, b, data):
        data = data.ljust(1024, b"\x1a")
        for k in range(2):
            o = self._sector(b * 2 + k)
            self.raw[o:o + SEC] = data[k * SEC:(k + 1) * SEC]

    def _dir(self):
        d = self._read_block(0) + self._read_block(1)
        return [bytearray(d[i * 32:(i + 1) * 32]) for i in range(ENTRIES)]

    def _put_dir(self, ents):
        d = b"".join(bytes(e) for e in ents)
        self._write_block(0, d[:1024])
        self._write_block(1, d[1024:])

    @staticmethod
    def _ename(e):
        base = bytes(c & 0x7F for c in e[1:9]).decode("ascii", "replace").rstrip()
        ext = bytes(c & 0x7F for c in e[9:12]).decode("ascii", "replace").rstrip()
        return f"{base}.{ext}" if ext else base

    # -- files
    def files(self):
        seen = []
        for e in self._dir():
            if e[0] != 0xE5 and e[0] < 16:
                n = self._ename(e)
                if n not in seen:
                    seen.append(n)
        return seen

    def read(self, name):
        name = name.upper()
        exts = sorted((e for e in self._dir() if e[0] != 0xE5 and e[0] < 16 and self._ename(e) == name),
                      key=lambda e: e[12])
        if not exts:
            raise FileNotFoundError(name)
        data = b""
        for e in exts:
            recs = e[15]
            blocks = [b for b in e[16:32] if b]
            chunk = b"".join(self._read_block(b) for b in blocks)
            data += chunk[:recs * 128]
        h = data[:128]
        if len(data) >= 128 and struct.unpack_from("<H", h, 67)[0] == sum(h[0:67]) & 0xFFFF:
            length = int.from_bytes(h[64:67], "little")
            return data[128:128 + length]
        return data

    def delete(self, name):
        name = name.upper()
        ents = self._dir()
        for e in ents:
            if e[0] != 0xE5 and e[0] < 16 and self._ename(e) == name:
                e[0] = 0xE5
        self._put_dir(ents)

    def _used(self, ents):
        used = set(range(DIR_BLOCKS))
        for e in ents:
            if e[0] != 0xE5 and e[0] < 16:
                used |= {b for b in e[16:32] if b}
        return used

    def free_k(self):
        return BLOCKS - len(self._used(self._dir()))

    def write(self, name, data, load=0, exe=0):
        """Add (or replace) a binary file, with an AMSDOS header."""
        self.delete(name)
        body = amsdos_header(name, data, load, exe) + data
        body += b"\x1a" * (-len(body) % 128)
        nblocks = (len(body) + 1023) // 1024
        ents = self._dir()
        used = self._used(ents)
        free = [b for b in range(DIR_BLOCKS, BLOCKS) if b not in used]
        if len(free) < nblocks:
            raise IOError(f"not enough room on the disc: {name} needs {nblocks}K, {len(free)}K free")
        slots = [i for i, e in enumerate(ents) if e[0] == 0xE5]
        nexts = (nblocks + 15) // 16
        if len(slots) < nexts:
            raise IOError("the disc's directory is full")
        blocks = free[:nblocks]
        for i, b in enumerate(blocks):
            self._write_block(b, body[i * 1024:(i + 1) * 1024])
        base, ext = split_name(name)
        recs_total = len(body) // 128
        for x in range(nexts):
            e = bytearray(32)
            e[0] = 0
            e[1:9] = base
            e[9:12] = ext
            e[12] = x
            part = blocks[x * 16:(x + 1) * 16]
            e[15] = min(128, recs_total - x * 128)
            e[16:16 + len(part)] = bytes(part)
            ents[slots[x]] = e
        self._put_dir(ents)


if __name__ == "__main__":
    import sys
    d = Disk.open(sys.argv[1])
    for n in d.files():
        print(n, len(d.read(n)))
    print(d.free_k(), "K free")
