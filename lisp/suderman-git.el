;;; suderman-git.el --- Git status, hunks, and conflicts -*- lexical-binding: t; -*-

;;; Commentary:
;; Magit owns repository operations, diff-hl shows live file changes, and
;; built-in smerge-mode handles conflict markers.

;;; Code:

(require 'use-package)
(require 'suderman-windows)

(declare-function magit-after-save-refresh-status "magit-mode")
(declare-function magit-display-buffer-same-window-except-diff-v1 "magit-mode")
(declare-function magit-mode-bury-buffer "magit-mode")
(declare-function magit-section-backward "magit-section")
(declare-function magit-section-forward "magit-section")
(declare-function meow-insert "meow")
(declare-function transient-quit-one "transient")

(use-package transient
  :ensure nil
  :config
  (keymap-set transient-base-map "<escape>" #'transient-quit-one))

(defun suderman/magit-setup ()
  "Let Magit's native keys own the current buffer."
  (suderman/meow-off)
  (keymap-local-set "j" #'magit-section-forward)
  (keymap-local-set "k" #'magit-section-backward))

(defun suderman/magit-after-save-refresh-status ()
  "Refresh local Magit status after saving, without remote Git probes."
  (unless (file-remote-p default-directory)
    (magit-after-save-refresh-status)))

(defun suderman/git-commit-start-insert ()
  "Enter Meow Insert state when the commit summary is blank."
  (when (and (bound-and-true-p meow-mode) (bobp) (eolp))
    (meow-insert)))

(use-package magit
  :commands (magit-branch-checkout
             magit-stage-files
             magit-unstage-files
             magit-log-current
             magit-blame-addition
             magit-blame-echo
             magit-diff-buffer-file
             magit-dispatch
             magit-file-dispatch
             magit-log-buffer-file
             magit-status)
  :init
  (setq magit-display-buffer-function
        #'magit-display-buffer-same-window-except-diff-v1
        magit-diff-refine-hunk t
        magit-revision-insert-related-refs nil)
  :config
  (remove-hook 'after-save-hook #'magit-after-save-refresh-status)
  (add-hook 'after-save-hook #'suderman/magit-after-save-refresh-status)
  (add-hook 'magit-mode-hook #'suderman/magit-setup)
  (add-hook 'git-commit-setup-hook #'suderman/git-commit-start-insert)
  (add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh)
  (keymap-set magit-mode-map "." #'magit-mode-bury-buffer)
  (keymap-set magit-mode-map "C-SPC" #'meow-keypad)
  (suderman/install-keys magit-mode-map suderman/window-keys)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'magit-mode)
        (suderman/magit-setup)))))

(defun suderman/diff-hl-activate ()
  "Enable `global-diff-hl-mode' lazily on the first visited file."
  (remove-hook 'find-file-hook #'suderman/diff-hl-activate)
  (unless (or noninteractive (bound-and-true-p global-diff-hl-mode))
    (require 'diff-hl)
    (global-diff-hl-mode 1)
    (diff-hl-flydiff-mode 1)
    (when (fboundp 'diff-hl-mode)
      (diff-hl-mode 1))))

(use-package diff-hl
  :commands (global-diff-hl-mode diff-hl-mode diff-hl-magit-post-refresh
             diff-hl-next-hunk diff-hl-previous-hunk diff-hl-revert-hunk
             diff-hl-stage-current-hunk diff-hl-unstage-file
             diff-hl-show-hunk diff-hl-diff-goto-hunk)
  :custom
  (diff-hl-disable-on-remote t)
  (diff-hl-update-async t)
  :init
  (unless noninteractive
    (add-hook 'find-file-hook #'suderman/diff-hl-activate 90))
  :config
  (global-diff-hl-mode 1)
  (diff-hl-flydiff-mode 1))

(provide 'suderman-git)
;;; suderman-git.el ends here
