#!/usr/bin/env python3
"""Put the Lisp ROMs on the LambdaSpeak 4 card, from the command line.

    tools/card.py [-p PORT] slots                    the card's slot report
    tools/card.py [-p PORT] upload SLOT NUM FILE ... store images (CPC off!)
    tools/card.py [-p PORT] lisp                     the usual set, below
    tools/card.py [-p PORT] number SLOT NUM          renumber a slot
    tools/card.py [-p PORT] basic                    BASIC back (core slot 255)
    tools/card.py [-p PORT] off                      exit 1 unless the CPC is off

This is not an uploader of its own: it drives the GUI's Card class
(~/git/lambdaspeak4/tools/romloader.py) -- its wait_idle() and send_rom(),
the ones that are known to keep the card's console in step -- and refuses
to write flash unless kitloader.cpc_is_off() says the CPC is off.

`lisp` stores build/LISP.ROM in slot 2 as ROM 0 (the CPC then boots into
Lisp), LISPLIB.ROM in slot 5 as ROM 4, LISPLIB2.ROM in slot 0 as ROM 5 and
LISPLIB3.ROM in slot 7 as ROM 6, LISPDEMO.ROM in slot 3 as ROM 3 and
LISPVM.ROM (the bytecode machine) in slot 1 as ROM 1.
Mike's card since 2026-11-13: slot 4 is Parados (ROM 7: another session's
Vortex work moved it there from slot 2) and slot 6 the card's LS AI ROM
(ROM 2) -- never write those. The core went to slot 2, over a silenced
VDOS (Mike, 2026-11-13: "core in slot 2"); before, slot 2 was Parados
and the core in slot 4. Another Claude session works on the card too:
agree with it before using the port (two on the console interleave).
`basic` silences the core's slot again. `number` and `basic` save the
slot's number in flash ("rom: slot written"): they refuse with the CPC
on, as `upload` does. `off` is the same check alone, to put in front of
a chain of other tools' writes (dskloader.py --save, --slot...):
`tools/card.py off && ...` stops there when the CPC is on.

Since 2026-11-17 slots 0, 1, 3, 5 hold FutureOS (the card session's: its
fast ROM select runs it from the card), so `upload` and `lisp` refuse a
slot that does not hold a CPC Lisp ROM already (header version 0.9x) --
`--force` after agreeing with the card session and Mike.
"""
import os, sys, time

LS4 = os.path.expanduser('~/git/lambdaspeak4/tools')
sys.path.insert(0, LS4)
import romloader, kitloader            # noqa: E402

LISP_SET = [(2, 0, 'build/LISP.ROM'), (5, 4, 'build/LISPLIB.ROM'),
            (0, 5, 'build/LISPLIB2.ROM'), (7, 6, 'build/LISPLIB3.ROM'),
            (3, 3, 'build/LISPDEMO.ROM'), (1, 1, 'build/LISPVM.ROM')]
CORE_SLOT = 2
PROTECTED = {4: 'Parados', 6: 'the LS AI ROM'}
FORCE = False


def drain(card, until, timeout=60):
    """Print what the card's methods said; return the payload of `until`."""
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            kind, payload = card.out.get(timeout=0.5)
        except Exception:
            continue
        if kind == 'progress':
            print(f'\r  {int(payload * 100):3d}%', end='', flush=True)
            continue
        if kind == 'error':
            sys.exit(f'card: {payload}')
        if kind == until:
            return payload
        print(f'{kind}: {payload}')
    sys.exit(f'card: no {until!r} from the card')


def slots(card, port):
    card.read_slots(port)
    rows, asked, text = drain(card, 'slots')
    for r in rows:
        num = 'silent' if r['rom'] is None else f"ROM {r['rom']}"
        print(f"slot {r['slot']}: {num:7s} header {r['header']}")
    return rows


def is_ours(header):
    """A CPC Lisp ROM's header: version 0.9x, 1.0, 1.1, 1.2 or 1.3 (bytes 1,
    2 = 00 09, 01 00, 01 01, 01 02 or 01 03)."""
    return header.split()[1:3] in (['00', '09'], ['01', '00'], ['01', '01'],
                                   ['01', '02'], ['01', '03'])


def require_off(card, port):
    if not kitloader.cpc_is_off(card._open(port)):
        sys.exit('card: the CPC is on -- switch it off first (flash writes '
                 'stall the card, and a CPC running from it goes down)')


def upload(card, port, jobs):
    images = []
    for slot, num, path in jobs:
        data = open(path, 'rb').read()
        if len(data) != 16384:
            sys.exit(f'card: {path} is {len(data)} bytes, not 16384')
        if not 0 <= slot <= 7 or not (0 <= num <= 15 or num == 255):
            sys.exit(f'card: slot {slot} / ROM {num}?')
        if slot in PROTECTED:
            sys.exit(f'card: slot {slot} is {PROTECTED[slot]} -- not touching it')
        images.append((slot, num, path, data))
    require_off(card, port)
    if not FORCE:
        now = {r['slot']: r['header'] for r in slots(card, port)}
        for slot, num, path, data in images:
            if not is_ours(now.get(slot, '')):
                sys.exit(f'card: slot {slot} holds another ROM (header '
                         f'{now.get(slot)}) -- FutureOS lives in 0, 1, 3, 5 '
                         'since 2026-11-17; agree with the card session and '
                         'Mike, then --force')
    for slot, num, path, data in images:
        print(f'{path} -> slot {slot}, ROM {num}')
        card.send_rom(port, slot, num, data)
        text = drain(card, 'done')
        print('\r' + text.strip())
        if 'stored' not in text:
            sys.exit('card: not stored -- stopping')
    slots(card, port)


def main():
    global FORCE
    args = [a for a in sys.argv[1:] if a != '--force']
    FORCE = '--force' in sys.argv[1:]
    port = None
    if args[:1] == ['-p']:
        port, args = args[1], args[2:]
    if not args:
        sys.exit(__doc__)
    port = port or romloader.ports()[0]
    if not os.path.exists(port) and os.name != 'nt':
        sys.exit(f'card: no {port} -- is the card plugged in over USB?')
    os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
    card = romloader.Card()
    cmd = args[0]
    if cmd == 'slots':
        slots(card, port)
    elif cmd == 'upload' and len(args) >= 4 and len(args) % 3 == 1:
        upload(card, port, [(int(args[k]), int(args[k + 1]), args[k + 2])
                            for k in range(1, len(args), 3)])
    elif cmd == 'off':
        require_off(card, port)
        print('card: the CPC is off')
    elif cmd == 'lisp':
        upload(card, port, LISP_SET)
    elif cmd in ('number', 'basic'):
        slot, num = (CORE_SLOT, 255) if cmd == 'basic' else map(int, args[1:3])
        require_off(card, port)
        card.set_number(port, slot, num)
        print(drain(card, 'note'))
        slots(card, port)
    else:
        sys.exit(__doc__)


main()
