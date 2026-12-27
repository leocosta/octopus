"""A minimal MaxMind DB writer for the tests: write(path, {network: record}, ip_version)."""

import ipaddress


def encode(value):
    if isinstance(value, dict):
        return _head(7, len(value)) + b"".join(encode(k) + encode(v) for k, v in value.items())
    if isinstance(value, int):
        raw = value.to_bytes((value.bit_length() + 7) // 8, "big")
        return _head(6 if value < 2 ** 32 else 9, len(raw)) + raw
    raw = value.encode()
    return _head(2, len(raw)) + raw


def _head(kind, size):
    extended = bytes([kind - 7]) if kind > 7 else b""
    top = 0 if kind > 7 else kind << 5
    if size < 29:
        return bytes([top | size]) + extended
    return bytes([top | 29]) + extended + bytes([size - 29])


def write(path, networks, version=6, size=28):
    tree, data, offsets = [[None, None]], b"", {}
    for name, record in networks.items():
        net = ipaddress.ip_network(name)
        shift = 96 if version == 6 and net.version == 4 else 0
        bits = "0" * shift + format(int(net.network_address), f"0{net.max_prefixlen}b")[:net.prefixlen]
        offsets[name] = len(data)
        # The second half of the data is reached through a pointer, as real files do.
        body = encode(record)
        data += body + (0x2000 | len(data)).to_bytes(2, "big")
        target, node = ("data", offsets[name] + len(body)), 0
        for bit in bits[:-1]:
            if not isinstance(tree[node][int(bit)], int):
                tree.append([None, None])
                tree[node][int(bit)] = len(tree) - 1
            node = tree[node][int(bit)]
        tree[node][int(bits[-1])] = target
    count, out = len(tree), b""
    for pair in tree:
        left, right = (count if v is None else v if isinstance(v, int) else count + 16 + v[1] for v in pair)
        if size == 24:
            out += left.to_bytes(3, "big") + right.to_bytes(3, "big")
        elif size == 28:
            out += (left & 0xFFFFFF).to_bytes(3, "big") + bytes([(left >> 24) << 4 | right >> 24]) + (right & 0xFFFFFF).to_bytes(3, "big")
        else:
            out += left.to_bytes(4, "big") + right.to_bytes(4, "big")
    meta = {"node_count": count, "record_size": size, "ip_version": version, "binary_format_major_version": 2, "database_type": "Test"}
    with open(path, "wb") as fh:
        fh.write(out + b"\0" * 16 + data + b"\xab\xcd\xefMaxMind.com" + encode(meta))
