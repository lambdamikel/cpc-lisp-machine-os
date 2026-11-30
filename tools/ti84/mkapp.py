#!/usr/bin/env python3
"""mkapp.py -- make a TI-84 Plus Flash app from 16 KB page images.

    mkapp.py [--key KEYFILE] OUT PAGE0.bin PAGE1.bin ...

Page 0 starts with the app header (80 0F ...).  The pages are joined,
the last one cut after its last byte that is not FF, and the header's
length field (80 0F, four bytes, big-endian: the length after it) set.

OUT.app is the data as it lies in flash, first page first, for
tools/ti84/ti84run's `app` command.  With --key, the app is signed and
OUT.8xk written too, the file TiLP sends to the calculator.

Signing follows Benjamin Moody's RabbitSign: a Rabin signature of the
data's MD5 with TI's freeware key 0104 -- the key TI gave out for free
apps (RabbitSign's keys/0104.key: lines of a byte count and then the
bytes, little-endian, for n, p and q).  The key file is not in this
repo: point --key (or $TI84_KEY) at it.
"""
import hashlib
import os
import sys
import time


def fix(pages):
    data = bytearray()
    for i, p in enumerate(pages):
        if len(p) != 0x4000:
            sys.exit('mkapp: page %d is %d bytes, not 16 KB' % (i, len(p)))
        if p[0] == 0xFF:
            sys.exit('mkapp: page %d starts with FF (the OS would erase it'
                     ' when it moves the app)' % i)
        data += p
    end = len(data)
    while end > (len(pages) - 1) * 0x4000 and data[end - 1] == 0xFF:
        end -= 1
    data = data[:end]
    if data[0:2] != b'\x80\x0f':
        sys.exit('mkapp: no 80 0F header on page 0')
    i = data.find(b'\x80\x81', 0, 128)
    if i < 0 or data[i + 2] != len(pages):
        sys.exit('mkapp: the header says %s pages, there are %d'
                 % ('no' if i < 0 else data[i + 2], len(pages)))
    # The signature must not cross into a page of its own (RabbitSign
    # adds a page then; we would rather know), and a length of 55 mod 64
    # fails on the TI-83+ BE's boot code: a zero more.
    if (len(data) + 69 + 0x3FFF) >> 14 != (len(data) + 0x3FFF) >> 14:
        sys.exit('mkapp: the last page is too full for the signature')
    if len(data) % 64 == 55:
        data.append(0)
    data[2:6] = (len(data) - 6).to_bytes(4, 'big')
    return data


# ---------------------------------------------------------------- Rabin

def read_key(path):
    vals = []
    for line in open(path):
        line = line.strip()
        if not line:
            continue
        count = int(line[0:2], 16)
        raw = bytes.fromhex(line[2:2 + 2 * count])
        vals.append(int.from_bytes(raw, 'little'))
    n, p, q = vals[0], vals[1], vals[2]
    if p * q != n:
        sys.exit('mkapp: %s: p * q is not n' % path)
    return n, p, q


def applyf(m, n, f):
    r = m * 256 + 1
    if f == 0:
        return n - 2 * r
    if f == 1:
        return n - r
    if f == 2:
        return r
    return 2 * r


def legendre(a, p):
    t = pow(a % p, (p - 1) // 2, p)
    return -1 if t == p - 1 else t


def sqrtm(x, p):
    if p % 8 == 5:
        r = pow(x, (p + 3) // 8, p)
        if (r * r - x) % p:
            r = r * pow(2, (p - 1) // 4, p) % p
        return r
    return pow(x, (p + 1) // 4, p)


FTAB = [2, 99, 99, 1,  2, 1, 0, 3,  2, 3, 0, 1,
        2, 0, 1, 3,    2, 99, 99, 3,  2, 3, 1, 0,
        2, 0, 3, 1,    2, 1, 3, 0,  2, 99, 99, 1]


def sign(data, key):
    n, p, q = key
    m = int.from_bytes(hashlib.md5(data).digest(), 'little')
    mm = applyf(m, n, 2)
    f = FTAB[(0 if legendre(mm, p) == 1 else 1)
             + (0 if legendre(mm, q) == 1 else 2)
             + ((q % 8 - 3) // 2) * 4 + ((p % 8 - 3) // 2) * 12]
    if f == 99:
        sys.exit('mkapp: unsuitable key')
    mm = applyf(m, n, f)
    r, s = sqrtm(mm, p), sqrtm(mm, q)          # root number 0
    qinv = pow(q, p - 2, p)
    sig = ((r - s) * qinv % p) * q + s
    if sig * sig % n != mm:
        sys.exit('mkapp: the signature does not check')
    raw = sig.to_bytes((sig.bit_length() + 7) // 8, 'little')
    out = bytearray(b'\x02\x2d') + bytes([len(raw)]) + raw
    out += b'\x00' if f == 0 else bytes([1, f])
    last = len(data) & 0x3FFF
    while len(out) < 96 and last + len(out) < 0x3FFF:
        out.append(0xFF)
    return bytes(out)


# ---------------------------------------------------------------- .8xk

def hexrec(addr, rtype, data):
    s = (len(data) + (addr >> 8) + addr + rtype + sum(data)) & 0xFF
    return ':%02X%04X%02X%s%02X' % (len(data), addr & 0xFFFF, rtype,
                                    data.hex().upper(), (-s) & 0xFF)


def field(hdr, fid):
    """The value of a one-byte header field 80 x1 (RabbitSign's 0x80x0)."""
    i = hdr.find(bytes([fid >> 8, (fid & 0xF0) | 1]), 0, 128)
    return hdr[i + 2] if i >= 0 else 0


def write_8xk(path, data):
    recs = []
    for i in range(0, len(data), 0x4000):
        recs.append(hexrec(0, 2, (i >> 14).to_bytes(2, 'big')))
        page = data[i:i + 0x4000]
        for j in range(0, len(page), 0x20):
            recs.append(hexrec(0x4000 + j, 0, page[j:j + 0x20]))
    recs.append(':00000001FF')
    text = '\r\n'.join(recs).encode()
    t = time.localtime()
    bcd = lambda v: ((v // 10) << 4) | (v % 10)
    name = bytes(data[data.find(b'\x80\x48', 0, 128) + 2:][:8]).rstrip(b' \0')
    hdr = bytearray(78)
    hdr[0:8] = b'**TIFL**'
    hdr[8], hdr[9] = field(data, 0x8020), field(data, 0x8030)
    hdr[10], hdr[11] = 0x01, 0x88
    hdr[12:16] = bytes([bcd(t.tm_mon), bcd(t.tm_mday),
                        bcd(t.tm_year // 100), bcd(t.tm_year % 100)])
    hdr[16] = len(name)
    hdr[17:17 + len(name)] = name
    hdr[48], hdr[49] = 0x73, 0x24             # TI-83 Plus family, an app
    hdr[74:78] = len(text).to_bytes(4, 'little')
    open(path, 'wb').write(bytes(hdr) + text)


def main():
    args = sys.argv[1:]
    key = os.environ.get('TI84_KEY')
    if args[:1] == ['--key']:
        key = args[1]
        args = args[2:]
    if len(args) < 2:
        sys.exit(__doc__)
    out = args[0]
    if out.endswith('.app') or out.endswith('.8xk'):
        out = out[:-4]
    data = fix([open(f, 'rb').read() for f in args[1:]])
    if key:
        data += sign(bytes(data), read_key(key))
        write_8xk(out + '.8xk', data)
    open(out + '.app', 'wb').write(data)
    print('mkapp: %s.app%s, %d pages, %d bytes%s'
          % (out, ' and .8xk' if key else '', len(args) - 1, len(data),
             ', signed' if key else ''))


if __name__ == '__main__':
    main()
