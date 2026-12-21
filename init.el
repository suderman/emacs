;;; init.el --- Suderman's Emacs entrypoint -*- lexical-binding: t; -*-

;;; Commentary:
;; Keep this file boring: it wires together the real configuration modules in
;; dependency order.  Personal sections live under lisp/suderman-*.el so new areas can
;; grow without turning init.el back into a monolith.

;;; Code:

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))

(require 'suderman-android)
(require 'suderman-toolbar)

;; Foundations: paths before packages, packages before use-package forms.
(require 'suderman-paths)
(require 'suderman-packages)
(require 'suderman-defaults)
(require 'suderman-clipboard)
(require 'suderman-appearance)
(require 'suderman-windows)

;; Editing building blocks.
(require 'suderman-projects)
(require 'suderman-buffers)
(require 'suderman-completion)
(require 'suderman-meow)
(require 'suderman-terminal)
(require 'suderman-transfer)
(require 'suderman-files)
(require 'suderman-images)
(require 'suderman-dashboard)
(require 'suderman-markdown)
(require 'suderman-org)
(require 'suderman-mail-moves)
(require 'suderman-mail)
(require 'suderman-mail-drafts)
(require 'suderman-languages)
(require 'suderman-nix)
(require 'suderman-git)
(require 'suderman-formatting)
(require 'suderman-help)
(require 'suderman-reload)

;; Bind keys only after every command they invoke exists.
(require 'suderman-keys)

;; Keep Custom out of the hand-written config.
(when (file-exists-p custom-file)
  (load custom-file nil 'nomessage))

;; Ensure file-name handlers are restored even in batch runs (where
;; `emacs-startup-hook' does not run).
(when (fboundp 'suderman/--restore-file-name-handlers)
  (suderman/--restore-file-name-handlers))

;; Agenda membership follows the Org tree, not Custom's saved snapshot.
;; Strip org-agenda-files from Custom's user theme so neither Org's defcustom
;; nor theme switches can resurrect an old snapshot from custom.el.
(put 'org-agenda-files 'saved-value nil)
(put 'org-agenda-files 'theme-value nil)
(put 'user 'theme-settings
     (delq nil
           (mapcar (lambda (setting)
                     (unless (and (eq (car setting) 'theme-value)
                                  (eq (cadr setting) 'org-agenda-files))
                       setting))
                   (get 'user 'theme-settings))))
(setq org-agenda-files nil)
(with-eval-after-load 'org
  (setq org-agenda-files nil))

(message "Loaded Suderman's modular Emacs config")

(provide 'init)
;;; init.el ends here
