;;; peek-tests.el --- Test definitions for peek  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; URL: https://github.com/conao3/peek.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Test definitions for `peek'.


;;; Code:

(require 'cort)
(require 'grep)
(require 'peek)

(defmacro peek-tests--with-grep-buffer (&rest body)
  "Eval BODY in a selected grep buffer which points to sample files."
  (declare (indent 0) (debug t))
  `(let* ((dir (file-name-as-directory (make-temp-file "peek-tests-" t)))
          (file (expand-file-name "a.txt" dir))
          (default-directory dir)
          (inhibit-message t))
     (unwind-protect
         (save-window-excursion
           (with-temp-file file
             (insert "foo 1\nbar 2\nfoo 3\n"))
           (with-temp-buffer
             (setq default-directory dir)
             (insert "a.txt:1:foo 1\na.txt:3:foo 3\n")
             (grep-mode)
             (delete-other-windows)
             (switch-to-buffer (current-buffer))
             (goto-char (point-min))
             ,@body))
       (remove-hook 'post-command-hook 'peek-mode--hook-function)
       (let ((buf (get-file-buffer file)))
         (when buf (kill-buffer buf)))
       (delete-directory dir t))))

(defun peek-tests--count-peek (fn)
  "Return how many times `peek-error-noselect' is called while FN runs."
  (let* ((count 0)
         (advice (lambda (&rest _args) (setq count (1+ count)))))
    (advice-add 'peek-error-noselect :before advice)
    (unwind-protect
        (funcall fn)
      (advice-remove 'peek-error-noselect advice))
    count))

(defun peek-tests--move-in-grep-buffer ()
  "Move to the next line and run `post-command-hook'."
  (forward-line 1)
  (run-hooks 'post-command-hook))

(defun peek-tests--move-in-other-buffer ()
  "Run `post-command-hook' in a buffer where `peek-mode' is not enabled."
  (with-temp-buffer
    (run-hooks 'post-command-hook)))

(defun peek-tests--hook-state ()
  "Return whether the hook function is in the local and the global hook."
  (list (and (local-variable-p 'post-command-hook)
             (memq 'peek-mode--hook-function post-command-hook)
             t)
        (and (memq 'peek-mode--hook-function
                   (default-value 'post-command-hook))
             t)))

(defun peek-tests--hook-state-after (&rest args)
  "Return the hook state after calling `peek-mode' with each of ARGS."
  (peek-tests--with-grep-buffer
    (mapc #'peek-mode args)
    (peek-tests--hook-state)))

(defun peek-tests--count-after (fn &rest args)
  "Return peek count of FN after calling `peek-mode' with each of ARGS."
  (peek-tests--with-grep-buffer
    (mapc #'peek-mode args)
    (peek-tests--count-peek fn)))

(defun peek-tests--peek-error (split)
  "Return the file and the line selected by `peek-error'.
If SPLIT is non-nil, show a peek window before calling it."
  (peek-tests--with-grep-buffer
    (when split
      (split-window)
      (peek-mode 1))
    (forward-line 1)
    (peek-error)
    (with-current-buffer (window-buffer (selected-window))
      (list (equal buffer-file-name file)
            (line-number-at-pos)))))

(defun peek-tests--peek-error-noselect ()
  "Return the state after `peek-error-noselect'.
The value is whether the grep window is still selected and whether
the peek window shows the file."
  (peek-tests--with-grep-buffer
    (let ((grep-window (selected-window)))
      (forward-line 1)
      (peek-error-noselect)
      (list (eq grep-window (selected-window))
            (equal (buffer-file-name (window-buffer peek-window)) file)))))

(defun peek-tests--peek-error-in-mode (&rest modes)
  "Return the result of `peek-error-noselect' after calling each of MODES.
The value is t if the file is peeked, or the error message."
  (peek-tests--with-grep-buffer
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert "a.txt:1: error foo\na.txt:3: error foo\n"))
    (mapc #'funcall modes)
    (goto-char (point-min))
    (condition-case err
        (equal (buffer-file-name (peek-error-noselect)) file)
      (error (error-message-string err)))))

(cort-deftest peek-mode-hook
  '((:equal (peek-tests--hook-state-after 1) '(t nil))
    (:equal (peek-tests--hook-state-after 1 -1) '(nil nil))))

(cort-deftest peek-mode-follow
  '((:= (peek-tests--count-after #'peek-tests--move-in-grep-buffer 1) 1)
    (:= (peek-tests--count-after #'peek-tests--move-in-other-buffer 1) 0)
    (:= (peek-tests--count-after #'peek-tests--move-in-grep-buffer 1 -1) 0)
    (:= (peek-tests--count-after #'peek-tests--move-in-other-buffer 1 -1) 0)))

(cort-deftest peek-error
  '((:equal (peek-tests--peek-error nil) '(t 3))
    (:equal (peek-tests--peek-error t) '(t 3))
    (:equal (peek-tests--peek-error-noselect) '(t t))))

(cort-deftest peek-error-supported-mode
  '((:equal (peek-tests--peek-error-in-mode #'compilation-mode) t)
    (:equal (peek-tests--peek-error-in-mode #'text-mode #'compilation-minor-mode) t)
    (:equal (peek-tests--peek-error-in-mode #'text-mode #'compilation-shell-minor-mode) t)
    (:equal (peek-tests--peek-error-in-mode #'text-mode)
            "Major-mode: text-mode is not supported")))

;; (provide 'peek-tests)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; peek-tests.el ends here
