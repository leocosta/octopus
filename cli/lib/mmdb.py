"""Reader for local MaxMind DB files (GeoLite2, DB-IP, IPinfo): address → record.

Standard library only. The file is data from elsewhere: every offset is checked,
and anything out of place raises ValueError."""

import ipaddress
import mmap

MARKER = b"\xab\xcd\xefMaxMind.com"
META_ROOM = 128 * 1024
MAX_DEPTH = 16
MAX_FIELDS = 1000
POINTER, STRING, BYTES, MAP, ARRAY, BOOL = 1, 2, 4, 7, 11, 14
UNSIGNED = {5, 6, 9, 10}
FLOATS = {3, 15}
SIGNED = 8


class Database:
    def __init__(self, path):
        with open(path, "rb") as fh:
            try:
                self.data = mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ)
            except ValueError:
                raise ValueError("the file is empty") from None
        at = self.data.rfind(MARKER, max(0, len(self.data) - META_ROOM))
        if at < 0:
            raise ValueError("this is not a MaxMind DB file")
        self.start = at + len(MARKER)             # pointers count from here
        meta = self._value(self.start)[0]
        if not isinstance(meta, dict):
            raise ValueError("the metadata is damaged")
        self.nodes, self.size, self.version = (meta.get(k) for k in ("node_count", "record_size", "ip_version"))
        if not isinstance(self.nodes, int) or self.size not in (24, 28, 32) or self.version not in (4, 6):
            raise ValueError("the metadata is damaged")
        self.start = self.nodes * self.size // 4 + 16
        if self.start > at:
            raise ValueError("the file is cut")

    def get(self, address):
        ip = ipaddress.ip_address(address)
        if ip.version > self.version:
            return None
        bits = int(ip)                            # an IPv4 address lives under ::/96
        node = 0
        for shift in range((32 if self.version == 4 else 128) - 1, -1, -1):
            node = self._record(node, bits >> shift & 1)
            if node == self.nodes:
                return None
            if node > self.nodes:
                return self._value(self.start + node - self.nodes - 16)[0]
        raise ValueError("the search tree is damaged")

    def _take(self, at, count):
        if at < 0 or at + count > len(self.data):
            raise ValueError("the file is cut")
        return self.data[at:at + count]

    def _record(self, node, side):
        width = self.size // 4
        raw = self._take(node * width, width)
        if self.size == 28:
            high = raw[3] >> 4 if side == 0 else raw[3] & 15
            return high << 24 | int.from_bytes(raw[side * 4:side * 4 + 3], "big")
        half = width // 2
        return int.from_bytes(raw[side * half:(side + 1) * half], "big")

    def _value(self, at, depth=0, pointed=False):
        """(value, offset after it)"""
        if depth > MAX_DEPTH:
            raise ValueError("the data is nested too deep")
        control = self._take(at, 1)[0]
        at += 1
        kind = control >> 5
        if kind == POINTER:
            if pointed:
                raise ValueError("a pointer leads to a pointer")
            extra = (control >> 3 & 3) + 1
            raw = int.from_bytes(self._take(at, extra), "big")
            target = raw if extra == 4 else ((control & 7) << 8 * extra | raw) + (0, 2048, 526336)[extra - 1]
            return self._value(self.start + target, depth + 1, True)[0], at + extra
        if kind == 0:
            kind = self._take(at, 1)[0] + 7
            at += 1
        size = control & 31
        if size >= 29:
            extra = size - 28
            size = int.from_bytes(self._take(at, extra), "big") + (29, 285, 65821)[extra - 1]
            at += extra
        if kind == BOOL:
            return bool(size), at
        if kind in (MAP, ARRAY):
            return self._container(kind, size, at, depth)
        raw = self._take(at, size)
        at += size
        if kind == STRING:
            return raw.decode("utf-8", "replace"), at
        if kind in UNSIGNED:
            return int.from_bytes(raw, "big"), at
        if kind == SIGNED:
            return int.from_bytes(raw, "big", signed=size == 4), at
        if kind in FLOATS or kind == BYTES:       # never needed here
            return None, at
        raise ValueError("the data has an unknown type")

    def _container(self, kind, size, at, depth):
        if size > MAX_FIELDS:
            raise ValueError("a record has too many fields")
        if kind == ARRAY:
            items = []
            for _ in range(size):
                item, at = self._value(at, depth + 1)
                items.append(item)
            return items, at
        found = {}
        for _ in range(size):
            key, at = self._value(at, depth + 1)
            if not isinstance(key, str):
                raise ValueError("the data is damaged")
            found[key], at = self._value(at, depth + 1)
        return found, at
