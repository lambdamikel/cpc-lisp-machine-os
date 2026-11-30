;;; CPC Lisp on the TI-84 Plus: a test of the real calculator -- the
;;; AppVars as files (this one among them: HWTEST, archived), the RAM disc
;;; on a 128 KB calculator, our own maths, the LCD's pixels, the compiler.
;;;
;;;   (load "hwtest")  then  (hwtest)     each check says yes or NO
;;;
;;; Run it first, as Lisp starts: on a 48 KB calculator string space is
;;; some 4 KB, and after the classics and ELIZA what is left is too
;;; little for lazy loading's file buffer ("out of string space").
;;;
;;; Send it first: tools/ti84/mk8xv.py mach/ti84/hwtest.lsp makes
;;; HWTEST.8xv, tools/ti84/send.py (or TiLP) sends it. It writes the
;;; AppVar HWTEMP and deletes it again; on M: (128 KB) WORK.LSP, T.FAR,
;;; B.FAR (S.FAR comes and goes). The lines it prints fit 24 columns.

(defvar *hw-yes* 0)
(defvar *hw-no* 0)
(defvar *hw-m* nil)

(defun hw-check (n what fn want)
  (format t "~D ~A: " n what)
  (let* ((r (%catch-errors (funcall fn)))
         (got (if (car r) (cdr r) (list 'error (cadr r)))))
    (if (equal got want)
        (progn (setq *hw-yes* (+ *hw-yes* 1)) (format t "yes~%"))
        (progn (setq *hw-no* (+ *hw-no* 1)) (format t "NO -- ~S~%" got)))))

(defun hw-sq (x) (* x x))
(defun hw-fib (n) (if (< n 2) n (+ (hw-fib (- n 1)) (hw-fib (- n 2)))))

(defun hw-byte (file pos)
  (with-open-file (i file) (file-position i pos) (char-code (read-char i))))

(defun hwtest ()
  (setq *hw-yes* 0 *hw-no* 0)
  (setq *hw-m* (car (%catch-errors
                     (with-open-file (o "m:hwm" :direction :output) t))))
  (format t "~%The TI-84 Plus test~%")
  (unless *hw-m* (format t "48 KB: no RAM disc M:~%"))
  (hw-check 1 "cells" #'(lambda () (length (make-list 500))) 500)
  (hw-check 2 "the compiler"
            #'(lambda () (compile 'hw-fib) (hw-fib 17))
            1597)
  (hw-check 3 "an AppVar"
            #'(lambda ()
                (list (probe-file "hwtest") (probe-file "nothere")
                      (with-open-file (i "hwtest")
                        (subseq (read-line i) 0 22))))
            '("hwtest" nil ";;; CPC Lisp on the TI"))
  (hw-check 4 "lazy loading"
            #'(lambda ()
                (fmakunbound 'hw-sq)
                (load "hwtest" :lazy t)
                (hw-sq 9))
            81)
  (hw-check 5 "saving"
            #'(lambda ()
                (save "hwtemp" 'hw-sq)
                (fmakunbound 'hw-sq)
                (load "hwtemp")
                (delete-file "hwtemp")
                (list (hw-sq 7) (probe-file "hwtemp")))
            '(49 nil))
  (when *hw-m*
    (hw-check 6 "RAM disc"
              #'(lambda ()
                  (save "m:work" 'hw-sq)
                  (fmakunbound 'hw-sq)
                  (load "m:work")
                  (list (hw-sq 7) (probe-file "m:work")))
              '(49 "m:work"))
    (hw-check 7 "far arrays"
              #'(lambda ()
                  (make-far-array "s" 10)
                  (let ((b (make-far-array "b" 30000
                                           :element-type '(unsigned-byte 8)))
                        (a (make-far-array "t" 1000)))
                    (setf (far-ref b 16000) 65)
                    (setf (far-ref b 29999) 66)
                    (setf (far-ref a 7) 42)
                    (delete-file "m:s.far")
                    (list (far-ref b 16000) (far-ref b 29999) (far-ref a 7)
                          (hw-byte "m:b.far" 16002) (hw-byte "m:b.far" 30001))))
              '(65 66 42 65 66)))
  (hw-check 8 "floats"
            #'(lambda ()
                (list (floor (* 10000 (sqrt 2.0))) (floor (* 1000 (sin 1.0)))
                      (floor (* 1000 (exp 1.0))) (floor (* 1000 (- 7.9 7)))))
            '(14142 841 2718 900))
  (hw-check 9 "pixels"
            #'(lambda ()
                (cls) (disc 320 200 40 1) (box 100 100 140 140 1)
                (prog1 (list (test 320 200) (test 120 100) (test 500 300))
                  (cls)))
            '(1 1 0))
  (format t "~%~D yes, ~D NO~%" *hw-yes* *hw-no*)
  t)
