#!/usr/bin/env python3
"""send.py -- send a file to a TI-84 Plus on its USB port, through
TiLP's libraries (Ubuntu's tilp2 package brings them).

    send.py FILE.8xk      a Flash app (replaces one of the same name: the
                          calculator deletes the old one and tidies its flash
                          first, longer than the link waits -- the send times
                          out and is tried again, up to three times)
    send.py FILE.8xp/.8xv a variable
    send.py FILE...       several, in turn: send.py build/ti84/8xv/*.8xv
    send.py --probe       is the calculator there and awake?

The calculator must be on, at the home screen.
"""
import ctypes as C
import sys
import time

CABLE_USB, PORT_1, CALC_TI84P_USB = 5, 1, 13   # tilibs' enums


def connect():
    cab = C.CDLL('libticables2.so.8')
    fil = C.CDLL('libtifiles2.so.11')
    cal = C.CDLL('libticalcs2.so.13')
    cab.ticables_handle_new.restype = C.c_void_p
    cal.ticalcs_handle_new.restype = C.c_void_p
    cab.ticables_options_set_timeout.argtypes = [C.c_void_p, C.c_uint]
    for f in ('ticalcs_calc_isready', 'ticalcs_cable_detach'):
        getattr(cal, f).argtypes = [C.c_void_p]
    cal.ticalcs_cable_attach.argtypes = [C.c_void_p, C.c_void_p]
    cal.ticalcs_calc_send_app2.argtypes = [C.c_void_p, C.c_char_p]
    cal.ticalcs_calc_send_var2.argtypes = [C.c_void_p, C.c_int, C.c_char_p]
    cal.ticalcs_error_get.argtypes = [C.c_int, C.POINTER(C.c_char_p)]
    cab.ticables_library_init()
    fil.tifiles_library_init()
    cal.ticalcs_library_init()
    cable = cab.ticables_handle_new(CABLE_USB, PORT_1)
    calc = cal.ticalcs_handle_new(CALC_TI84P_USB)
    cab.ticables_options_set_timeout(cable, 600)    # 60 s: replacing an app
    # makes the calculator delete the old one and tidy its flash first
    return cal, calc, cable


def check(cal, what, err):
    if err:
        msg = C.c_char_p()
        cal.ticalcs_error_get(err, C.byref(msg))
        text = (msg.value or b'').decode(errors='replace').split('\n')[0]
        sys.exit('send: %s: error %d %s' % (what, err, text))


def send(cal, calc, cable, arg):
    """-> the handles, new ones if a retry made them"""
    name = arg.encode()
    if arg.lower().endswith('.8xk'):
        for tries in range(3):
            err = cal.ticalcs_calc_send_app2(calc, name)
            if err not in (4, 6) or tries == 2:
                break
            sys.stderr.write('send: no answer (error %d): the calculator may be'
                             ' tidying its flash; again in 15 s\n' % err)
            cal.ticalcs_cable_detach(calc)
            time.sleep(15)
            cal, calc, cable = connect()
            check(cal, 'no calculator on USB', cal.ticalcs_cable_attach(calc, cable))
        check(cal, 'sending ' + arg, err)
    else:
        check(cal, 'sending ' + arg, cal.ticalcs_calc_send_var2(calc, 0, name))
    print('send: %s sent' % arg)
    return cal, calc, cable


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cal, calc, cable = connect()
    check(cal, 'no calculator on USB', cal.ticalcs_cable_attach(calc, cable))
    check(cal, 'the calculator does not answer (on? home screen?)',
          cal.ticalcs_calc_isready(calc))
    if sys.argv[1:] == ['--probe']:
        print('send: the calculator is there')
    else:
        for arg in sys.argv[1:]:
            cal, calc, cable = send(cal, calc, cable, arg)
    cal.ticalcs_cable_detach(calc)


if __name__ == '__main__':
    main()
