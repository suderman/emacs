;;; suderman-input-test.el --- Input and editing behavior checks -*- lexical-binding: t; -*-

;;; Commentary:
;; Tests for custom behavior with enough moving parts to merit a safety net.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'pixel-scroll)
(require 'suderman-android)
(require 'suderman-completion)
(require 'suderman-meow)
(require 'suderman-help)
(require 'suderman-git)
(require 'org-agenda)
(require 'touch-screen)
(require 'vertico-mouse)

(defvar vertico--scroll)
(defvar vertico-count)
(defvar vertico-scroll-margin)

;; Vertico touch input

(ert-deftest suderman/android-vertico-touch-drag-scrolls-candidates ()
  (let ((events '((touchscreen-update ((1 . update-position)))
                  (touchscreen-end (1 . end-position) nil)))
        (vertico--scroll 5)
        (vertico-count 10)
        (vertico-scroll-margin 2)
        gotos
        exhibits
        exited)
    (cl-letf (((symbol-function 'posn-window)
               (lambda (_posn) (selected-window)))
              ((symbol-function 'posn-x-y)
               (lambda (_posn) '(0 . 0)))
              ((symbol-function 'touch-screen-relative-xy)
               (lambda (_posn _window) '(0 . 30)))
              ((symbol-function 'default-line-height) (lambda () 10))
              ((symbol-function 'read-event) (lambda () (pop events)))
              ((symbol-function 'vertico--goto)
               (lambda (index) (push index gotos)))
              ((symbol-function 'vertico--exhibit)
               (lambda () (setq exhibits (1+ (or exhibits 0)))))
              ((symbol-function 'vertico-exit) (lambda () (setq exited t))))
      (suderman/vertico-touchscreen-begin
       '(touchscreen-begin (1 . begin-position)))
      (should (equal gotos '(4)))
      (should (= exhibits 1))
      (should-not exited))))

;; Android gestures and modifiers

(ert-deftest suderman/android-modifier-buttons-toggle-independently ()
  (dolist (case '((suderman/tool-bar-toggle-control
                   control meta)
                  (suderman/tool-bar-toggle-meta
                   meta control)))
    (let* ((function (car case))
           (initial (cadr case))
           (remaining (caddr case))
           (events (list 'tool-bar remaining 'tool-bar initial ?x))
           applied)
      (cl-letf (((symbol-function 'read-event)
                 (lambda (&rest _) (pop events)))
                ((symbol-function 'event-basic-type) #'identity)
                ((symbol-function 'frame-toggle-on-screen-keyboard) #'ignore)
                ((symbol-function 'suderman/tool-bar-refresh) #'ignore)
                ((symbol-function 'redisplay) #'ignore)
                ((symbol-function 'set-text-conversion-style) #'ignore)
                ((symbol-function 'tool-bar-apply-modifiers)
                 (lambda (event modifiers)
                   (setq applied (list event modifiers))
                   'translated)))
        (should (equal (funcall function nil) [translated]))
        (should-not events)
        (should (equal applied (list ?x (list remaining))))))))


;; Meow editing behavior

(ert-deftest suderman/android-meow-text-conversion-follows-state ()
  (with-temp-buffer
    (dlet ((features (cons 'android features))
           (text-conversion-style t))
      (let (calls)
        (cl-letf (((symbol-function 'set-text-conversion-style)
                   (lambda (style &optional _after-key-sequence)
                     (setq text-conversion-style style)
                     (push style calls))))
          (suderman/android-meow-text-conversion 'normal)
          (suderman/android-meow-text-conversion 'motion)
          (suderman/android-meow-text-conversion 'insert)
          (suderman/android-meow-text-conversion 'keypad)
          (should-not text-conversion-style)
          (should (equal (nreverse calls) '(nil t nil))))))))

(ert-deftest suderman/meow-search-count-does-not-wrap-text ()
  (let ((transient-mark-mode t)
        (regexp-search-ring nil))
    (save-window-excursion
      (with-temp-buffer
        (set-window-buffer (selected-window) (current-buffer))
        (insert "foo at the end of a long line foo\nfoo")
        (goto-char (point-min))
        (setq-local meow-normal-mode t)
        (execute-kbd-macro (kbd "/ f o o RET"))
        (should (equal suderman/meow-search-count " [1/3]"))
        (should (string-match-p "1/3"
                                (doom-modeline-segment--suderman-meow-search)))
        (should-not meow--search-indicator-overlay)
        (should-not (cl-some (lambda (ov)
                               (or (overlay-get ov 'after-string)
                                   (overlay-get ov 'display)))
                             (overlays-at (line-end-position))))
        (execute-kbd-macro (kbd "n"))
        (should (equal suderman/meow-search-count " [2/3]"))
        (meow--remove-search-indicator)
        (should-not suderman/meow-search-count)))))

;; Context-aware keyboard help

(ert-deftest suderman/cheatsheet-resolves-source-remaps-and-restores-view ()
  (save-window-excursion
    (with-temp-buffer
      (let ((source (current-buffer))
            (meow-command-to-short-name-list
             '((forward-char . "fixture")
               (forward-word . "preview fixture")
               (undefined . "")
               (self-insert-command . ""))))
        (set-window-buffer (selected-window) source)
        (org-agenda-mode)
        (use-local-map (copy-keymap (current-local-map)))
        (keymap-set (current-local-map) "j" #'backward-char)
        (keymap-set (current-local-map) "<remap> <backward-char>" #'forward-char)
        (keymap-set (current-local-map) "C-SPC" #'forward-word)
        (keymap-set (current-local-map) "K" #'undefined)
        (let ((original-terminal-map overriding-terminal-local-map)
              (original-local-map overriding-local-map))
          ;; Ambient current-buffer must not replace the visible view's context.
          (with-temp-buffer (suderman/cheatsheet))
          (should (eq overriding-terminal-local-map original-terminal-map))
          (should (eq overriding-local-map original-local-map)))
        (let ((sheet (window-buffer)))
          (unwind-protect
              (progn
                (with-current-buffer sheet
                  (should (derived-mode-p 'suderman/cheatsheet-mode))
                  (should-not meow-mode)
                  (should buffer-read-only)
                  (should (string-match-p "fixture" (buffer-string)))
                  (should (string-match-p "C-SPC  preview fixture" (buffer-string)))
                  (should-not (string-match-p "<AD01>" (buffer-string))))
                (execute-kbd-macro (kbd "q"))
                (should (eq (window-buffer) source))
                (should (eq (with-current-buffer source (key-binding (kbd "j")))
                            #'forward-char)))
            (kill-buffer sheet)))))))

;; Which-Key keypad clicks

(ert-deftest suderman/meow-keypad-click-types-the-which-key-entry ()
  ;; Hooks into Which-Key's entry formatting; an upgrade could drop the tag.
  (require 'which-key)
  (let* ((entries (which-key--format-and-replace
                   '(("C-x $" . "set-selective-display")
                     ("C-x t" . "group:toggles"))))
         (buffer (get-buffer-create " *which-key-click-test*"))
         (which-key--buffer buffer)
         (typed nil))
    (unwind-protect
        (save-window-excursion
          (with-current-buffer buffer
            (erase-buffer)
            (dolist (entry entries)
              (insert (apply #'concat entry) "\n")))
          (set-window-buffer (selected-window) buffer)
          (cl-letf (((symbol-function 'meow--keypad-handle-input-event)
                     (lambda (event) (push event typed) t)))
            (let ((click (lambda (type text)
                           (let ((suderman/meow-keypad-last-key
                                  (list type
                                        (list (selected-window)
                                              (with-current-buffer buffer
                                                (goto-char (point-min))
                                                (search-forward text)
                                                (match-beginning 0))
                                              '(0 . 0) 0))))
                             (suderman/meow-keypad-click)))))
              (should-not (funcall click 'down-mouse-1 "set-selective"))
              (should (funcall click 'mouse-1 "set-selective"))
              ;; Anywhere on a group's entry, including its "+".
              (should (funcall click 'mouse-2 "+"))
              (should (equal typed '(?t ?$))))))
      (kill-buffer buffer))))

(ert-deftest suderman/meow-keypad-read-key-returns-taps-in-place ()
  ;; touch-screen.el only turns a tap into a click where `read-key-empty-map'
  ;; binds one, and selects the window tapped.
  (save-window-excursion
    (let ((origin (selected-window))
          (other (split-window)))
      (let ((meow-keypad-mode t))
        (should (eq (suderman/meow-keypad-read-taps
                     (lambda ()
                       (select-window other)
                       (lookup-key read-key-empty-map [mouse-2])))
                    'ignore))
        (should (eq (selected-window) origin)))
      (let ((meow-keypad-mode nil))
        (should-not (eq (suderman/meow-keypad-read-taps
                         (lambda () read-key-empty-map))
                        suderman/meow-keypad-read-key-map))))))

(ert-deftest suderman/meow-return-is-non-destructive-and-follows-targets ()
  (let* ((file (make-temp-file "suderman-ret-target-" nil ".txt"))
         (transient-mark-mode t))
    (unwind-protect
        (progn
          (with-temp-file file
            (insert "line one\nline two\nline three\n"))
          (with-temp-buffer
            (insert "Plain words\n\n"
                    "Visit https://example.com/docs here\n\n"
                    (format "See %s:2:6 and file://%s\n\n" file file)
                    "Ignore /ssh:host:/etc/hosts and no-such-file.xyz\n")
            (let ((meow-normal-mode t)
                  (original (buffer-string))
                  opened-url opened-file inserted)
              (cl-letf (((symbol-function 'browse-url)
                         (lambda (url &rest _) (setq opened-url url)))
                        ((symbol-function 'find-file)
                         (lambda (f &rest _)
                           (setq opened-file f)
                           (set-buffer (find-file-noselect f))))
                        ((symbol-function 'suderman/meow-insert)
                         (lambda () (setq inserted t))))
                ;; Active selection cancels without editing.
                (goto-char (point-min))
                (set-mark (point))
                (forward-word 1)
                (suderman/meow-return)
                (should-not (region-active-p))
                (should (equal (buffer-string) original))
                (should-not inserted)
                ;; Plain text is a no-op.
                (goto-char (point-min))
                (suderman/meow-return)
                (should (equal (buffer-string) original))
                (should-not opened-url)
                (should-not opened-file)
                (should-not inserted)
                ;; Plaintext URL opens via browse-url.
                (goto-char (point-min))
                (search-forward "https://example")
                (suderman/meow-return)
                (should (equal opened-url "https://example.com/docs"))
                (should (equal (buffer-string) original))
                ;; Local file:line:col opens and positions point.
                (setq opened-url nil opened-file nil)
                (goto-char (point-min))
                (search-forward (file-name-nondirectory file))
                (save-current-buffer
                  (suderman/meow-return)
                  (should (equal (file-truename opened-file) (file-truename file)))
                  (should (= (line-number-at-pos) 2))
                  (should (= (current-column) 5)))
                ;; file:// URL opens in Emacs, not browse-url.
                (setq opened-url nil opened-file nil)
                (search-forward "file://")
                (save-current-buffer
                  (suderman/meow-return)
                  (should-not opened-url)
                  (should (equal (file-truename opened-file) (file-truename file))))
                ;; Remote or missing paths are ignored.
                (setq opened-file nil)
                (search-forward "/ssh:host")
                (suderman/meow-return)
                (should-not opened-file)
                (search-forward "no-such-file")
                (suderman/meow-return)
                (should-not opened-file)
                (should-not inserted))))
          ;; Code symbols jump via xref outside comments, never inside comments.
          (require 'xref)
          (with-temp-buffer
            (emacs-lisp-mode)
            (insert ";; comment-sym\n(suderman/meow-return)\n")
            (let ((meow-normal-mode t)
                  xref-id)
              (cl-letf (((symbol-function 'xref-find-definitions)
                         (lambda (id) (setq xref-id id))))
                (goto-char (point-min))
                (search-forward "comment-")
                (suderman/meow-return)
                (should-not xref-id)
                (search-forward "meow-ret")
                (suderman/meow-return)
                (should (equal xref-id "suderman/meow-return"))))))
      (when-let* ((buf (find-buffer-visiting file)))
        (kill-buffer buf))
      (when (file-exists-p file)
        (delete-file file)))))

(ert-deftest suderman/meow-return-block-links-and-markdown-checkboxes ()
  (let ((file (make-temp-file "suderman-block-target-" nil ".txt")))
    (unwind-protect
        (progn
          (with-temp-file file (insert "hello\n"))
          ;; Single and multi-link paragraphs + verbatim ~file~ wrapping.
          (with-temp-buffer
            (insert "Plain paragraph with no targets.\n\n"
                    "Start of block then https://one.example/page at end.\n\n"
                    (format "Two targets: https://first.example and ~%s~:1 here.\n" file))
            (let ((meow-normal-mode t)
                  opened-url opened-file prompted-candidates)
              (cl-letf (((symbol-function 'browse-url)
                         (lambda (url &rest _) (setq opened-url url)))
                        ((symbol-function 'find-file)
                         (lambda (f &rest _)
                           (setq opened-file f)
                           (set-buffer (find-file-noselect f))))
                        ((symbol-function 'completing-read)
                         (lambda (_prompt table &rest _)
                           (let ((cands (all-completions "" table)))
                             (setq prompted-candidates cands)
                             (cadr cands)))))
                ;; Plain paragraph -> no-op.
                (goto-char (point-min))
                (suderman/meow-return)
                (should-not opened-url)
                (should-not opened-file)
                ;; Single URL in paragraph -> opens directly without prompting.
                (search-forward "Start of")
                (suderman/meow-return)
                (should (equal opened-url "https://one.example/page"))
                (should-not prompted-candidates)
                ;; Multiple targets in paragraph -> prompts in order and opens choice.
                (setq opened-url nil opened-file nil)
                (search-forward "Two targets")
                (save-current-buffer
                  (suderman/meow-return)
                  (should (= (length prompted-candidates) 2))
                  (should (equal (car prompted-candidates) "https://first.example"))
                  (should (equal (file-truename opened-file) (file-truename file)))))))
          ;; Markdown checkbox toggling and non-duplicated Markdown link buttons.
          (with-temp-buffer
            (insert "- [ ] Check https://md.example item\n\n"
                    "See [Example](https://example.com) in paragraph.\n")
            (markdown-ts-mode)
            (font-lock-ensure)
            (let ((meow-normal-mode t)
                  opened-url prompted)
              (cl-letf (((symbol-function 'browse-url)
                         (lambda (url &rest _) (setq opened-url url)))
                        ((symbol-function 'completing-read)
                         (lambda (&rest _) (setq prompted t) "")))
                ;; On checkbox text -> toggles checkbox.
                (goto-char (point-min))
                (search-forward "Check")
                (suderman/meow-return)
                (should-not opened-url)
                (should (string-prefix-p "- [x] Check" (buffer-string)))
                ;; On URL inside checkbox -> opens URL without toggling.
                (search-forward "https://md")
                (suderman/meow-return)
                (should (equal opened-url "https://md.example"))
                (should (string-prefix-p "- [x] Check" (buffer-string)))
                ;; On plain word in Markdown paragraph with 1 link -> opens directly, no prompt.
                (setq opened-url nil)
                (search-forward "See")
                (beginning-of-line)
                (suderman/meow-return)
                (should-not prompted)
                (should (equal opened-url "https://example.com"))))))
      (when-let* ((buf (find-buffer-visiting file)))
        (kill-buffer buf))
      (when (file-exists-p file)
        (delete-file file)))))

(provide 'suderman-input-test)
;;; suderman-input-test.el ends here
