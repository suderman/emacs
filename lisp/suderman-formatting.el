;;; suderman-formatting.el --- Automatic code formatting -*- lexical-binding: t; -*-

;;; Commentary:
;; Format saved buffers with project treefmt configuration when available,
;; falling back to Apheleia's language-specific formatters elsewhere.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'use-package)

(defvar apheleia-formatter)
(defvar apheleia-formatters)
(defvar apheleia-mode-alist)
(declare-function apheleia--get-formatters "apheleia-formatters")
(declare-function apheleia-format-buffer "apheleia")

(defun suderman/formatting--treefmt-root (file)
  "Return local FILE's enclosing treefmt project root, or nil."
  (when (and file (not (file-remote-p file)))
    (locate-dominating-file file "treefmt.nix")))

(cl-defun suderman/formatting-treefmt
    (&key buffer scratch callback &allow-other-keys)
  "Format BUFFER through treefmt asynchronously, writing the result into SCRATCH.
CALLBACK follows the formatter function protocol used by Apheleia."
  (let ((file (buffer-local-value 'buffer-file-name buffer))
        temp-file
        stderr-buf)
    (condition-case err
        (let ((root (suderman/formatting--treefmt-root file)))
          (unless root
            (error "No enclosing treefmt.nix for %s" file))
          (setq temp-file
                (make-nearby-temp-file
                 (expand-file-name ".apheleia-" (file-name-directory file))
                 nil
                 (concat "." (file-name-nondirectory file))))
          (with-current-buffer scratch
            (let ((coding-system-for-write buffer-file-coding-system))
              (write-region nil nil temp-file nil 'silent)))
          (setq stderr-buf (generate-new-buffer " *suderman-treefmt*"))
          (let ((default-directory root)
                (exec-path (buffer-local-value 'exec-path buffer))
                (process-environment
                 (buffer-local-value 'process-environment buffer)))
            (make-process
             :name "suderman-treefmt"
             :buffer stderr-buf
             :command (list "treefmt" (file-relative-name temp-file root))
             :connection-type 'pipe
             :noquery t
             :sentinel
             (lambda (proc _event)
               (unless (process-live-p proc)
                 (let ((status (process-exit-status proc))
                       (output (when (buffer-live-p stderr-buf)
                                 (with-current-buffer stderr-buf
                                   (string-trim (buffer-string))))))
                   (when (buffer-live-p stderr-buf)
                     (kill-buffer stderr-buf))
                   (unwind-protect
                       (if (zerop status)
                           (progn
                             (when (buffer-live-p scratch)
                               (with-current-buffer scratch
                                 (let ((coding-system-for-read buffer-file-coding-system))
                                   (erase-buffer)
                                   (insert-file-contents temp-file))))
                             (funcall callback))
                         (funcall callback
                                  (list 'error (format "treefmt failed: %s" output))))
                     (when temp-file
                       (ignore-errors (delete-file temp-file))))))))))
      (error
       (when (buffer-live-p stderr-buf) (kill-buffer stderr-buf))
       (when temp-file (ignore-errors (delete-file temp-file)))
       (funcall callback err)))))

(defun suderman/formatting-select-formatter ()
  "Prefer treefmt for the current buffer when its project configures it."
  (if (suderman/formatting--treefmt-root buffer-file-name)
      (setq-local apheleia-formatter 'suderman/treefmt)
    (when (eq apheleia-formatter 'suderman/treefmt)
      (kill-local-variable 'apheleia-formatter))))

(defun suderman/format-buffer ()
  "Format the current buffer using its project-aware formatter."
  (interactive)
  (suderman/formatting-select-formatter)
  (let ((formatters (apheleia--get-formatters)))
    (if formatters
        (apheleia-format-buffer formatters)
      (user-error "No formatter configured for %s" major-mode))))

(defun suderman/formatting-activate-apheleia ()
  "Enable `apheleia-global-mode' lazily on the first file save."
  (remove-hook 'before-save-hook #'suderman/formatting-activate-apheleia)
  (require 'apheleia)
  (unless (bound-and-true-p apheleia-global-mode)
    (apheleia-global-mode 1))
  (suderman/formatting-select-formatter))

(defun suderman/formatting-activate-envrc ()
  "Enable `envrc-global-mode' lazily on the first interactive file or idle."
  (remove-hook 'find-file-hook #'suderman/formatting-activate-envrc)
  (unless (or noninteractive (bound-and-true-p envrc-global-mode))
    (require 'envrc)
    (envrc-global-mode 1)
    (when (fboundp 'envrc-mode)
      (envrc-mode 1))))

(unless (featurep 'android)
  (use-package apheleia
    :commands (apheleia-global-mode apheleia-format-buffer apheleia--get-formatters)
    :custom
    (apheleia-formatters-respect-indent-level nil)
    (apheleia-remote-algorithm 'cancel)
    :init
    (add-hook 'before-save-hook #'suderman/formatting-activate-apheleia -90)
    :config
    (setf (alist-get 'suderman/treefmt apheleia-formatters)
          #'suderman/formatting-treefmt)
    (setf (alist-get 'alejandra apheleia-formatters)
          '("alejandra" "-q"))
    (setf (alist-get 'nix-ts-mode apheleia-mode-alist) 'alejandra)
    (dolist (mode '(python-mode python-ts-mode))
      (setf (alist-get mode apheleia-mode-alist) 'ruff))
    (setf (alist-get 'markdown-ts-mode apheleia-mode-alist) 'prettier-markdown)
    (setf (alist-get 'sql-mode apheleia-mode-alist) 'sqlfluff)
    (add-hook 'before-save-hook #'suderman/formatting-select-formatter)
    (apheleia-global-mode 1))

  ;; Enable this last so its buffer setup precedes other global minor modes.
  ;; Defer past startup so direnv does not block daemon init or batch jobs.
  (use-package envrc
    :commands (envrc-global-mode envrc-mode)
    :custom
    (envrc-show-summary-in-minibuffer nil)
    (envrc-remote nil)
    :init
    (unless noninteractive
      (add-hook 'find-file-hook #'suderman/formatting-activate-envrc -90)
      (run-with-idle-timer 0.3 nil #'suderman/formatting-activate-envrc))
    :config
    (envrc-global-mode 1)))

(provide 'suderman-formatting)
;;; suderman-formatting.el ends here
