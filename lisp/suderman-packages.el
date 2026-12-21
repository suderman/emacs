;;; suderman-packages.el --- package.el and use-package bootstrap -*- lexical-binding: t; -*-

;;; Commentary:
;; `use-package' forms across lisp/ declare every package.  On NixOS the flake
;; reads those forms and supplies the packages, so `:ensure' finds them
;; installed.  Android, a brand-new package not yet in Nix, and `:vc' Git
;; packages fall through to package.el under ~/.local/share/emacs/elpa.

;;; Code:

(require 'package)

(defvar package-vc-selected-packages)
(declare-function package-vc-upgrade-all "package-vc" ())

(defvar suderman/package-vc-specs nil
  "Package specs from `use-package' :vc forms, keyed by package name.")

(defun suderman/package-vc-remember-spec (arg &optional _local-path)
  "Remember the package spec in the `use-package' :vc ARG.
use-package skips installed packages, and package-vc saves a spec only
on first install, so the config is the reliable source."
  (pcase-let ((`(,name ,spec ,_rev) arg))
    (when spec
      (setf (alist-get name suderman/package-vc-specs) spec))))

(advice-add 'use-package-vc-install :before
            #'suderman/package-vc-remember-spec)

(defun suderman/package-quickstart-stamp ()
  "Return a fingerprint of installed package trees for quickstart invalidation."
  (let* ((elpa-dir (and (stringp package-user-dir)
                        (file-directory-p package-user-dir)
                        package-user-dir))
         (elpa-entries
          (when elpa-dir
            (mapcar (lambda (entry)
                      (let ((path (expand-file-name entry elpa-dir)))
                        (cons entry
                              (file-attribute-modification-time
                               (file-attributes path)))))
                    (directory-files elpa-dir nil "\\`[^.]")))))
    (list emacs-version package-user-dir package-directory-list elpa-entries)))

(defun suderman/package-quickstart-stamp-file ()
  "Return the stamp file path beside `package-quickstart-file'."
  (concat package-quickstart-file ".stamp"))

(defun suderman/package-quickstart-refresh (&rest _)
  "Rebuild `package-quickstart-file' and record its environment stamp."
  (when (and (stringp package-quickstart-file)
             (file-writable-p (file-name-directory package-quickstart-file)))
    (ignore-errors
      (let ((inhibit-message t)
            (byte-compile-warnings nil)
            (warning-minimum-level :emergency)
            (display-buffer-alist
             (cons '("\\`\\*Compile-Log\\*\\'" (display-buffer-no-window))
                   display-buffer-alist))
            (had-compile-log (get-buffer "*Compile-Log*")))
        (package-quickstart-refresh)
        (unless had-compile-log
          (when-let* ((log (get-buffer "*Compile-Log*")))
            (kill-buffer log))))
      (with-temp-file (suderman/package-quickstart-stamp-file)
        (prin1 (suderman/package-quickstart-stamp) (current-buffer))))))

(defun suderman/package-activate ()
  "Activate installed packages using quickstart cache when still current."
  (let* ((stamp-file (suderman/package-quickstart-stamp-file))
         (quickstart-base (file-name-sans-extension package-quickstart-file))
         (cached (and (or (file-readable-p (concat quickstart-base ".elc"))
                          (file-readable-p package-quickstart-file))
                      (file-readable-p stamp-file)
                      (ignore-errors
                        (with-temp-buffer
                          (insert-file-contents stamp-file)
                          (read (current-buffer)))))))
    (if (and cached (equal cached (suderman/package-quickstart-stamp)))
        (progn
          (load quickstart-base nil 'nomessage)
          (setq package--initialized t))
      (package-activate-all)
      (suderman/package-quickstart-refresh))))

(defun suderman/package-upgrade-all ()
  "Upgrade mutable packages without confirmation.
Nix supplies archive packages on Linux, so only Android upgrades them here.
Git packages such as Edger and meow-purrsist upgrade everywhere."
  (interactive)
  (require 'package-vc)
  (when (eq system-type 'android)
    (package-upgrade-all nil))
  ;; The rebuild after each pull reads specs such as Edger's :lisp-dir from
  ;; this variable, but custom.el may lack them.  Merge without saving.
  (pcase-dolist (`(,name . ,spec) suderman/package-vc-specs)
    (setf (alist-get name package-vc-selected-packages) spec))
  (package-vc-upgrade-all)
  (suderman/package-quickstart-refresh))

(advice-add 'package-install :after #'suderman/package-quickstart-refresh)
(advice-add 'package-vc-install :after #'suderman/package-quickstart-refresh)

(defun suderman/package-import-keyring-from-android-assets
    (function &optional file)
  "Call FUNCTION with a physical copy when Android keyring FILE is an asset."
  (if (and (eq system-type 'android)
           file
           (string-match-p "\\`/assets/" (expand-file-name file)))
      (let ((temporary (make-temp-file "package-keyring-")))
        (unwind-protect
            (progn
              ;; Android assets are visible to Emacs but not external GPG.
              (copy-file file temporary t)
              (funcall function temporary))
          (ignore-errors (delete-file temporary))))
    (funcall function file)))

(when (eq system-type 'android)
  (advice-add 'package-import-keyring :around
              #'suderman/package-import-keyring-from-android-assets))

(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/")))

;; Activate installed packages without reading the cached archive listings.
;; Installing a missing package fetches fresh listings on demand.
(setq package-quickstart t)
(suderman/package-activate)

(require 'use-package)

(setq use-package-always-ensure t
      use-package-always-defer t
      use-package-expand-minimally t)

(defun suderman/package-available-p (name)
  "Return non-nil when package or library NAME is installed."
  (or (featurep name)
      (memq name package-activated-list)
      (package-installed-p name)
      (locate-library (symbol-name name))))

;; Keep startup usable when an optional package cannot be installed.
(add-to-list 'use-package-defaults
             '(:if (lambda (name _args)
                     (list 'suderman/package-available-p (list 'quote name)))
               t))

(provide 'suderman-packages)
;;; suderman-packages.el ends here
