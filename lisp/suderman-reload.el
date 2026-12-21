;;; suderman-reload.el --- Hot reload modular config -*- lexical-binding: t; -*-

;;; Commentary:
;; Reload the Suderman config modules from a running Emacs session.  This is
;; aimed at quick keybinding and command edits; restart-emacs remains the escape
;; hatch for package, early-init, and process-level changes.  Meow's Normal and
;; Motion maps are rebuilt from a stock snapshot, so deleted bindings disappear.
;; Bindings deleted from other packages' maps stay until restart.

;;; Code:

(require 'loadhist)
(require 'subr-x)

(defvar meow-global-mode)
(declare-function meow-global-mode "meow-core" (&optional arg))

(defconst suderman/reload-excluded-features '(suderman-reload)
  "Suderman features that `suderman/reload-config' should not unload.")

(defun suderman/reload--quoted-symbol (form)
  "Return the quoted symbol in FORM, or nil."
  (when (and (consp form)
             (eq (car form) 'quote)
             (symbolp (cadr form)))
    (cadr form)))

(defun suderman/reload--user-init-file ()
  "Return the init file path used by `suderman/reload-config'."
  (let ((file (or user-init-file
                  (expand-file-name "init.el" user-emacs-directory))))
    (if (string-suffix-p ".elc" file)
        (string-remove-suffix "c" file)
      file)))

(defun suderman/reload--config-modules ()
  "Return ordered `suderman-*' modules required by the user init file."
  (let ((init-file (suderman/reload--user-init-file))
        features)
    (with-temp-buffer
      (insert-file-contents init-file)
      (goto-char (point-min))
      (condition-case nil
          (while t
            (let* ((form (read (current-buffer)))
                   (feature (and (consp form)
                                 (eq (car form) 'require)
                                 (suderman/reload--quoted-symbol (cadr form)))))
              (when (and feature
                         (string-prefix-p "suderman-" (symbol-name feature))
                         (not (memq feature features))
                         (not (memq feature suderman/reload-excluded-features)))
                (push feature features))))
        (end-of-file nil)))
    (nreverse features)))

(defun suderman/pull-config ()
  "Run `git pull' asynchronously in `user-emacs-directory'."
  (interactive)
  (let ((default-directory user-emacs-directory))
    (async-shell-command "git pull" "*Emacs config pull*")))

(defun suderman/reload--feature-functions (features)
  "Return a hash table of functions defined by FEATURES in `load-history'."
  (let ((funcs (make-hash-table :test #'eq)))
    (dolist (feature features)
      (when-let* (((featurep feature))
                  (file (feature-file feature))
                  (entry (assoc file load-history)))
        (dolist (item (cdr entry))
          (when (and (consp item) (eq (car item) 'defun) (symbolp (cdr item)))
            (puthash (cdr item) t funcs)))))
    funcs))

(defun suderman/reload--detach-callbacks (features)
  "Remove advice and `*-functions' callbacks owned by FEATURES before unloading.
`unload-feature' cleans standard `*-hook' variables, but leaves advice and
`*-functions' lists pointing at functions that are about to become void."
  (let ((funcs (suderman/reload--feature-functions features)))
    (when (> (hash-table-count funcs) 0)
      (mapatoms
       (lambda (sym)
         (when (and (fboundp sym) (advice--p (symbol-function sym)))
           (let (to-remove)
             (advice-mapc
              (lambda (fn _props)
                (when (and (symbolp fn)
                           (or (gethash fn funcs)
                               (not (fboundp fn))))
                  (push fn to-remove)))
              sym)
             (dolist (fn to-remove)
               (advice-remove sym fn))))
         (when (and (boundp sym)
                    (string-suffix-p "-functions" (symbol-name sym)))
           (let ((val (default-value sym)))
             (when (proper-list-p val)
               (dolist (fn val)
                 (when (and (symbolp fn)
                            (or (gethash fn funcs)
                                (not (fboundp fn))))
                   (remove-hook sym fn)))))))))))

(defun suderman/reload--unload-feature (feature)
  "Unload FEATURE when it is loaded."
  (when (featurep feature)
    (unload-feature feature t)))

(defun suderman/reload--restore-major-modes (buffer-modes)
  "Restore BUFFER-MODES changed while unloading configuration modules."
  (dolist (entry buffer-modes)
    (let ((buffer (car entry))
          (mode (cdr entry)))
      (when (and (buffer-live-p buffer)
                 (not (eq (buffer-local-value 'major-mode buffer) mode))
                 (fboundp mode))
        (with-current-buffer buffer
          (funcall mode))))))

(defun suderman/reload-config ()
  "Reload Suderman config modules without restarting Emacs."
  (interactive)
  (let* ((modules (suderman/reload--config-modules))
         (buffer-modes
          (mapcar (lambda (buffer)
                    (cons buffer (buffer-local-value 'major-mode buffer)))
                  (buffer-list)))
         (meow-was-enabled (bound-and-true-p meow-global-mode)))
    (unless modules
      (user-error "No suderman modules found in %s"
                  (suderman/reload--user-init-file)))
    (suderman/reload--detach-callbacks modules)
    (dolist (feature (reverse modules))
      (suderman/reload--unload-feature feature))
    (dolist (feature modules)
      (require feature))
    (suderman/reload--restore-major-modes buffer-modes)
    (when (and meow-was-enabled
               (not (bound-and-true-p meow-global-mode))
               (fboundp 'meow-global-mode))
      (meow-global-mode 1))
    (message "Reloaded %d modules: %s"
             (length modules)
             (mapconcat #'symbol-name modules ", "))))

(provide 'suderman-reload)
;;; suderman-reload.el ends here
