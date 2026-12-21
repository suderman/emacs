;;; suderman-images.el --- Image viewing -*- lexical-binding: t; -*-

;;; Commentary:
;; Loupe zooms, pans, pages through, and animates images and PDFs, and
;; shows a folder as a gallery.  This module fits it to Meow, Doom Modeline,
;; Dirvish, and terminal frames, and adds clipboard copy.

;;; Code:

(require 'suderman-paths)
(require 'suderman-files)
(require 'suderman-meow)

(defvar image-animate-loop)
(defvar image-mode-map)
(defvar meow-cursor-type-motion)
(defvar meow-cursor-type-default)
(defvar doom-modeline-buffer-file-name-style)
(defvar doc-view-resolution)
(defvar doc-view-continuous)
(defvar suderman/sideways-scroll)
(defvar loupe-mode)
(defvar loupe-image-mode-map)
(defvar loupe-gallery-mode-map)
(declare-function loupe-mode "loupe" (&optional arg))
(declare-function loupe-left "loupe" ())
(declare-function loupe-right "loupe" ())
(declare-function loupe-up "loupe" ())
(declare-function loupe-down "loupe" ())
(declare-function loupe-gallery-selected-file "loupe-gallery")
(declare-function loupe-gallery-quit "loupe-gallery")

(defun suderman/loupe-activate ()
  "Enable `loupe-mode' lazily on the first image or document buffer."
  (require 'loupe)
  (unless (bound-and-true-p loupe-mode)
    (loupe-mode 1)))

(use-package loupe
  :vc (:url "https://github.com/suderman/loupe" :rev :newest)
  :ensure nil
  :if t
  :commands (loupe-mode loupe-gallery)
  :hook ((image-mode doc-view-mode pdf-view-mode) . suderman/loupe-activate)
  :init
  (setq loupe-proxy-directory (expand-file-name "image-proxy/" suderman/cache-dir))
  :config
  ;; Meow's Motion keys move point, which means nothing in an image.
  (keymap-set loupe-image-mode-map "<remap> <meow-left>" #'loupe-left)
  (keymap-set loupe-image-mode-map "<remap> <meow-right>" #'loupe-right)
  (keymap-set loupe-image-mode-map "<remap> <meow-prev>" #'loupe-up)
  (keymap-set loupe-image-mode-map "<remap> <meow-next>" #'loupe-down)
  (loupe-mode 1))

(defun suderman/image-copy-to-clipboard ()
  "Copy the current image file to the Wayland clipboard."
  (interactive)
  (unless (and buffer-file-name
               (not (file-remote-p buffer-file-name))
               (file-readable-p buffer-file-name))
    (user-error "This image is not a readable local file"))
  (require 'mailcap)
  (let ((mime-type (mailcap-file-name-to-mime-type buffer-file-name)))
    (unless (and mime-type (string-prefix-p "image/" mime-type))
      (user-error "Cannot determine an image MIME type for this file"))
    (unless (executable-find "wl-copy")
      (user-error "wl-copy is not installed"))
    (unless (eq 0
                (if (equal mime-type "image/gif")
                    (progn
                      (require 'url-util)
                      (call-process
                       "wl-copy" nil nil nil "--type" "text/uri-list"
                       (url-encode-url (concat "file://" buffer-file-name))))
                  (call-process "wl-copy" buffer-file-name nil nil
                                "--type" mime-type)))
      (user-error "wl-copy failed"))
    (message "Copied %s to the clipboard"
             (file-name-nondirectory buffer-file-name))))

(defun suderman/image-mode-setup ()
  "Prepare Image mode for Meow Motion state."
  (when (derived-mode-p 'image-mode)
    (when (and (bound-and-true-p meow-global-mode)
               (not (and (bound-and-true-p meow-mode)
                         (bound-and-true-p meow-motion-mode)
                         (eq meow--current-state 'motion))))
      (meow-mode 1))
    ;; Meow's cursor would frame and blink around the whole image.  Meow
    ;; resets a nil cursor to its default type, so hide that one too.
    ;; Doom Modeline's usual style looks for a project, which lists the
    ;; whole directory: 1.2 s per photo in a phone's camera folder.
    (setq-local meow-cursor-type-motion nil
                meow-cursor-type-default nil
                doom-modeline-buffer-file-name-style 'file-name)))

(defun suderman/image-metadata-graphic-frame (arguments)
  "Measure images on a GUI frame while a terminal frame is selected.
Animation timers call `image-metadata' with ARGUMENTS lacking a frame, which
fails and kills a GUI animation whenever a daemon's terminal frame is in use."
  (if (or (cadr arguments) (display-graphic-p))
      arguments
    (list (car arguments) (seq-find #'display-graphic-p (frame-list)))))

(advice-add 'image-metadata :filter-args #'suderman/image-metadata-graphic-frame)

(setq image-animate-loop t)

(with-eval-after-load 'image-mode
  (keymap-set image-mode-map "," #'suderman/ibuffer-toggle)
  (keymap-set image-mode-map "." #'suderman/dirvish)
  (keymap-set image-mode-map "c" #'suderman/image-copy-to-clipboard))

(defun suderman/gallery-setup ()
  "Give the gallery its own letter keys and vertical-only touch scrolling."
  (suderman/meow-off)
  (setq-local suderman/sideways-scroll (list nil nil t)))

(defun suderman/gallery-dirvish ()
  "Close the gallery and show its folder in Dirvish at the selected image."
  (interactive)
  (let ((file (loupe-gallery-selected-file)))
    (loupe-gallery-quit)
    ;; A gallery opened from Dirvish has just restored it.
    (unless (with-current-buffer (window-buffer) (derived-mode-p 'dired-mode))
      (suderman/dirvish file))))

(with-eval-after-load 'loupe-gallery
  (keymap-set loupe-gallery-mode-map "SPC" #'meow-keypad)
  (keymap-set loupe-gallery-mode-map "." #'suderman/gallery-dirvish)
  (keymap-set loupe-gallery-mode-map "," #'suderman/ibuffer-toggle)
  (add-hook 'loupe-gallery-mode-hook #'suderman/gallery-setup))

(with-eval-after-load 'doc-view
  ;; Android renders PDFs with Termux's Ghostscript; render sharp enough
  ;; to zoom, and keep pages flowing.
  (setq doc-view-resolution 200
        doc-view-continuous t))

(add-hook 'image-mode-hook #'suderman/image-mode-setup)
(add-hook 'find-file-hook #'suderman/image-mode-setup t)

(dolist (buffer (buffer-list))
  (with-current-buffer buffer
    (when (derived-mode-p 'image-mode)
      (suderman/image-mode-setup))))

(provide 'suderman-images)
;;; suderman-images.el ends here
