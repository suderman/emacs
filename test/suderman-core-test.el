;;; suderman-core-test.el --- Core behavior checks -*- lexical-binding: t; -*-

;;; Commentary:
;; Tests for custom behavior with enough moving parts to merit a safety net.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'suderman-appearance)
(require 'suderman-buffers)
(require 'suderman-clipboard)
(require 'suderman-completion)
(require 'suderman-defaults)
(require 'suderman-formatting)
(require 'suderman-git)
(require 'suderman-languages)
(require 'suderman-packages)
(require 'suderman-org)
(require 'suderman-projects)
(require 'suderman-reload)
(require 'suderman-windows)

;; Project roots

(defun suderman/test-project-file (file &rest sources)
  "Write project FILE whose preamble links SOURCES, then a linked heading."
  (make-directory (file-name-directory file) t)
  (with-temp-file file
    (insert "#+TITLE: Fixture\n\nRepository:\n")
    (dolist (source sources)
      (insert (format "- [[file:%s][local]]\n" source)))
    (insert "- [[file:notes.org][notes.org]]\n\n* Later links are notes\n"
            "[[file:" temporary-file-directory "][not a repository]]\n")))

(ert-deftest suderman/org-projects-share-identity-with-local-companions ()
  (let* ((home (make-temp-file "suderman-project-" t))
         (suderman/project-org-root (expand-file-name "org/projects/" home))
         (suderman/project-data-root (expand-file-name "data/projects/" home))
         (suderman/project--sources-cache (make-hash-table :test #'equal))
         (suderman/project--index nil)
         (suderman/project-index-ttl 0)
         (src (expand-file-name "src/suderman/foo/" home))
         (tools (expand-file-name "src/suderman/tools/" home))
         (data (expand-file-name "cool-comic/" suderman/project-data-root))
         (org (expand-file-name "foo/" suderman/project-org-root))
         (all-org (expand-file-name "example/" suderman/project-org-root))
         (all-src (expand-file-name "src/nonfiction/example/" home))
         (all-data (expand-file-name "example/" suderman/project-data-root))
         (buffers nil))
    (unwind-protect
        (progn
          ;; Missing roots find nothing and raise nothing.
          (should-not (suderman/project-try-work home))
          (dolist (dir (list src tools data all-src all-data))
            (make-directory dir t))
          (suderman/test-project-file (expand-file-name "foo.org" org) src tools)
          (suderman/test-project-file
           (expand-file-name "cool-comic/cool-comic.org" suderman/project-org-root) tools)
          (suderman/test-project-file (expand-file-name "example.org" all-org) all-src)
          ;; A second project links example's repository; the same-named one owns it.
          (suderman/test-project-file
           (expand-file-name "solo/solo.org" suderman/project-org-root) all-src)
          ;; Owner files, archives, and directories without a project file are not projects.
          (with-temp-file (expand-file-name "acme.org" suderman/project-org-root))
          (suderman/test-project-file
           (expand-file-name "archive/archive.org" suderman/project-org-root) src)
          (make-directory (expand-file-name "loose/" suderman/project-org-root))
          (dolist (dir '("archive/" "loose/" ""))
            (should-not (suderman/project-try-work
                         (expand-file-name dir suderman/project-org-root))))
          (dolist (entry `((,org "foo.org") (,src "README.md")
                           (,(expand-file-name "cool-comic/" suderman/project-org-root)
                            "cool-comic.org")
                           (,data "art/page-01.psd")
                           (,all-org "example.org")
                           (,all-src "tools/export.py")
                           (,all-data "video/trailer.kdenlive")
                           (,(expand-file-name "solo/" suderman/project-org-root)
                            "solo.org")))
            (let ((file (expand-file-name (cadr entry) (car entry))))
              (make-directory (file-name-directory file) t)
              (unless (file-exists-p file)
                (with-temp-file file (insert "sample")))
              (let ((buffer (generate-new-buffer "project-fixture")))
                (push buffer buffers)
                (with-current-buffer buffer
                  (setq buffer-file-name file
                        default-directory (file-name-directory file))))))
          (dolist (name '("foo" "cool-comic" "example" "solo"))
            (let* ((root (expand-file-name (concat name "/") suderman/project-org-root))
                   (project (project-current nil root)))
              (should (suderman/project-p project))
              (should (equal (project-root project) root))
              (should (equal (project-name project) name))
              (should (equal (length (project-buffers project))
                             (pcase name
                               ("foo" 2)
                               ("cool-comic" 2)
                               ("solo" 1)
                               (_ 3))))
              (dolist (buffer (project-buffers project))
                (should (equal (project-current nil
                                                (buffer-local-value 'default-directory buffer))
                               project)))))
          (pcase-dolist (`(,dir . ,name) `((,src . "foo") (,data . "cool-comic")
                                           (,all-src . "example") (,all-data . "example")))
            (let ((project (project-current nil (expand-file-name "nested/deeper/" dir))))
              (should (equal (project-name project) name))
              (should (equal (project-current nil dir) project))))
          ;; Two projects link tools, and neither is named for it.
          (should-not (suderman/project-try-work tools))
          (should (equal (project-external-roots
                          (project-current nil (expand-file-name "solo/" suderman/project-org-root)))
                         (list all-src)))
          (let ((project (project-current nil all-org)))
            (require 'ibuffer)
            (should (equal (length (project-external-roots project)) 2))
            (should (equal (length (project-files project)) 2))
            ;; project-find-file passes the canonical root explicitly.
            (let ((project-files-relative-names t))
              (should (equal (length (project-files project (list all-org))) 2))
              (should (cl-every #'file-name-absolute-p
                                (project-files project (list all-org)))))
            (dolist (entry `((,all-src "tools/export.py" "src/tools/export.py")
                             (,all-data "video/trailer.kdenlive"
                                        "data/video/trailer.kdenlive")))
              (let ((buffer (cl-find-if
                             (lambda (buffer)
                               (equal (buffer-local-value 'buffer-file-name buffer)
                                      (expand-file-name (cadr entry) (car entry))))
                             buffers)))
                (should (equal (ibuffer-make-column-suderman-project-file-relative
                                buffer ?\s)
                               (caddr entry)))))
            (should (= (length (project-files project (list all-data))) 1))
            (should (= (length (project-files project
                                             (cons all-org (project-external-roots project)))) 3))
            (let ((default-directory all-src)
                  offered)
              (cl-letf (((symbol-function 'project--read-file-name)
                         (lambda (_project _prompt files &rest _)
                           (setq offered files)
                           (car files)))
                        ((symbol-function 'find-file) #'ignore))
                (project-find-file)
                (should (= (length offered) 2))
                (project-or-external-find-file)
                (should (= (length offered) 3))))
            (delete-directory all-data t)
            (should-not (suderman/project-try-work all-data))
            (should (equal (project-external-roots project) (list all-src)))
            (should (= (length (project-buffers project)) 2))
            (should (= (length (project-files project)) 2))
            (delete-directory all-src t)
            (should-not (suderman/project-try-work all-src))
            (should-not (project-external-roots project))
            (should (= (length (project-buffers project)) 1))
            (should (= (length (project-files project)) 1))
            (let ((default-directory all-org))
              (should-error (suderman/project-source-dired) :type 'user-error)
              (should-error (suderman/project-data-dired) :type 'user-error)))
          (should (= (length (project-files (project-current nil org))) 2))
          (should (= (length (project-files
                              (project-current nil
                                               (expand-file-name "cool-comic"
                                                                 suderman/project-org-root)))) 1))
          ;; Editing the project file drops a link it no longer has.
          (let ((file (expand-file-name "foo.org" org)))
            (suderman/test-project-file file)
            (set-file-times file (time-add nil 10))
            (should-not (suderman/project-try-work src))
            (should-not (suderman/project-source-directories (project-current nil org))))
          (let ((unclaimed (expand-file-name "src/other/random/" home))
                (unclaimed-data (expand-file-name "other/random/" suderman/project-data-root))
                (outside (expand-file-name "elsewhere/repo/" home)))
            (dolist (dir (list unclaimed unclaimed-data outside))
              (make-directory dir t))
            (should-not (suderman/project-try-work unclaimed))
            (should-not (suderman/project-try-work unclaimed-data))
            (should-not (project-current nil unclaimed-data))
            (dolist (dir (list unclaimed outside))
              (should (= (process-file "git" nil nil nil "-C" dir "init" "-q") 0))
              (should (eq (car (project-current nil dir)) 'vc)))))
      (mapc #'kill-buffer buffers)
      (delete-directory home t))))

(ert-deftest suderman/project-shared-repository-links-pick-one-owner ()
  ;; ~/src/suderman/nixos is a symlink to /etc/nixos on Jon's hosts.
  (let* ((home (make-temp-file "suderman-project-link-" t))
         (suderman/project-org-root (expand-file-name "org/projects/" home))
         (suderman/project-data-root (expand-file-name "data/projects/" home))
         (suderman/project--sources-cache (make-hash-table :test #'equal))
         (suderman/project--index nil)
         (real (expand-file-name "etc/nixos/" home))
         (alias (expand-file-name "src/suderman/nixos" home))
         (agents (expand-file-name ".agents/" home)))
    (unwind-protect
        (progn
          (make-directory real t)
          (make-directory agents t)
          (make-directory (file-name-directory alias) t)
          (make-symbolic-link (directory-file-name real) alias)
          (suderman/test-project-file
           (expand-file-name "nixos/nixos.org" suderman/project-org-root) real)
          (suderman/test-project-file
           (expand-file-name "june/june.org" suderman/project-org-root)
           (file-name-as-directory alias) agents)
          (suderman/test-project-file
           (expand-file-name "agents/agents.org" suderman/project-org-root) agents)
          (dolist (dir (list real (file-name-as-directory alias)))
            (should (equal (project-name (suderman/project-try-work dir)) "nixos")))
          ;; A leading dot does not hide the repository's name.
          (should (equal (project-name (suderman/project-try-work agents)) "agents")))
      (delete-directory home t))))

(ert-deftest suderman/git-grep-uses-checkout-not-canonical-org-root ()
  (require 'consult)
  (let* ((home (make-temp-file "suderman-git-grep-" t))
         (suderman/project-org-root (expand-file-name "org/" home))
         (suderman/project-data-root (expand-file-name "data/" home))
         (suderman/project--sources-cache (make-hash-table :test #'equal))
         (suderman/project--index nil)
         (org (expand-file-name "project/" suderman/project-org-root))
         (src (expand-file-name "src/test/project/" home))
         (nested (expand-file-name "nested/" src))
         (other (expand-file-name "other/" home))
         searched)
    (unwind-protect
        (progn
          (dolist (dir (list org nested other))
            (make-directory dir t))
          (suderman/test-project-file (expand-file-name "project.org" org) src)
          (dolist (dir (list src other))
            (should (= (process-file "git" nil nil nil "-C" dir "init" "-q") 0)))
          (with-temp-buffer
            (setq default-directory nested)
            (should (equal (project-root (project-current)) org))
            (cl-letf (((symbol-function 'consult--read)
                       (lambda (&rest _)
                         (setq searched default-directory))))
              ;; Call the real command, not a stubbed leader destination.
              (consult-git-grep)
              (should (equal searched src))
              (consult-git-grep '(16))
              (should (equal searched src))
              (consult-git-grep nested)
              (should (equal searched nested))
              (cl-letf (((symbol-function 'completing-read-multiple)
                         (lambda (&rest _) (list other))))
                (consult-git-grep '(4))
                (should (equal searched other))))
            (should (equal (consult--project-root) org))
            (should (equal (project-root (project-current)) org))))
      (delete-directory home t))))

;; Clipboard selection

(ert-deftest suderman/terminal-copy-routes-to-local-or-remote-clipboard ()
  (let (selection copied output osc52 graphical ssh wayland)
    (setq wayland t)
    (cl-letf (((symbol-function 'gui-select-text)
               (lambda (text) (setq selection text)))
              ((symbol-function 'display-graphic-p)
               (lambda (&rest _) graphical))
              ((symbol-function 'terminal-parameter)
               (lambda (&rest _) osc52))
              ((symbol-function 'getenv)
               (lambda (name &rest _)
                 (pcase name
                   ("WAYLAND_DISPLAY" wayland)
                   ("SSH_CONNECTION" ssh))))
              ((symbol-function 'executable-find) (lambda (&rest _) "wl-copy"))
              ((symbol-function 'make-process)
               (lambda (&rest plist)
                 (should (equal (plist-get plist :command) '("wl-copy")))
                 'fake-wl-copy))
              ((symbol-function 'process-send-string)
               (lambda (proc text)
                 (should (eq proc 'fake-wl-copy))
                 (setq copied text)))
              ((symbol-function 'process-send-eof) #'ignore)
              ((symbol-function 'send-string-to-terminal)
               (lambda (text &rest _) (setq output text))))
      (suderman/select-text "CSV,α\n")
      (should (equal selection copied))
      (should-not output)
      (setq copied nil ssh t)
      (suderman/select-text "remote,α\n")
      (should-not copied)
      (should (equal output (concat "\e]52;c;"
                                    (base64-encode-string
                                     (encode-coding-string "remote,α\n" 'utf-8-unix) t)
                                    "\a")))
      (setq output nil ssh nil wayland nil)
      (suderman/select-text "remote in Herdr")
      (should (equal output "\e]52;c;cmVtb3RlIGluIEhlcmRy\a"))
      (setq output nil osc52 t)
      (suderman/select-text "native")
      (should-not output)
      (setq osc52 nil graphical t)
      (suderman/select-text "graphical")
      (should-not output))))

;; Formatting

(ert-deftest suderman/treefmt-uses-the-source-buffer-environment ()
  (let* ((directory (make-temp-file "suderman-treefmt-" t))
         (source-file (expand-file-name "sample.nix" directory))
         (source (generate-new-buffer " *suderman-treefmt-source*"))
         (scratch (generate-new-buffer " *suderman-treefmt-scratch*"))
         captured callback-called)
    (unwind-protect
        (progn
          (with-temp-file (expand-file-name "treefmt.nix" directory))
          (with-current-buffer source
            (setq buffer-file-name source-file)
            (setq-local exec-path '("/source/bin"))
            (setq-local process-environment '("SOURCE_ENV=1")))
          (with-current-buffer scratch
            (insert "{ value = true; }\n"))
          (cl-letf (((symbol-function 'make-process)
                     (lambda (&rest plist)
                       (setq captured
                             (list exec-path process-environment
                                   default-directory))
                       (let ((sentinel (plist-get plist :sentinel)))
                         (cl-letf (((symbol-function 'process-live-p) (lambda (_) nil))
                                   ((symbol-function 'process-exit-status) (lambda (_) 0)))
                           (funcall sentinel 'fake-proc "finished\n")))
                       'fake-proc)))
            (suderman/formatting-treefmt
             :buffer source
             :scratch scratch
             :callback (lambda (&optional error)
                         (should-not error)
                         (setq callback-called t))))
          (should callback-called)
          (should (equal captured
                         (list '("/source/bin") '("SOURCE_ENV=1")
                               (file-name-as-directory directory)))))
      (kill-buffer source)
      (kill-buffer scratch)
      (delete-directory directory t))))


;; Remote background work

(ert-deftest suderman/remote-buffers-skip-local-language-server-probes ()
  (let ((available t) (probes 0) (starts 0))
    (cl-letf (((symbol-function 'executable-find)
               (lambda (&rest _)
                 (cl-incf probes)
                 (when available "/tools/server")))
              ((symbol-function 'eglot-ensure)
               (lambda () (cl-incf starts))))
      (with-temp-buffer
        (setq major-mode 'nix-ts-mode
              default-directory "/ssh:test@example.invalid:/tmp/")
        (suderman/eglot-ensure-if-available)
        (should (= probes 0))
        (should (= starts 0))
        (setq default-directory "/tmp/")
        (suderman/eglot-ensure-if-available)
        (should (= probes 1))
        (should (= starts 1))
        (setq available nil)
        (suderman/eglot-ensure-if-available)
        (should (= probes 2))
        (should (= starts 1))
        (setq major-mode 'fundamental-mode)
        (suderman/eglot-ensure-if-available)
        (should (= probes 2))
        (should (= starts 1))))))

(ert-deftest suderman/treefmt-root-probes-only-local-files ()
  (let (probes)
    (cl-letf (((symbol-function 'locate-dominating-file)
               (lambda (file &rest _)
                 (push file probes)
                 "/tmp/project/")))
      (should-not (suderman/formatting--treefmt-root nil))
      (should-not (suderman/formatting--treefmt-root
                   "/ssh:test@example.invalid:/tmp/sample.nix"))
      (with-temp-buffer
        (setq buffer-file-name "/ssh:test@example.invalid:/tmp/sample.nix")
        (setq-local apheleia-formatter 'suderman/treefmt)
        (suderman/formatting-select-formatter)
        (should-not (local-variable-p 'apheleia-formatter)))
      (should-not probes)
      (should (equal (suderman/formatting--treefmt-root "/tmp/sample.nix")
                     "/tmp/project/"))
      (should (equal probes '("/tmp/sample.nix"))))))

(ert-deftest suderman/save-refresh-probes-only-local-git ()
  (let ((calls 0))
    (cl-letf (((symbol-function 'magit-after-save-refresh-status)
               (lambda () (cl-incf calls))))
      (with-temp-buffer
        (setq default-directory "/ssh:test@example.invalid:/tmp/")
        (suderman/magit-after-save-refresh-status)
        (should (= calls 0))
        (setq default-directory "/tmp/")
        (suderman/magit-after-save-refresh-status)
        (should (= calls 1))))))

;; Android package bootstrap

(ert-deftest suderman/android-package-keyring-is-materialized-for-gpg ()
  (let ((system-type 'android)
        imported-file
        imported-content)
    (cl-letf (((symbol-function 'copy-file)
               (lambda (source destination &rest _)
                 (should (equal source "/assets/etc/package-keyring.gpg"))
                 (with-temp-file destination
                   (set-buffer-multibyte nil)
                   (insert "keyring")))))
      (suderman/package-import-keyring-from-android-assets
       (lambda (file)
         (setq imported-file file)
         (should-not (string-prefix-p "/assets/" file))
         (setq imported-content
               (with-temp-buffer
                 (insert-file-contents-literally file)
                 (buffer-string))))
       "/assets/etc/package-keyring.gpg"))
    (should (equal imported-content "keyring"))
    (should-not (file-exists-p imported-file))))

(ert-deftest suderman/physical-package-keyring-passes-through-unchanged ()
  (let ((system-type 'android)
        imported-file)
    (suderman/package-import-keyring-from-android-assets
     (lambda (file) (setq imported-file file))
     "/tmp/package-keyring.gpg")
    (should (equal imported-file "/tmp/package-keyring.gpg"))))


;; Hot reload

(ert-deftest suderman/reload-reads-source-when-emacs-loaded-init-elc ()
  (let ((user-init-file "/tmp/emacs/init.elc"))
    (should (equal (suderman/reload--user-init-file)
                   "/tmp/emacs/init.el"))))

(ert-deftest suderman/reload-loads-keys-after-command-modules ()
  (let ((modules (suderman/reload--config-modules)))
    (should (eq (car (last modules)) 'suderman-keys))
    (should (< (seq-position modules 'suderman-formatting)
               (seq-position modules 'suderman-keys)))
    (should-not (memq 'suderman-reload modules))))

(ert-deftest suderman/reload-keeps-meow-off-in-background-views ()
  (let ((view (generate-new-buffer " *meow-off view*"))
        (editor (generate-new-buffer " *meow editor*")))
    (unwind-protect
        (progn
          (with-current-buffer view
            (special-mode)
            (suderman/meow-off))
          ;; Reloading from an editing buffer re-runs the Meow module there.
          (with-current-buffer editor
            (text-mode)
            (meow-mode 1)
            (load "suderman-meow" nil 'nomessage))
          (with-current-buffer view
            (should-not meow-mode)
            (should-not meow--current-state)))
      (kill-buffer view)
      (kill-buffer editor))))

;; Shared appearance

(ert-deftest suderman/base16-gnus-faces-avoid-emacs-31-inheritance-cycles ()
  (let (faces transformed)
    (dolist (group '(mail news))
      (dotimes (index 6)
        (let* ((level (1+ index))
               (face (intern (format "gnus-group-%s-%d" group level)))
               (empty-face (intern (format "%s-empty" face)))
               (outline (intern (format "outline-%d" level))))
          (push `(,face :inherit ,outline) faces)
          (push `(,empty-face :foreground base04 :inherit ,face) faces))))
    (push '(default :foreground base05) faces)
    (let ((original (copy-tree faces)))
      (suderman/base16-theme-set-faces-without-gnus-cycles
       (lambda (_theme _colors fixed-faces)
         (setq transformed fixed-faces))
       'base16-test nil faces)
      (should (equal faces original)))
    (dolist (face transformed)
      (when (string-match
             "\\`\\(gnus-group-\\(?:mail\\|news\\)-[1-6]\\)-empty\\'"
             (symbol-name (car face)))
        (let* ((base-face (intern (match-string 1 (symbol-name (car face)))))
               (base-inherit (plist-get (cdr (assq base-face transformed)) :inherit)))
          (should (eq (plist-get (cdr face) :inherit) base-inherit)))))
    (should (equal (assq 'default transformed)
                   '(default :foreground base05)))))

(ert-deftest suderman/shared-style-prefers-profile-then-org-then-fallback ()
  (let* ((directory (make-temp-file "emacs-style-" t))
         (profile (expand-file-name "profile.el" directory))
         (org (expand-file-name "org.el" directory))
         (suderman/system-style-files (list profile org))
         (suderman/system-style nil))
    (cl-flet ((write (file font)
                (with-temp-file file
                  (insert (format "(setq suderman/system-style '(:mono-font %S))"
                                  font)))))
      (unwind-protect
          (progn
            (suderman/load-system-style)
            (should (eq suderman/system-style suderman/fallback-style))
            (write org "Org")
            (suderman/load-system-style)
            (should (equal (plist-get suderman/system-style :mono-font) "Org"))
            (write profile "Profile")
            (suderman/load-system-style)
            (should (equal (plist-get suderman/system-style :mono-font) "Profile")))
        (delete-directory directory t)))))

(ert-deftest suderman/system-palettes-switch-without-stacking-themes ()
  (let* ((colors (cl-loop for index below 16
                          append (list (intern (format ":base%02X" index))
                                       "#777777")))
         (light (plist-put (copy-sequence colors) :base00 "#ffffff"))
         (dark (plist-put (copy-sequence colors) :base00 "#111111"))
         (suderman/system-style (list :palettes (list :light light :dark dark)))
         (original-themes custom-enabled-themes)
         (toolkit-theme 'light)
         setting-count)
    (unwind-protect
        (cl-letf (((symbol-function 'suderman/load-system-style) #'ignore))
          ;; Startup reads the current toolkit value, not a separate preference.
          (suderman/apply-system-palette)
          (should (equal custom-enabled-themes '(suderman-light)))
          (setq setting-count (length (get 'suderman-light 'theme-settings)))
          ;; Face corrections must replace Base16 entries, not create duplicates.
          (should (= setting-count
                     (length (delete-dups
                              (mapcar #'cadr (get 'suderman-light 'theme-settings))))))
          (dolist (appearance '(dark light light dark light))
            (run-hook-with-args 'toolkit-theme-set-functions appearance)
            (let* ((theme (if (eq appearance 'light) 'suderman-light 'suderman-dark))
                   (setting (cl-find 'default (get theme 'theme-settings) :key #'cadr)))
              (should (equal custom-enabled-themes (list theme)))
              (should (= setting-count (length (get theme 'theme-settings))))
              ;; Inspect the graphic spec even when this test runs in batch.
              (should (equal (plist-get (cadar (nth 3 setting)) :background)
                             (if (eq appearance 'light) "#ffffff" "#111111")))))
          ;; Re-read palette data even when the appearance has not changed.
          (setf (plist-get light :base00) "#eeeeee")
          (suderman/apply-system-palette 'light)
          (let ((setting (cl-find 'default (get 'suderman-light 'theme-settings)
                                  :key #'cadr)))
            (should (equal (plist-get (cadar (nth 3 setting)) :background)
                           "#eeeeee"))))
      (mapc #'disable-theme custom-enabled-themes)
      (mapc #'enable-theme (reverse original-themes)))))

(ert-deftest suderman/fallback-style-uses-bundled-base16-palettes ()
  (let ((suderman/system-style suderman/fallback-style)
        (original-themes custom-enabled-themes))
    (unwind-protect
        (cl-letf (((symbol-function 'suderman/load-system-style) #'ignore))
          (should (equal (plist-get (suderman/style-palette :dark) :base00)
                         (plist-get base16-catppuccin-mocha-theme-colors :base00)))
          (suderman/apply-system-palette 'light)
          (should (equal custom-enabled-themes '(suderman-light))))
      (mapc #'disable-theme custom-enabled-themes)
      (mapc #'enable-theme (reverse original-themes)))))

(ert-deftest suderman/missing-palettes-preserve-current-theme ()
  (let ((suderman/system-style nil)
        (original-themes custom-enabled-themes))
    (cl-letf (((symbol-function 'suderman/load-system-style) #'ignore))
      (dolist (appearance '(light dark nil))
        (suderman/apply-system-palette appearance)
        (should (equal custom-enabled-themes original-themes))))))

(ert-deftest suderman/shared-fonts-are-gui-only-and-keep-point-sizes ()
  (let ((suderman/system-style '(:mono-font "Mono" :fallback-font "Fallback"
                                :variable-font "Prose" :font-size 12.0))
        (system-type 'gnu/linux)
        calls fontsets)
    (cl-letf (((symbol-function 'display-graphic-p) (lambda (&optional _) t))
              ((symbol-function 'find-font) (lambda (&rest _) t))
              ((symbol-function 'set-face-attribute)
               (lambda (face frame &rest attributes)
                 (push (list face frame attributes) calls)))
              ((symbol-function 'suderman/set-nerd-font-fallbacks) #'ignore)
              ((symbol-function 'set-fontset-font)
               (lambda (&rest args) (push args fontsets))))
      (suderman/apply-system-fonts)
      ;; Desktop discovers fallbacks itself; only single glyphs are pinned.
      (should-not (seq-filter (lambda (args) (null (nth 1 args))) fontsets))
      (should (equal (font-get (plist-get (caddr (assq 'default calls)) :font) :size)
                     12.0))
      (should (equal (plist-get (caddr (assq 'fixed-pitch calls)) :family) "Mono"))
      (should (equal (plist-get (caddr (assq 'variable-pitch calls)) :family) "Prose"))
      (setq calls nil fontsets nil)
      (dlet ((features (cons 'android features)))
        (suderman/apply-system-fonts)
        (should (= (font-get (plist-get (caddr (assq 'default calls)) :font) :size)
                   (* 12.0 suderman/android-font-scale)))
        (should (equal (seq-filter (lambda (args) (null (nth 1 args)))
                                   (nreverse fontsets))
                       (list (list t nil (font-spec :family "Mono") nil 'append)
                             (list t nil (font-spec :family "Fallback") nil 'append)))))
      (setq calls nil fontsets nil)
      (cl-letf (((symbol-function 'display-graphic-p) (lambda (&optional _) nil)))
        (suderman/apply-system-fonts)
        (should-not calls)
        (should-not fontsets))
      ;; Missing fonts keep the platform family at the intended size.
      (dlet ((features (cons 'android features)))
        (cl-letf (((symbol-function 'find-font) (lambda (&rest _) nil)))
          (suderman/apply-system-fonts)
          (should (equal (assq 'default calls)
                         `(default nil (:height ,(round (* 120 suderman/android-font-scale))))))
          (should-not fontsets))))))

(ert-deftest suderman/xterm-mouse-coalesce-wheel-batches-and-preserves-other-input ()
  (let* ((real-ev '(wheel-down (nil 1 (10 . 5) 0)))
         (down-ev '(down-wheel-down (nil 1 (10 . 5) 0)))
         (raw (append "\e[<65;10;5M\e[<65;10;5M\e[<0;10;5Mj" nil))
         (unread-command-events nil)
         (last-input-event nil))
    (cl-letf (((symbol-function 'read-char)
               (lambda (&rest _) (pop raw))))
      (let ((out (suderman/xterm-mouse-coalesce-wheel
                  (lambda (_ext)
                    (push real-ev unread-command-events)
                    (setq last-input-event real-ev)
                    (vector down-ev))
                  1006)))
        (should (equal out (vector real-ev)))
        (should (eq last-input-event real-ev))
        ;; Three identical wheel-down events (1 initial + 2 queued) coalesced.
        (should (equal (terminal-parameter nil 'suderman/wheel-batch)
                       (cons real-ev 3)))
        ;; The following left-click SGR prefix was restored intact, before 'j'.
        (should (equal unread-command-events (append "\e[<0;" nil)))
        (should (equal raw (append "10;5Mj" nil)))))
    ;; Matching event scales integer scroll amounts once and clears the batch.
    (let ((mouse-wheel-scroll-amount '(1 ((shift) . hscroll)))
          (gc-cons-threshold (* 64 1024 1024))
          (suderman/--scroll-gc-saved nil)
          (suderman/--scroll-gc-timer nil)
          seen)
      (unwind-protect
          (progn
            (suderman/mwheel-use-coalesced-count
             (lambda (_ev &optional _arg) (setq seen mouse-wheel-scroll-amount))
             real-ev)
            (should (equal seen '(3 ((shift) . hscroll))))
            (should-not (terminal-parameter nil 'suderman/wheel-batch))
            (should (>= gc-cons-threshold (* 512 1024 1024)))
            (cl-letf (((symbol-function 'garbage-collect) #'ignore))
              (suderman/--scroll-restore-gc))
            (should (= gc-cons-threshold (* 64 1024 1024))))
        (when suderman/--scroll-gc-timer
          (cancel-timer suderman/--scroll-gc-timer))))))

(ert-deftest suderman/edger-fast-path-and-june-skip ()
  (let ((orig-called nil))
    (cl-letf (((symbol-function 'one-window-p) (lambda (&rest _) t))
              ((symbol-function 'edger--close-local-p) (lambda () nil)))
      (should (equal (suderman/edger-local-keys-fast
                      (lambda () (setq orig-called t) "hjkl"))
                     ""))
      (should-not orig-called))
    (cl-letf (((symbol-function 'one-window-p) (lambda (&rest _) t))
              ((symbol-function 'edger--close-local-p) (lambda () t)))
      (should (equal (suderman/edger-local-keys-fast
                      (lambda () (setq orig-called t) "hjkl"))
                     "w"))
      (should-not orig-called)))
  (let ((published nil))
    (cl-letf (((symbol-function 'daemonp) (lambda () "june")))
      (suderman/edger-publish-skip-june (lambda () (setq published t)))
      (should-not published))
    (cl-letf (((symbol-function 'daemonp) (lambda () nil))
              ((symbol-function 'frame-parameter) (lambda (&rest _) nil)))
      (suderman/edger-publish-skip-june (lambda () (setq published t)))
      (should published))))

(ert-deftest suderman/kitty-graphics-skips-june-daemon ()
  (cl-letf (((symbol-function 'daemonp) (lambda () "june")))
    (should (suderman/kitty-graphics-june-p))
    (should-not (suderman/kitty-graphics-skip-june (lambda () t))))
  (cl-letf (((symbol-function 'daemonp) (lambda () nil))
            ((symbol-function 'frame-parameter) (lambda (&rest _) nil)))
    (should-not (suderman/kitty-graphics-june-p))
    (should (suderman/kitty-graphics-skip-june (lambda () t)))))

(ert-deftest suderman/reload-detaches-edger-advice-while-unloaded ()
  ;; Unloading `suderman-windows' must not leave `edger--publish' calling a
  ;; void advice function if a window/layout callback fires mid-reload.
  (unwind-protect
      (progn
        (suderman/reload--detach-callbacks '(suderman-windows))
        (unload-feature 'suderman-windows t)
        (should-not (fboundp 'suderman/edger-publish-skip-june))
        (should-not (advice-member-p #'suderman/edger-publish-skip-june
                                     'edger--publish))
        (edger--publish))
    (require 'suderman-windows))
  (should (advice-member-p #'suderman/edger-publish-skip-june 'edger--publish)))

(provide 'suderman-core-test)
;;; suderman-core-test.el ends here
