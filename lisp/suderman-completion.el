;;; suderman-completion.el --- Minibuffer and in-buffer completion -*- lexical-binding: t; -*-

;;; Commentary:
;; Vertico handles the minibuffer; Corfu displays mode CAPFs in editing buffers.

;;; Code:

(require 'use-package)
(require 'suderman-projects)

(defvar vertico--scroll)
(defvar vertico-count)
(defvar vertico-map)
(defvar vertico-mouse-map)
(defvar vertico-scroll-margin)
(defvar xref-show-xrefs-function)
(defvar xref-show-definitions-function)
(defvar consult-project-function)
(defvar consult-buffer-sources)
(defvar consult-source-buffer)
(defvar suderman/file-frecency)

(declare-function suderman/file-frecency-ranked "suderman-dashboard" ())
(declare-function consult--file-state "consult" ())
(declare-function consult--buffer-query "consult" (&rest args))
(declare-function consult--buffer-pair "consult" (buffer))
(declare-function orderless-without-literal "orderless" (component))
(declare-function orderless-initialism "orderless" (component))
(declare-function orderless-literal "orderless" (component))
(declare-function touch-screen-relative-xy "touch-screen" (posn window))
(declare-function vertico--exhibit "vertico" ())
(declare-function vertico--goto "vertico" (index))
(declare-function vertico-exit "vertico" ())
(declare-function vertico-mouse--index "vertico-mouse" (event))
(declare-function vertico-mouse-mode "vertico-mouse" (&optional arg))
(declare-function vertico-quick-exit "vertico-quick" ())
(declare-function vertico-repeat "vertico-repeat" (&optional session))
(declare-function vertico-repeat-save "vertico-repeat" ())

(defun suderman/clear-search ()
  "Clear active isearch and lazy search highlighting."
  (interactive)
  (when (bound-and-true-p isearch-mode)
    (isearch-exit))
  (lazy-highlight-cleanup t)
  (isearch-dehighlight))

(defun suderman/consult-git-grep-in-repository (grep &rest args)
  "Run GREP in the current checkout, preserving explicit directory ARGS."
  ;; A logical work project has an Org root, not necessarily a Git root.
  (let ((consult-project-function (lambda (_) (vc-root-dir 'Git))))
    (apply grep args)))

(defun suderman/consult-ripgrep-with-source (grep &optional dir initial)
  "Run GREP over a work project's Org and source directories when DIR is nil."
  (let ((project (and (null dir) (project-current))))
    (when (suderman/project-p project)
      (let ((source (suderman/project--directory
                     suderman/project-source-root project)))
        (setq dir (if (file-directory-p source)
                      (list (project-root project) source)
                    (project-root project)))))
    (funcall grep dir initial)))

;; https://github.com/minad/vertico/discussions/615#discussioncomment-13872270
;; This relies on private Vertico scrolling and mouse APIs.
(defun suderman/vertico-touchscreen-begin (begin-event)
  "Scroll or select Vertico candidates from touch BEGIN-EVENT."
  (interactive "e")
  (let* ((begin-posn (cdadr begin-event))
         (begin-window (posn-window begin-posn))
         (begin-xy (posn-x-y begin-posn))
         (moved nil))
    (with-selected-window begin-window
      (let ((begin-scroll-pos vertico--scroll)
            (last-dline 0))
        (while
            (let ((event (read-event)))
              (pcase (car-safe event)
                ('touchscreen-update
                 (let* ((update-xy
                         (touch-screen-relative-xy
                          (cdaadr event) begin-window))
                        (dx (- (car update-xy) (car begin-xy)))
                        (dy (- (cdr update-xy) (cdr begin-xy))))
                   (when (and (not moved)
                              (or (> (abs dx) 10) (> (abs dy) 10)))
                     (setq moved t))
                   (when moved
                     (let ((dline
                            (round (/ (float dy) (default-line-height)))))
                       (unless (= dline last-dline)
                         (setq last-dline dline)
                         (let ((new-scroll-pos (- begin-scroll-pos dline)))
                           (cond
                            ((< new-scroll-pos vertico--scroll)
                             (vertico--goto
                              (+ new-scroll-pos vertico-scroll-margin)))
                            ((> new-scroll-pos vertico--scroll)
                             (vertico--goto
                              (+ new-scroll-pos vertico-count
                                 (- vertico-scroll-margin)))))
                           (vertico--exhibit)))))
                   t))
                ('touchscreen-end
                 (unless moved
                   (vertico--goto (vertico-mouse--index begin-event))
                   (vertico-exit))
                 nil))))))))

(defun suderman/vertico-setup-touchscreen ()
  "Enable touchscreen scrolling and selection for Vertico."
  (require 'vertico-mouse)
  (keymap-unset vertico-map "<touchscreen-begin>")
  (vertico-mouse-mode 1)
  (keymap-set vertico-mouse-map "<touchscreen-begin>"
              #'suderman/vertico-touchscreen-begin))

(use-package vertico
  :init
  (vertico-mode 1))

(when (featurep 'android)
  (with-eval-after-load 'vertico
    (suderman/vertico-setup-touchscreen)))

(use-package vertico-directory
  :ensure nil
  :after vertico
  :bind (:map vertico-map
              ("DEL" . vertico-directory-delete-char)
              ("M-DEL" . vertico-directory-delete-word))
  :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))

(use-package vertico-quick
  :ensure nil
  :after vertico
  :bind (:map vertico-map
              ("M-q" . vertico-quick-exit)))

(use-package vertico-repeat
  :ensure nil
  :after vertico
  :hook (minibuffer-setup . vertico-repeat-save)
  :bind ("M-s ." . vertico-repeat))

(use-package marginalia
  :init
  (marginalia-mode 1))

(defun suderman/orderless-dispatch (pattern _index _total)
  "Support !negation, ,initialism, and =literal Orderless shorthand."
  (cond
   ((and (> (length pattern) 1) (string-prefix-p "!" pattern))
    `(orderless-without-literal . ,(substring pattern 1)))
   ((and (> (length pattern) 1) (string-prefix-p "," pattern))
    `(orderless-initialism . ,(substring pattern 1)))
   ((and (> (length pattern) 1) (string-prefix-p "=" pattern))
    `(orderless-literal . ,(substring pattern 1)))))

(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles basic partial-completion orderless))))
  (orderless-style-dispatchers '(suderman/orderless-dispatch)))

(use-package consult
  ;; consult-customize expands to this non-autoloaded helper.
  :functions consult--customize-put
  :bind
  (("C-x b" . consult-buffer)
   ("M-s r" . consult-ripgrep)
   ("M-s l" . consult-line)
   ("M-s i" . consult-imenu)
   ([remap bookmark-jump] . consult-bookmark)
   :map minibuffer-local-map
   ("M-r" . consult-history))
  :init
  (with-eval-after-load 'xref
    (setq xref-show-xrefs-function #'consult-xref
          xref-show-definitions-function #'consult-xref))
  :custom
  (consult-narrow-key "<")
  (consult-async-min-input 2)
  (consult-async-input-debounce 0.1)
  (consult-async-input-throttle 0.1)
  (consult-async-refresh-delay 0.1)
  :config
  (require 'consult-compile)
  (advice-add 'consult-git-grep :around
              #'suderman/consult-git-grep-in-repository)
  (advice-add 'consult-ripgrep :around
              #'suderman/consult-ripgrep-with-source)
  ;; Hide unviewed background files (such as Org Agenda buffers) from the
  ;; default buffer list, matching IBuffer's default view.
  (plist-put consult-source-buffer :items
             (lambda ()
               (consult--buffer-query
                :sort 'visibility
                :predicate (lambda (buf)
                             (not (and (buffer-file-name buf)
                                       (not (buffer-local-value
                                             'buffer-display-time buf)))))
                :as #'consult--buffer-pair)))
  (defvar suderman/consult-source-frequent
    `(:name "Frequent"
      :narrow ?F
      :category file
      :face consult-file
      :history file-name-history
      :state ,#'consult--file-state
      :enabled ,(lambda () (and (boundp 'suderman/file-frecency)
                                suderman/file-frecency))
      :items ,(lambda ()
                (mapcar #'car (take 15 (suderman/file-frecency-ranked)))))
    "Consult buffer source for high-frecency files.")
  (unless (memq 'suderman/consult-source-frequent consult-buffer-sources)
    (let ((tail (memq 'consult-source-buffer consult-buffer-sources)))
      (if tail
          (setcdr tail (cons 'suderman/consult-source-frequent (cdr tail)))
        (push 'suderman/consult-source-frequent consult-buffer-sources))))
  ;; Keep in-buffer previews immediate; avoid opening files on every keypress.
  (consult-customize
   consult-ripgrep consult-git-grep consult-grep
   :preview-key '("C-SPC" :debounce 0.2 any))
  (consult-customize
   consult-bookmark consult-source-bookmark
   :preview-key "C-SPC"))

(use-package embark
  :bind
  (("C-." . embark-act)
   ("C-;" . embark-dwim)
   :map minibuffer-local-map
   ("C-c C-e" . embark-export)
   ("C-c C-l" . embark-collect)))

(use-package embark-consult
  :after (embark consult)
  :demand t
  :hook (embark-collect-mode . consult-preview-at-point-mode))

;; Keep TAB's usual indentation, with completion when indentation is done.
(setq tab-always-indent 'complete
      text-mode-ispell-word-completion nil)

(use-package corfu
  :custom
  (global-corfu-minibuffer nil)
  (corfu-auto t)
  (corfu-auto-prefix 2)
  (corfu-auto-delay (if (featurep 'android) 0.2 0.1))
  (corfu-cycle t)
  ;; Nothing is selected until TAB or C-n; the selection shows in the text and
  ;; further typing keeps it, so RET is optional.
  (corfu-preselect 'prompt)
  (corfu-preview-current 'insert)
  (corfu-popupinfo-delay '(0.5 . 0.5))
  :bind (:map corfu-map
              ("TAB" . corfu-next)
              ([tab] . corfu-next)
              ("S-TAB" . corfu-previous)
              ([backtab] . corfu-previous))
  :init
  ;; Emacs 31 child frames float over both GUI and TTY buffers.
  (global-corfu-mode 1)
  (corfu-history-mode 1)
  (unless (featurep 'android)
    (corfu-popupinfo-mode 1)))

;; Savehist is already enabled in suderman-defaults; retain choices across runs.
(add-to-list 'savehist-additional-variables 'corfu-history)

(use-package nerd-icons-corfu
  :after corfu
  :demand t
  :config
  (when (suderman/nerd-fonts-available-p)
    (add-to-list 'corfu-margin-formatters #'nerd-icons-corfu-formatter)))

(use-package cape
  :demand t
  :config
  ;; Mode CAPFs (including Eglot and pcomplete) win; no merged LSP candidates.
  (defalias 'suderman/cape-dabbrev
    (cape-capf-prefix-length #'cape-dabbrev 3))
  (add-hook 'completion-at-point-functions #'cape-file t)
  (add-hook 'completion-at-point-functions #'suderman/cape-dabbrev t))

;; Shell prompts already complete on TAB; avoid unsolicited menus while typing.
(add-hook 'eshell-mode-hook (lambda () (setq-local corfu-auto nil)))
(add-hook 'comint-mode-hook (lambda () (setq-local corfu-auto nil)))

(provide 'suderman-completion)
;;; suderman-completion.el ends here
