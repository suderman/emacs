;;; suderman-defaults.el --- Small built-in defaults -*- lexical-binding: t; -*-

;;; Commentary:
;; Boring Emacs behavior tweaks that do not need package setup.  Domain-specific
;; helpers live in their own modules instead of accumulating here.

;;; Code:

(require 'project)
(require 'so-long)

(defvar tramp-default-method)
(defvar tramp-copy-size-limit)
(defvar tramp-remote-path)
(defvar mouse-wheel-scroll-amount)

(add-to-list 'project-vc-extra-root-markers ".stignore")

(setq ring-bell-function #'ignore
      use-short-answers t
      read-answer-short t
      confirm-kill-emacs #'y-or-n-p
      read-process-output-max (* 1024 1024)
      multiple-terminals-merge-keyboards t
      large-file-warning-threshold (* 100 1024 1024)
      enable-recursive-minibuffers t
      scroll-preserve-screen-position 'always
      scroll-error-top-bottom t
      scroll-conservatively 101
      auto-window-vscroll nil
      fast-but-imprecise-scrolling t
      redisplay-skip-fontification-on-input t
      inhibit-compacting-font-caches t
      bidi-inhibit-bpa t
      vc-handled-backends '(Git)
      isearch-wrap-pause 'no-ding
      ;; Prose here uses one space after a period.
      sentence-end-double-space nil
      ;; Auto-revert of externally edited files fills the default 160 KB fast.
      undo-limit (* 8 1024 1024)
      undo-strong-limit (* 12 1024 1024)
      undo-outer-limit (* 120 1024 1024))

(setq-default indent-tabs-mode nil
              tab-width 2
              standard-indent 2
              bidi-paragraph-direction 'left-to-right)

;; Stop `locate-dominating-file' (and `project-try-vc') from climbing out of
;; Android shared storage into unreadable /storage over FUSE.
(when (eq system-type 'android)
  (setq locate-dominating-stop-dir-regexp
        (concat locate-dominating-stop-dir-regexp
                "\\|\\`/storage/emulated/[0-9]+/?\\'\\|\\`/storage/?\\'")))

(setq bookmark-save-flag 1)

;; Emacs-drawn tooltip frames make PGTK flash the whole frame white.
(setq use-system-tooltips t)

(setq tramp-default-method "ssh"
      tramp-copy-size-limit (* 1024 1024))
(with-eval-after-load 'tramp
  ;; Include the remote login PATH for user-installed tools on NixOS.
  (add-to-list 'tramp-remote-path 'tramp-own-remote-path t))

;; Mouse support in terminal frames; graphical frames ignore it.
(xterm-mouse-mode 1)

(defun suderman/--wheel-event-sgr-code (sym)
  "Return the SGR mouse button code for wheel event symbol SYM, or nil."
  (let ((name (symbol-name sym))
        (mods 0))
    (when (string-match "\\`\\(?:[ACMHSs]-\\)+" name)
      (let ((prefix (match-string 0 name)))
        (when (string-search "S-" prefix) (setq mods (logior mods 4)))
        (when (string-search "M-" prefix) (setq mods (logior mods 8)))
        (when (string-search "C-" prefix) (setq mods (logior mods 16)))
        (setq name (substring name (match-end 0)))))
    (pcase name
      ((or "wheel-up" "mouse-4") (logior 64 mods))
      ((or "wheel-down" "mouse-5") (logior 65 mods))
      ((or "wheel-left" "mouse-6") (logior 66 mods))
      ((or "wheel-right" "mouse-7") (logior 67 mods)))))

(defun suderman/--sgr-peek-wheel (want-code)
  "Consume one queued SGR wheel sequence matching WANT-CODE, or return nil.
Any non-matching bytes are restored to `unread-command-events' in order."
  (let* ((input-method-function nil)
         (c1 (read-char nil nil 0.0001)))
    (if (not (eq c1 ?\e))
        (progn (when c1 (push c1 unread-command-events)) nil)
      (let ((c2 (read-char nil nil 0.001)))
        (if (not (eq c2 ?\[))
            (progn
              (when c2 (push c2 unread-command-events))
              (push c1 unread-command-events)
              nil)
          (let ((c3 (read-char nil nil 0.001)))
            (if (not (eq c3 ?<))
                (progn
                  (when c3 (push c3 unread-command-events))
                  (push c2 unread-command-events)
                  (push c1 unread-command-events)
                  nil)
              (let ((buf (list c3 c2 c1))
                    (code 0)
                    (ch nil)
                    (ok nil))
                (while (and (setq ch (read-char nil nil 0.001))
                            (integerp ch) (<= ?0 ch) (<= ch ?9))
                  (push ch buf)
                  (setq code (+ (* code 10) (- ch ?0))))
                (when ch (push ch buf))
                (when (and (eq ch ?\;) (= code want-code))
                  (let ((seps 0))
                    (while (and (setq ch (read-char nil nil 0.001))
                                (integerp ch)
                                (or (and (<= ?0 ch) (<= ch ?9))
                                    (and (eq ch ?\;) (= seps 0) (setq seps 1))))
                      (push ch buf))
                    (when ch (push ch buf))
                    (when (and (= seps 1) (memq ch '(?M ?m)))
                      (setq ok t))))
                (if ok
                    t
                  (setq unread-command-events
                        (append (nreverse buf) unread-command-events))
                  nil)))))))))

(defun suderman/xterm-mouse-coalesce-wheel (orig-fn &optional extension)
  "Coalesce queued SGR wheel bursts into a single scroll event.
Drops the synthetic `down-wheel-*' event `xterm-mouse-translate-1' emits
and records the coalesced count for `suderman/mwheel-use-coalesced-count'."
  (let ((vec (funcall orig-fn extension)))
    (if (and (eq extension 1006)
             (vectorp vec) (= (length vec) 1)
             (consp (aref vec 0))
             (consp unread-command-events)
             (consp (car unread-command-events)))
        (let* ((real-ev (car unread-command-events))
               (code (and (symbolp (car real-ev))
                          (suderman/--wheel-event-sgr-code (car real-ev)))))
          (if (not code)
              vec
            (pop unread-command-events)
            (let ((lines 1))
              (while (and (< lines 60) (suderman/--sgr-peek-wheel code))
                (setq lines (1+ lines)))
              (set-terminal-parameter nil 'suderman/wheel-batch
                                      (cons real-ev lines))
              (setq last-input-event real-ev)
              (vector real-ev))))
      vec)))

(defvar suderman/--scroll-gc-saved nil
  "Saved `gc-cons-threshold' while active wheel scrolling defers GC.")

(defvar suderman/--scroll-gc-timer nil
  "Idle timer restoring `gc-cons-threshold' after wheel scrolling stops.")

(defun suderman/--scroll-restore-gc ()
  "Restore `gc-cons-threshold' and collect garbage deferred during scrolling."
  (when suderman/--scroll-gc-timer
    (cancel-timer suderman/--scroll-gc-timer)
    (setq suderman/--scroll-gc-timer nil))
  (when suderman/--scroll-gc-saved
    (setq gc-cons-threshold suderman/--scroll-gc-saved
          suderman/--scroll-gc-saved nil)
    (garbage-collect)))

(defun suderman/--scroll-defer-gc ()
  "Defer GC until idle during wheel scrolling, avoiding mid-flick pauses."
  (unless suderman/--scroll-gc-saved
    (setq suderman/--scroll-gc-saved gc-cons-threshold
          gc-cons-threshold (max gc-cons-threshold (* 512 1024 1024))))
  (when suderman/--scroll-gc-timer
    (cancel-timer suderman/--scroll-gc-timer))
  (setq suderman/--scroll-gc-timer
        (run-with-idle-timer 1.5 nil #'suderman/--scroll-restore-gc)))

(defun suderman/mwheel-use-coalesced-count (orig-fn event &optional arg)
  "Apply any coalesced SGR wheel count recorded for EVENT."
  (suderman/--scroll-defer-gc)
  (let* ((batch (terminal-parameter nil 'suderman/wheel-batch))
         (count (and (consp batch) (eq (car batch) event) (cdr batch))))
    (set-terminal-parameter nil 'suderman/wheel-batch nil)
    (if (and (integerp count) (> count 1))
        (let ((mouse-wheel-scroll-amount
               (mapcar (lambda (entry)
                         (if (integerp entry) (* entry count) entry))
                       mouse-wheel-scroll-amount)))
          (funcall orig-fn event arg))
      (funcall orig-fn event arg))))

(with-eval-after-load 'xt-mouse
  (advice-add 'xterm-mouse-translate-1 :around
              #'suderman/xterm-mouse-coalesce-wheel))
(with-eval-after-load 'mwheel
  (advice-add 'mwheel-scroll :around
              #'suderman/mwheel-use-coalesced-count))

;; Batch jobs such as org-dispatch load this config every few minutes.  They
;; would overwrite the shared history files with their own lists on exit.
(require 'savehist)
(unless noninteractive
  (savehist-mode 1)
  (save-place-mode 1)
  (recentf-mode 1))
;; File notifications see changes, so skip the 5-second poll of every buffer.
;; On the phone that poll touched shared storage all day for nothing.
(defun suderman/refresh-font-lock ()
  "Ensure `font-lock-mode' is active and fontify the visible region."
  (when (bound-and-true-p so-long-minor-mode)
    (so-long-minor-mode -1))
  (if font-lock-mode
      (progn
        (font-lock-mode -1)
        (font-lock-mode 1))
    (font-lock-mode 1))
  (font-lock-flush)
  (let ((wins (get-buffer-window-list (current-buffer) nil t)))
    (if wins
        (dolist (win wins)
          (with-selected-window win
            (font-lock-ensure (window-start win) (window-end win t))))
      (font-lock-ensure (point-min) (min (point-max) (+ (point-min) 8000))))))

(defun suderman/refontify-indirect-buffers ()
  "Restore font-lock in indirect buffers after their base buffer reverts."
  (let ((base (current-buffer)))
    (dolist (buf (buffer-list))
      (when (eq (buffer-base-buffer buf) base)
        (with-current-buffer buf
          (when (and (not font-lock-mode)
                     (or (buffer-local-value 'font-lock-mode base)
                         global-font-lock-mode))
            (font-lock-mode 1))
          (when font-lock-mode
            (font-lock-flush)
            (dolist (win (get-buffer-window-list buf nil t))
              (with-selected-window win
                (font-lock-ensure (window-start win) (window-end win t))))))))))

(add-hook 'after-revert-hook #'suderman/refontify-indirect-buffers)

(setq auto-revert-avoid-polling t)
(global-auto-revert-mode 1)
(electric-pair-mode 1)

(add-hook 'text-mode-hook #'visual-line-mode)

(setq so-long-action 'so-long-minor-mode
      so-long-variable-overrides
      (assq-delete-all 'buffer-read-only so-long-variable-overrides))
(dolist (mode '(display-fill-column-indicator-mode indent-bars-mode))
  (add-to-list 'so-long-minor-modes mode))
(global-so-long-mode 1)

(defconst suderman/gc-normal-threshold (* 64 1024 1024)
  "Steady-state `gc-cons-threshold' during ordinary editing.")

(defvar suderman/--minibuffer-gc-saved nil
  "Saved `gc-cons-threshold' while the minibuffer defers GC.")

(defun suderman/--minibuffer-defer-gc ()
  "Avoid GC pauses during Vertico/Consult/Orderless minibuffer filtering."
  (unless suderman/--minibuffer-gc-saved
    (setq suderman/--minibuffer-gc-saved gc-cons-threshold
          gc-cons-threshold (max gc-cons-threshold (* 256 1024 1024)))))

(defun suderman/--minibuffer-restore-gc ()
  "Restore `gc-cons-threshold' once the outermost minibuffer exits."
  (when (and suderman/--minibuffer-gc-saved (= (minibuffer-depth) 1))
    (setq gc-cons-threshold suderman/--minibuffer-gc-saved
          suderman/--minibuffer-gc-saved nil)))

(defun suderman/--gc-on-unfocus ()
  "Collect garbage when every Emacs frame loses focus."
  (unless (or noninteractive
              suderman/--scroll-gc-saved
              suderman/--minibuffer-gc-saved
              (frame-focus-state))
    (garbage-collect)))

(add-hook 'minibuffer-setup-hook #'suderman/--minibuffer-defer-gc)
(add-hook 'minibuffer-exit-hook #'suderman/--minibuffer-restore-gc)
(add-function :after after-focus-change-function #'suderman/--gc-on-unfocus)

(setq gc-cons-threshold suderman/gc-normal-threshold
      gc-cons-percentage 0.1)

(provide 'suderman-defaults)
;;; suderman-defaults.el ends here
