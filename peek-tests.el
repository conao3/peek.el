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

(require 'cl-lib)
(require 'ert)
(require 'grep)
(require 'peek)

(defmacro peek-tests--with-grep-buffer (&rest body)
  "Eval BODY in a selected grep buffer which points to sample files."
  (declare (indent 0) (debug t))
  `(let* ((dir (file-name-as-directory (make-temp-file "peek-tests-" t)))
          (file (expand-file-name "a.txt" dir))
          (results (generate-new-buffer "*peek-tests-results*"))
          (default-directory dir)
          (inhibit-message t))
     (unwind-protect
         (save-window-excursion
           ;; Older batch Emacs starts with a 10-column root window.
           (when (< (window-total-width) (* 2 window-min-width))
             (set-frame-size (selected-frame) 80 24))
           (with-temp-file file
             (insert "foo 1\nbar 2\nfoo 3\n"))
           (with-current-buffer results
             (setq default-directory dir)
             (insert "a.txt:1:foo 1\na.txt:3:foo 3\n")
             (grep-mode)
             (delete-other-windows)
             (switch-to-buffer (current-buffer))
             (goto-char (point-min))
             ,@body))
       (when (buffer-live-p results) (kill-buffer results))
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
    (save-window-excursion
      ;; The hook ignores buffers outside the selected window.
      (switch-to-buffer (current-buffer))
      (run-hooks 'post-command-hook))))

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
If SPLIT is non-nil, first split the results window and enable `peek-mode'."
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

(ert-deftest peek-mode-hook ()
  (should (equal (peek-tests--hook-state-after 1) '(t nil)))
  (should (equal (peek-tests--hook-state-after 1 -1) '(nil nil))))

(ert-deftest peek-mode-follow ()
  (should (= (peek-tests--count-after #'peek-tests--move-in-grep-buffer 1) 1))
  (should (= (peek-tests--count-after #'peek-tests--move-in-other-buffer 1) 0))
  (should (= (peek-tests--count-after #'peek-tests--move-in-grep-buffer 1 -1) 0))
  (should (= (peek-tests--count-after #'peek-tests--move-in-other-buffer 1 -1) 0)))

(ert-deftest peek-error ()
  (should (equal (peek-tests--peek-error nil) '(t 3)))
  (should (equal (peek-tests--peek-error t) '(t 3)))
  (should (equal (peek-tests--peek-error-noselect) '(t t))))

(ert-deftest peek-error-supported-mode ()
  (should (eq (peek-tests--peek-error-in-mode #'compilation-mode) t))
  (should (eq (peek-tests--peek-error-in-mode #'text-mode #'compilation-minor-mode) t))
  (should (eq (peek-tests--peek-error-in-mode #'text-mode #'compilation-shell-minor-mode) t))
  (should (equal (peek-tests--peek-error-in-mode #'text-mode)
                 "Major-mode: text-mode is not supported")))

(defun peek-tests--preview-lifecycle ()
  "Return the state after previewing, moving, focusing and quitting."
  (peek-tests--with-grep-buffer
    (let* ((results (selected-window))
           (other (split-window-right))
           (other-buffer (get-buffer-create " *peek-tests-other*"))
           preview)
      (unwind-protect
          (progn
            (set-window-buffer other other-buffer)
            (peek-mode 1)
            (run-hooks 'post-command-hook)
            (setq preview peek-window)
            (forward-line 1)
            (run-hooks 'post-command-hook)
            (list (eq peek-window preview)
                  (eq (selected-window) results)
                  (with-selected-window preview (line-number-at-pos))
                  (eq (window-buffer other) other-buffer)
                  (progn (call-interactively #'peek-error)
                         (eq (selected-window) preview))
                  (progn (call-interactively #'peek-quit)
                         (eq (selected-window) results))
                  (window-live-p preview)
                  peek-mode
                  (eq (window-buffer other) other-buffer)))
        (kill-buffer other-buffer)))))

(defun peek-tests--preserve-visible-source ()
  "Return the points of the preview and an existing source window."
  (peek-tests--with-grep-buffer
    (let* ((source (find-file-noselect file))
           (other (split-window-right)))
      (set-window-buffer other source)
      (set-window-point other 1)
      (forward-line 1)
      (peek-error-noselect)
      (list (window-point peek-window) (window-point other)))))

(defun peek-tests--close-after (&rest cleanup)
  "Return whether a preview remains after calling CLEANUP."
  (peek-tests--with-grep-buffer
    (peek-error-noselect)
    (let ((preview peek-window))
      (mapc #'funcall cleanup)
      (window-live-p preview))))

(defun peek-tests--repurposed-window ()
  "Return whether disabling peek releases a repurposed window."
  (peek-tests--with-grep-buffer
    (peek-mode 1)
    (peek-error-noselect)
    (let ((preview peek-window))
      (set-window-buffer preview (get-buffer-create "*scratch*"))
      (peek-mode -1)
      (and (window-live-p preview)
           (not (window-parameter preview 'peek-owner))))))

(defun peek-tests--refresh-after-mode-toggle ()
  "Return the preview line after toggling the mode on the same result."
  (peek-tests--with-grep-buffer
    (peek-mode 1)
    (run-hooks 'post-command-hook)
    (peek-mode -1)
    (peek-mode 1)
    (run-hooks 'post-command-hook)
    (with-selected-window peek-window (line-number-at-pos))))

(defun peek-tests--empty-result ()
  "Return the state after trying to preview a line without a result."
  (peek-tests--with-grep-buffer
    (peek-mode 1)
    (run-hooks 'post-command-hook)
    (let ((preview peek-window)
          (results (selected-window))
          (inhibit-read-only t))
      (goto-char (point-max))
      (insert "\nNo match here.\n")
      (forward-line -1)
      (let ((position (point)))
        (run-hooks 'post-command-hook)
        (list (condition-case err
                  (peek-error-noselect)
                (error (error-message-string err)))
              (= (point) position)
              (eq (selected-window) results)
              (eq peek-window preview)
              (with-selected-window preview (line-number-at-pos)))))))

(defun peek-tests--refresh-after-output ()
  "Return the preview line when output arrives at the current line."
  (peek-tests--with-grep-buffer
    (goto-char (point-max))
    (peek-mode 1)
    (run-hooks 'post-command-hook)
    (save-excursion
      (let ((inhibit-read-only t))
        (insert "a.txt:3:foo 3\n")))
    (run-hooks 'post-command-hook)
    (with-selected-window peek-window (line-number-at-pos))))

(defun peek-tests--missing-file ()
  "Return whether automatic preview reaches a missing-file prompt."
  (peek-tests--with-grep-buffer
    (let ((inhibit-read-only t)
          attempted prompted)
      (goto-char (point-max))
      (insert "missing.txt:1:foo\n")
      (forward-line -1)
      (peek-mode 1)
      (cl-letf (((symbol-function 'read-file-name)
                 (lambda (&rest _args)
                   (setq attempted t)
                   (run-hooks 'minibuffer-setup-hook)
                   (setq prompted t)
                   file)))
        (run-hooks 'post-command-hook))
      (list attempted prompted (window-live-p peek-window)))))

(defun peek-tests--navigation-bindings ()
  "Return navigation commands with peek enabled and after disabling it."
  (peek-tests--with-grep-buffer
    (peek-mode 1)
    (let ((active (mapcar #'command-remapping
                          '(next-error-no-select previous-error-no-select))))
      (peek-mode -1)
      (append active
              (mapcar #'command-remapping
                      '(next-error-no-select previous-error-no-select))))))

(ert-deftest peek-preview-window ()
  (should (equal (peek-tests--preview-lifecycle) '(t t 3 t t t nil nil t)))
  (should (equal (peek-tests--preserve-visible-source) '(13 1)))
  (should-not (peek-tests--close-after #'fundamental-mode))
  (should-not (peek-tests--close-after #'kill-buffer))
  (should (peek-tests--repurposed-window))
  (should (equal (peek-tests--navigation-bindings)
                 '(compilation-next-error compilation-previous-error nil nil))))

(ert-deftest peek-preview-refresh ()
  (should (= (peek-tests--refresh-after-mode-toggle) 1))
  (should (= (peek-tests--refresh-after-output) 3))
  (should (equal (peek-tests--empty-result) '("No grep hit here" t t t 1)))
  (should (equal (peek-tests--missing-file) '(t nil nil))))

(ert-deftest peek-preview-preserves-next-error-state ()
  (peek-tests--with-grep-buffer
    (let* ((old-error (point-marker))
           (old-arrow (copy-marker (point)))
           (next-error-last-buffer (get-buffer-create " *peek-tests-next-error*"))
           (old-next-error-buffer next-error-last-buffer)
           (next-error-hook (list (lambda () (ert-fail "Preview ran next-error-hook")))))
      (unwind-protect
          (progn
            (setq compilation-current-error old-error
                  overlay-arrow-position old-arrow)
            (forward-line 1)
            (let ((point-before (point)))
              (peek-error-noselect)
              (should (= (point) point-before))
              (should (eq compilation-current-error old-error))
              (should (eq overlay-arrow-position old-arrow))
              (should (eq next-error-last-buffer old-next-error-buffer))
              (should (= (with-selected-window peek-window (line-number-at-pos)) 3))))
        (kill-buffer old-next-error-buffer)))))

(ert-deftest peek-preview-follows-selected-results-window ()
  (peek-tests--with-grep-buffer
    (let ((other (split-window-right)))
      (peek-mode 1)
      (run-hooks 'post-command-hook)
      (let ((preview peek-window))
        (with-selected-window other
          (goto-char (point-min))
          (should (= 1 (peek-tests--count-peek
                        (lambda () (run-hooks 'post-command-hook)
                          (run-hooks 'post-command-hook)))))
          (should (eq peek-window preview)))))))

(ert-deftest peek-preview-defaults-below-results ()
  (peek-tests--with-grep-buffer
    (let ((peek-window-side 'below)
          (results (selected-window)))
      (peek-error-noselect)
      (should (> (nth 1 (window-edges peek-window))
                 (nth 1 (window-edges results))))
      (should (= (car (window-edges peek-window))
                 (car (window-edges results)))))))

(ert-deftest peek-preview-prefers-right-of-results ()
  (peek-tests--with-grep-buffer
    (let ((peek-window-side 'right)
          (results (selected-window)))
      (peek-error-noselect)
      (should (> (car (window-edges peek-window))
                 (car (window-edges results))))
      (should (eq (selected-window) results)))))

(ert-deftest peek-preview-falls-back-when-right-split-does-not-fit ()
  (peek-tests--with-grep-buffer
    (let ((peek-window-side 'right)
          (window-min-width (1+ (/ (window-total-width) 2)))
          (results (selected-window)))
      (peek-error-noselect)
      (should (> (nth 1 (window-edges peek-window))
                 (nth 1 (window-edges results))))
      (should (eq (selected-window) results)))))

(ert-deftest peek-preview-reports-no-room ()
  (peek-tests--with-grep-buffer
    (let ((results (selected-window))
          sides)
      (cl-letf (((symbol-function 'split-window)
                 (lambda (_window _size side &rest _args)
                   (push side sides)
                   (error "Cannot split fixture window"))))
        (should (equal (should-error (peek-error-noselect) :type 'user-error)
                       '(user-error "Not enough room for a peek window"))))
      (should (equal sides '(right below)))
      (should (eq (selected-window) results))
      (should-not peek-window))))

(ert-deftest peek-preview-recovers-when-room-returns ()
  (peek-tests--with-grep-buffer
    (peek-mode 1)
    (let ((window-min-height (window-total-height))
          (window-min-width (window-total-width)))
      (run-hooks 'post-command-hook)
      (should-not peek-window))
    (should (= 1 (peek-tests--count-peek
                  (lambda () (run-hooks 'post-command-hook)
                    (run-hooks 'post-command-hook)))))
    (should (equal (buffer-file-name (window-buffer peek-window)) file))))

(ert-deftest peek-preview-reuses-window-across-source-files ()
  (peek-tests--with-grep-buffer
    (let ((other-file (expand-file-name "b.txt" dir))
          (inhibit-read-only t))
      (unwind-protect
          (progn
            (with-temp-file other-file
              (insert "other 1\nother 2\n"))
            (peek-error-noselect)
            (let ((preview peek-window))
              (goto-char (point-max))
              (insert "b.txt:2:other 2\n")
              (forward-line -1)
              (should (equal (buffer-file-name (peek-error-noselect)) other-file))
              (should (eq peek-window preview))
              (should (= (with-selected-window preview (line-number-at-pos)) 2))))
        (let ((buffer (get-file-buffer other-file)))
          (when buffer (kill-buffer buffer)))))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; peek-tests.el ends here
