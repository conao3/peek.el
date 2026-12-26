;;; peek.el --- Show peek window for grep  -*- lexical-binding: t; -*-

;; Copyright (C) 2020  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 0.0.1
;; Keywords: convenience
;; Package-Requires: ((emacs "26.1"))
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

;; Enable `peek-mode' in a grep or compilation buffer to preview the
;; source location as you move through results.  Use `peek-error' to
;; select the preview and `peek-quit' to close it.


;;; Code:

(defgroup peek nil
  "Show peek window for grep."
  :group 'convenience
  :link '(url-link :tag "Github" "https://github.com/conao3/peek.el"))


(require 'compile)

(defvar compilation-arrow-overlay)

(defcustom peek-window-side 'below
  "Preferred side for a new preview window.
If the results window cannot be split on this side, try the other
side.  Existing preview windows are not moved."
  :type '(choice (const :tag "Below the results" below)
                 (const :tag "To the right of the results" right))
  :group 'peek)

(defvar-local peek-window nil "The window used by peek.")
(defvar-local peek--last-location nil
  "The results window, line start, and tick of the last automatic preview.")

(defun peek--owner-p (window)
  "Return non-nil if WINDOW records the current buffer as its owner."
  (and (window-live-p window)
       (eq (window-parameter window 'peek-owner) (current-buffer))))

(defun peek--window-p (window)
  "Return non-nil if WINDOW is this buffer's preview window."
  (and (peek--owner-p window)
       (eq (window-dedicated-p window) 'peek)))

(defun peek--close ()
  "Close the preview window owned by the current buffer."
  (let ((window peek-window))
    (setq peek-window nil)
    (when (peek--owner-p window)
      (set-window-parameter window 'peek-owner nil)
      ;; Changing the displayed buffer clears dedication but keeps parameters.
      (when (eq (window-dedicated-p window) 'peek)
        (set-window-dedicated-p window nil)
        (unless (eq window (frame-root-window (window-frame window)))
          (save-current-buffer (delete-window window))))))
  (remove-hook 'change-major-mode-hook #'peek--close t)
  (remove-hook 'kill-buffer-hook #'peek--close t))

(defun peek--split-window ()
  "Split the results window for a preview, or signal a user error."
  (let* ((window (selected-window))
         (primary (if (eq peek-window-side 'right) 'right 'below))
         (fallback (if (eq primary 'below) 'right 'below)))
    (or (ignore-errors (split-window window nil primary))
        (ignore-errors (split-window window nil fallback))
        (progn
          ;; Let the hook retry this result once there is room.
          (setq peek--last-location nil)
          (user-error "Not enough room for a peek window")))))

(defun peek--show (buffer position)
  "Show BUFFER at POSITION in the preview window."
  (unless (and (peek--window-p peek-window)
               (eq (window-frame peek-window) (selected-frame))
               (not (eq peek-window (selected-window))))
    (let ((window (peek--split-window)))
      (peek--close)
      (setq peek-window window)
      (set-window-parameter window 'peek-owner (current-buffer))
      (add-hook 'change-major-mode-hook #'peek--close nil t)
      (add-hook 'kill-buffer-hook #'peek--close nil t)))
  (set-window-buffer peek-window buffer)
  (set-window-dedicated-p peek-window 'peek)
  (set-window-point peek-window position))

;;;###autoload
(defun peek-error ()
  "Preview the source location at point and select its window."
  (interactive)
  (peek-error-noselect)
  (select-window peek-window)
  (current-buffer))

;;;###autoload
(defun peek-error-noselect ()
  "Preview the source location at point and return its buffer.
Keep the results window selected."
  (interactive)
  (unless (compilation-buffer-p (current-buffer))
    (user-error "Major-mode: %s is not supported" major-mode))
  (unless (eq (current-buffer) (window-buffer))
    (user-error "Select the results window before previewing"))
  (let* ((display-buffer-overriding-action
          '((display-buffer-same-window) (inhibit-same-window . nil)))
         (location (save-excursion
                     (save-window-excursion
                       (compilation-next-error 0)
                       ;; Resolve the diagnostic without the cursor and hooks
                       ;; that accompany an ordinary next-error visit.
                       (let ((compilation-current-error (point))
                             (compilation-context-lines nil)
                             (compilation-arrow-overlay nil)
                             (overlay-arrow-position nil)
                             (compilation-highlight-regexp nil)
                             (next-error-highlight nil))
                         (funcall next-error-function 0 nil))
                       (cons (window-buffer) (window-point))))))
    (peek--show (car location) (cdr location))
    (car location)))

;;;###autoload
(defun peek-quit ()
  "Close the preview and turn off automatic previewing."
  (interactive)
  (let* ((window (selected-window))
         (owner (and (eq (window-dedicated-p window) 'peek)
                     (window-parameter window 'peek-owner)))
         (results (and (buffer-live-p owner) (get-buffer-window owner))))
    (if (buffer-live-p owner)
        (with-current-buffer owner (peek-mode -1))
      (peek-mode -1))
    (cond
     ((window-live-p results) (select-window results))
     ((and (buffer-live-p owner) (window-live-p window))
      (switch-to-buffer owner)))))

(defun peek-mode--hook-function ()
  "Preview the source location when point moves to another results line."
  (when (eq (current-buffer) (window-buffer))
    (let ((location (list (selected-window) (line-beginning-position)
                          (buffer-chars-modified-tick))))
      (unless (equal peek--last-location location)
        (setq peek--last-location location)
        (let ((inhibit-message t)
              (message-log-max nil)
              (use-dialog-box nil))
          (ignore-errors
            (minibuffer-with-setup-hook
                (lambda () (user-error "Automatic preview cannot prompt"))
              (peek-error-noselect))))))))

(defvar peek-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map [remap next-error-no-select] #'compilation-next-error)
    (define-key map [remap previous-error-no-select] #'compilation-previous-error)
    map)
  "Keymap for `peek-mode'.")

;;;###autoload
(define-minor-mode peek-mode
  "Preview source locations as point moves through compilation results."
  :lighter " peek"
  :group 'peek
  (setq peek--last-location nil)
  (if peek-mode
      (if (compilation-buffer-p (current-buffer))
          (add-hook 'post-command-hook #'peek-mode--hook-function nil t)
        (setq peek-mode nil)
        (user-error "Major-mode: %s is not supported" major-mode))
    (remove-hook 'post-command-hook #'peek-mode--hook-function t)
    (peek--close)))

(provide 'peek)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; peek.el ends here
