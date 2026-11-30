;;; CPC Lisp -- the machine's own Lisp, in library part 0: the TI-84 Plus.

(defvar *features* '(:ti84 :cpc-lisp))

;; no speech on a TI-84 Plus: (say ...) is quiet, as the demos' (talk) asks it
(defun say (text) (declare (ignore text)) t)
