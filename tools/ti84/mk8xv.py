#!/usr/bin/env python3
"""mk8xv.py -- Lisp files as TI-84 Plus AppVars, for TiLP (tools/ti84/send.py)
to send and CPC Lisp to load.

    mk8xv.py [-r] [-o DIR] FILE...

Each FILE becomes DIR/NAME.8xv, an AppVar named as CPC Lisp names its
files on the calculator (mach/ti84/files.asm): the name before the dot,
in capitals, eight characters at most -- "eliza.lsp" is ELIZA -- and an
extension other than LSP replaces the last one with its first letter
("apfel.fas" is APFELF). The AppVar's data is the file's bytes, LF as
they are. Archived (flag &80, the default: no RAM used, kept through a
"RAM cleared"); -r: in RAM.

The file format (TI-83 Plus family): "**TI83F*", 1A 0A 00, a 42-byte
comment, the data section's length, the data section, its byte sum. The
data section: 0D 00 (the header's length), the variable's length, its
type (&15: AppVar), its name (8 bytes), its version, its flag, the
length again, then the variable: an AppVar is its size (2 bytes) and its
bytes.
"""
import argparse
import os
import sys


def ti_name(path):
    base = os.path.basename(path)
    stem, _, ext = base.partition('.')
    stem = ''.join(c for c in stem.upper() if c.isalnum())
    ext = ext.upper()
    if not stem or not stem[0].isalpha():
        stem = 'L' + stem
    if ext and ext != 'LSP':
        return (stem[:7] + ext[0])[:8]
    return stem[:8]


def appvar(name, data, archived=True):
    var = len(data).to_bytes(2, 'little') + data
    if len(var) > 0xFFFF - 32:
        sys.exit('mk8xv: %s is too big for an AppVar' % name)
    entry = (b'\x0d\x00' + len(var).to_bytes(2, 'little') + b'\x15'
             + name.encode().ljust(8, b'\0') + b'\x00'
             + (b'\x80' if archived else b'\x00')
             + len(var).to_bytes(2, 'little') + var)
    comment = b'CPC Lisp file'.ljust(42, b'\0')
    return (b'**TI83F*\x1a\x0a\x00' + comment + len(entry).to_bytes(2, 'little')
            + entry + (sum(entry) & 0xFFFF).to_bytes(2, 'little'))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('-r', '--ram', action='store_true', help='in RAM, not archived')
    ap.add_argument('-o', '--out', default='.', help='where the .8xv files go')
    ap.add_argument('files', nargs='+')
    a = ap.parse_args()
    for f in a.files:
        name = ti_name(f)
        data = open(f, 'rb').read()
        out = os.path.join(a.out, name + '.8xv')
        open(out, 'wb').write(appvar(name, data, not a.ram))
        print('mk8xv: %s -> %s (%s, %d bytes%s)' % (f, out, name, len(data),
                                                     '' if a.ram else ', archived'))


if __name__ == '__main__':
    main()
