;;; suderman-org.el --- Org agenda and capture workflow -*- lexical-binding: t; -*-

;;; Commentary:
;; Keep daily Org work centered on a few phone-friendly files.

;;; Code:

(require 'use-package)
(require 'cl-lib)
(require 'face-remap)
(require 'suderman-paths)
(require 'suderman-treesit)
(eval-when-compile
  (require 'org-macs)
  (require 'org-agenda))

(defvar org-done-keywords)
(defvar org-not-done-keywords)
(defvar org-archive-subtree-save-file-p)
(defvar org-archive-from-agenda)
(defvar org-tag-line-re)
(defvar org-indent-indentation-per-level)
(defvar markdown-ts-unordered-list-marker)
(defvar org-state)
(defvar org-file-tags)
(defvar org-highlight-links)
(defvar org-font-lock-extra-keywords)
(defvar font-lock-beg)
(defvar jit-lock-start)

(declare-function suderman/dired-archive "suderman-files" ())
(declare-function suderman/dirvish "suderman-files" (&optional path))
(declare-function suderman/open-directory-externally "suderman-files" (directory))
(declare-function org-attach-dir "org-attach" (&optional create-if-not-exists-p no-fs-check))
(declare-function suderman/theme-blend "suderman-appearance" (face alpha))
(declare-function suderman/variable-pitch-available-p "suderman-appearance" ())
(declare-function suderman/meow-off "suderman-windows" ())
(declare-function suderman/meow-insert "suderman-meow" ())
(declare-function meow--selection-type "meow-util" ())
(declare-function meow-purrsist-adopt-region "meow-purrsist" (&optional line))
(declare-function suderman/meow-delete-line "suderman-meow" ())
(declare-function suderman/meow-kill-line "suderman-meow" ())
(declare-function suderman/meow-paste "suderman-meow" ())
(declare-function suderman/meow-save "suderman-meow" ())
(declare-function suderman/meow--cancel-active-selection "suderman-meow" ())
(declare-function suderman/meow--fold-move "suderman-meow" (bounce start fold))
(defvar meow-use-clipboard)
(defvar org-mouse-map)
(declare-function suderman/enable-fold-taps "suderman-android" (line-p toggle))
(declare-function suderman/tap-repeats-p "suderman-android" (beg end))
(declare-function suderman/tap-frame-p "suderman-android" (&optional frame))
(declare-function suderman/mouse-set-point-or-fold "suderman-android"
                  (event &optional promote-to-region))
(declare-function org-open-at-mouse "org" (ev))
(declare-function org-indent-mode "org-indent" (&optional arg))
(declare-function suderman/refresh-font-lock "suderman-defaults" ())
(declare-function org-restart-font-lock "org" ())
(declare-function org-link-preview-region "ol" (&optional include-linked refresh beg end))
(declare-function org-link-preview-clear "ol" (&optional beg end))
(declare-function consult-org-agenda "consult-org" (&optional match))
(declare-function consult-org-heading "consult-org" (&optional match scope))
(declare-function org-agenda "org-agenda" (&optional arg keys restriction))
(declare-function org-agenda-redo "org-agenda" (&optional all))
(declare-function org-agenda-redo-all "org-agenda" (&optional exhaustive))
(declare-function org-remove-subtree-entries-from-agenda "org-agenda"
                  (&optional buf beg end))
(declare-function meow-keypad "meow-keypad")
(declare-function org-agenda-deadline "org-agenda" (arg &optional time))
(declare-function org-agenda-goto-today "org-agenda" ())
(declare-function org-agenda-maybe-redo "org-agenda" ())
(declare-function org-agenda-refile "org-agenda" (&optional goto rfloc no-update))
(declare-function org-agenda-schedule "org-agenda" (arg &optional time))
(declare-function org-agenda-todo "org-agenda" (&optional arg))
(declare-function org-agenda-write "org-agenda" (file &optional open nosettings _))
(declare-function org-todo-list "org-agenda" (&optional arg))
(declare-function org-get-todo-state "org" ())
(declare-function org-todo "org" (&optional arg))
(declare-function org-mouse-todo-menu "org-mouse" (state))
(declare-function org-link-set-parameters "ol" (type &rest parameters))
(declare-function org-agenda-files "org" (&optional unrestricted archives))
(declare-function org-entry-get "org" (epom property &optional inherit literal-nil))
(declare-function org-get-heading "org" (&optional no-tags no-todo no-priority no-comment))
(declare-function org-time-string-to-time "org" (s))
(declare-function org-get-tags "org" (&optional epom local))
(declare-function org-set-tags "org" (tags))
(declare-function org-schedule "org" (arg &optional time))

(defun suderman/org-apply-heading-faces (&optional _theme)
  "Scale Org headings and give tags a separate neutral color."
  (dolist (face-height '((org-level-1 . 1.35)
                         (org-level-2 . 1.22)
                         (org-level-3 . 1.14)
                         (org-level-4 . 1.08)
                         (org-level-5 . 1.04)
                         (org-level-6 . 1.02)
                         (org-level-7 . 1.0)
                         (org-level-8 . 1.0)))
    (set-face-attribute (car face-height) nil :height (cdr face-height)))
  (set-face-attribute 'org-tag nil :foreground 'unspecified
                      :inherit 'font-lock-doc-face)
  (set-face-attribute 'org-checkbox nil :foreground 'unspecified
                      :inherit '(font-lock-type-face bold))
  (set-face-attribute 'org-ellipsis nil :foreground 'unspecified
                      :inherit 'font-lock-keyword-face :underline nil))

(add-hook 'enable-theme-functions #'suderman/org-apply-heading-faces)
;; Markdown headings inherit these, sometimes before any Org buffer opens.
(with-eval-after-load 'org-faces
  (suderman/org-apply-heading-faces))

(defun suderman-org-unload-function ()
  "Remove display callbacks before `suderman-org' functions are unloaded."
  ;; These callback lists are not ordinary hooks known to `unload-feature'.
  (remove-hook 'enable-theme-functions #'suderman/org-apply-heading-faces)
  (remove-hook 'enable-theme-functions #'suderman/org-apply-log-entry-faces)
  (remove-hook 'enable-theme-functions #'suderman/org-apply-date-faces)
  (remove-hook 'window-buffer-change-functions #'suderman/org--finish-deferred-ui)
  (advice-remove 'org-agenda-files #'suderman/org--ensure-agenda-files)
  (advice-remove 'org-agenda-prepare-buffers #'suderman/org-agenda-fast-prepare)
  (when (timerp suderman/org-date-timer)
    (cancel-timer suderman/org-date-timer))
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'org-mode)
        (suderman/org-remove-fold-arrows))))
  nil)

(defun suderman/org-enable-tag-face ()
  "Keep heading tags distinct even when a completed heading gets its own face."
  (font-lock-add-keywords
   nil `((,org-tag-line-re (1 'font-lock-doc-face prepend))) t))

(add-hook 'org-mode-hook #'suderman/org-enable-tag-face)

(defface suderman/org-date '((t :inherit org-date :underline nil))
  "Active timestamp more than a week away, shown as a shaded chip."
  :group 'org-faces)

(defface suderman/org-date-soon '((t :inherit org-date :underline nil))
  "Active timestamp from today through six days ahead."
  :group 'org-faces)

(defface suderman/org-date-past '((t :inherit shadow :underline nil))
  "Active timestamp that has passed and does not repeat."
  :group 'org-faces)

(defface suderman/org-date-inactive '((t :inherit font-lock-doc-face :underline nil))
  "Inactive timestamp, a record rather than a plan."
  :group 'org-faces)

(defun suderman/org-apply-date-faces (&rest _)
  "Shade timestamp chips with their own color blended into the background."
  (pcase-dolist (`(,face ,color ,alpha)
                 '((suderman/org-date org-date 0.12)
                   (suderman/org-date-soon org-date 0.28)
                   (suderman/org-date-past shadow 0.06)
                   (suderman/org-date-inactive font-lock-doc-face 0.08)))
    (set-face-background face (or (suderman/theme-blend color alpha) 'unspecified))))

(add-hook 'enable-theme-functions #'suderman/org-apply-date-faces)
(with-eval-after-load 'org-faces
  (suderman/org-apply-date-faces))

(defun suderman/org-date-face ()
  "Return the chip face for the timestamp or range Org just matched."
  (save-match-data
    (let ((text (match-string 0)))
      (if (eq (aref text 0) ?\[)
          'suderman/org-date-inactive
        (let* ((last (and (string-match ".*\\([0-9]\\{4\\}-[0-9][0-9]-[0-9][0-9]\\)" text)
                          (match-string 1 text)))
               (days (and last (- (org-time-string-to-absolute last) (org-today)))))
          (cond ((null days) 'suderman/org-date)
                ;; A repeating timestamp comes around again.
                ((and (< days 0) (not (string-match-p "[.+]?\\+[0-9]+[hdwmy]" text)))
                 'suderman/org-date-past)
                ((= days 0) '((:weight bold) suderman/org-date-soon))
                ((<= 0 days 6) 'suderman/org-date-soon)
                (t 'suderman/org-date)))))))

(defun suderman/org-enable-date-faces ()
  "Show timestamps as chips: muted when inactive or past, stronger when soon."
  ;; Keep Org's matcher, after heading states but before code and comments.
  (setq org-font-lock-extra-keywords
        (cl-loop for rule in (assq-delete-all 'org-activate-dates
                                             org-font-lock-extra-keywords)
                 when (and (memq 'date org-highlight-links)
                           (eq (car-safe rule) 'org-font-lock-add-priority-faces))
                 collect '(org-activate-dates
                           (0 (or (ignore-errors (suderman/org-date-face)) 'org-date)
                              prepend))
                 collect rule)))

(add-hook 'org-font-lock-set-keywords-hook #'suderman/org-enable-date-faces)

(defun suderman/org-repeater-label (count unit)
  "Describe a repeater of COUNT UNITs, such as \"↻ weekly\"."
  (let ((name (cdr (assoc unit '(("h" . "hour") ("d" . "day") ("w" . "week")
                                 ("m" . "month") ("y" . "year"))))))
    (concat "↻ " (if (equal count "1")
                     (if (equal unit "d") "daily" (concat name "ly"))
                   (format "every %s %ss" count name)))))

(defun suderman/org-fontify-repeaters (limit)
  "Show timestamp repeaters from point to LIMIT in words."
  (remove-overlays (point) limit 'suderman/org-repeater t)
  (unless suderman/org-literal
    (while (re-search-forward
            (concat "[[<][0-9]\\{4\\}-[0-9][0-9]-[0-9][0-9] [^]>\n]*?"
                    ;; +, ++, and .+ differ only in how Org catches up.
                    "\\([.+]?\\+\\([0-9]+\\)\\([hdwmy]\\)\\(?:/[0-9]+[hdwmy]\\)?\\)")
            limit t)
      (let ((overlay (make-overlay (match-beginning 1) (match-end 1) nil t nil)))
        (overlay-put overlay 'suderman/org-repeater t)
        (overlay-put overlay 'evaporate t)
        (overlay-put overlay 'display (suderman/org-repeater-label
                                       (match-string-no-properties 2)
                                       (match-string-no-properties 3))))))
  nil)

(defun suderman/org-fontify-date-brackets (limit)
  "Hide the angle brackets of active timestamps from point to LIMIT.
They hide like link brackets, so literal view shows them again."
  (remove-overlays (point) limit 'suderman/org-date-bracket t)
  (unless suderman/org-literal
    (while (re-search-forward org-ts-regexp limit t)
      (dolist (position (list (match-beginning 0) (1- (match-end 0))))
        (let ((overlay (make-overlay position (1+ position) nil t nil)))
          (overlay-put overlay 'suderman/org-date-bracket t)
          (overlay-put overlay 'evaporate t)
          (overlay-put overlay 'invisible 'org-link)))))
  nil)

(defvar suderman/org--list-bullets-cache nil
  "Cached unordered list bullets shared with `markdown-ts-mode'.")

(defun suderman/org-list-bullets ()
  "Return Markdown's unordered list glyphs by depth, so Org lists match."
  (or suderman/org--list-bullets-cache
      (setq suderman/org--list-bullets-cache
            (progn
              (require 'markdown-ts-mode nil t)
              ;; The Android APK's markdown-ts-mode lacks this option; use its default.
              (if (boundp 'markdown-ts-unordered-list-marker)
                  (mapcar (lambda (marker)
                            (if (stringp (car marker)) (string-trim (car marker)) "•"))
                          markdown-ts-unordered-list-marker)
                '("●" "○" "◼" "•"))))))

(defun suderman/org-fontify-list-bullets (limit)
  "Show unordered list bullets from point to LIMIT as Markdown does, by depth."
  (unless suderman/org-literal
    (let ((bullets (suderman/org-list-bullets))
          struct parents)
      (while (re-search-forward "^\\(?:[ \t]*\\([-+]\\)\\|[ \t]+\\(\\*\\)\\)[ \t]+" limit t)
        (let ((bullet (or (match-beginning 1) (match-beginning 2)))
              (end (match-end 0)))
          (save-excursion
            (goto-char bullet)
            (when (org-at-item-p)
              (let ((item (line-beginning-position))
                    (depth 0))
                ;; One structure serves every item of the same list.
                (unless (assq item struct)
                  (setq struct (org-list-struct)
                        parents (org-list-parents-alist struct)))
                (while (setq item (cdr (assq item parents)))
                  (setq depth (1+ depth)))
                (compose-region bullet (1+ bullet)
                                (nth (mod depth (length bullets)) bullets)))))
          (goto-char end)))))
  nil)

(defvar suderman/org-date-timer nil
  "Timer that refreshes past and soon timestamps after midnight.")

(defun suderman/org-refresh-dates ()
  "Refontify Org buffers so timestamp chips follow the new day."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'org-mode)
        (font-lock-flush)))))

(when (timerp suderman/org-date-timer)
  (cancel-timer suderman/org-date-timer))
(setq suderman/org-date-timer
      (run-at-time "00:01" (* 24 60 60) #'suderman/org-refresh-dates))

(defface suderman/org-drawer-block
  '((t (:extend t)))
  "Source-block background for the contents of property and logbook drawers."
  :group 'org-faces)

(defface suderman/org-drawer-label
  '((t (:inherit shadow :extend nil)))
  "Muted face, without a background, for drawer labels and their :END:."
  :group 'org-faces)

(defun suderman/org-apply-block-face-geometry ()
  "Keep folded block openers compact and expanded block endings full-width."
  (when (facep 'org-block-begin-line)
    (set-face-extend 'org-block-begin-line nil)
    (set-face-extend 'org-block-end-line t)))

(with-eval-after-load 'org-faces
  (suderman/org-apply-block-face-geometry))

(defun suderman/org-fontify-source-block-openers (limit)
  "Extend expanded source-block openers, but not folded ones, to LIMIT."
  (let ((case-fold-search t))
    (catch 'found
      (while (re-search-forward
              "^[ \t]*#\\+begin_src\\(?:[ \t].*\\)?$" limit t)
        (let* ((begin (match-beginning 0))
               (element (save-excursion (goto-char begin) (org-element-at-point))))
          (when (and (eq (org-element-type element) 'src-block)
                     (= begin (org-element-property :post-affiliated element)))
            (let ((newline (line-end-position)))
              (when (< newline (point-max))
                ;; Folding hides the extending newline and leaves the compact
                ;; `org-block-begin-line' face visible.
                (add-face-text-property newline (1+ newline) 'org-block t))
              (goto-char (min (1+ newline) (point-max)))
              (throw 'found t)))))
      nil)))

(defun suderman/org-fontify-drawer-blocks (limit)
  "Style real PROPERTIES and LOGBOOK drawers like source blocks to LIMIT."
  (let ((case-fold-search t))
    (catch 'found
      (while (re-search-forward "^[ \t]*:\\(PROPERTIES\\|LOGBOOK\\):[ \t]*$" limit t)
        (let* ((begin (match-beginning 0))
               (element (save-excursion (goto-char begin) (org-element-at-point))))
          ;; Let Org reject drawer-like text inside source/example blocks.
          (when (and (memq (org-element-type element) '(property-drawer drawer))
                     (= begin (org-element-property :post-affiliated element)))
            (let* ((end-bounds
                    (save-excursion
                      (re-search-forward "^[ \t]*:END:[ \t]*$"
                                         (org-element-property :end element) t)
                      (let ((end-begin (match-beginning 0)))
                        ;; Include the delimiter even without a final newline.
                        (forward-line 1)
                        (cons end-begin (point)))))
                   (end-begin (car end-bounds))
                   (end (cdr end-bounds))
                   (body-begin (save-excursion
                                 (goto-char begin)
                                 (line-end-position))))
              ;; Only the contents get a background; the label and :END: lines
              ;; stay plain, open or folded.
              (add-face-text-property (min (1+ body-begin) end-begin) end-begin
                                      'suderman/org-drawer-block)
              (add-face-text-property begin body-begin
                                      'suderman/org-drawer-label)
              ;; A prose-font newline would make the label line taller only
              ;; while the drawer is open.
              (add-face-text-property body-begin (min (1+ body-begin) end)
                                      'suderman/fixed-pitch-text t)
              (add-face-text-property end-begin end 'suderman/org-drawer-label)
              (put-text-property begin end 'font-lock-multiline t)
              (goto-char end)
              (throw 'found t)))))
      nil)))

(defun suderman/org-extend-drawer-region ()
  "Start partial fontification at the enclosing drawer's opening line."
  ;; A newly typed :END: has no old font-lock-multiline range to extend.
  (save-excursion
    (goto-char font-lock-beg)
    (when-let* ((drawer (org-element-lineage (org-element-at-point)
                                           '(drawer property-drawer) t))
                (begin (org-element-property :post-affiliated drawer)))
      (when (< begin font-lock-beg)
        (setq font-lock-beg begin)
        t))))

(defconst suderman/org-log-state-re
  (concat "^\\([ \t]*\\)- State \"\\([^\"\n]+\\)\"[ \t]+from"
          "\\(?:[ \t]+\"\\([^\"\n]*\\)\"\\)?[ \t]+\\[\\([^]\n]+\\)\\]"
          "\\(?:[ \t]*\\\\\\\\\\)?[ \t]*$")
  "A LOGBOOK state change: indentation, new state, old state, timestamp.")

(defface suderman/org-log-odd '((t :extend t))
  "Background for the first and every other LOGBOOK entry."
  :group 'org-faces)

(defface suderman/org-drawer-entry '((t :height 0.9))
  "Text size of PROPERTIES and LOGBOOK entries, relative to their usual size."
  :group 'org-faces)

(defface suderman/org-log-even '((t :extend t))
  "Background for the second and every other LOGBOOK entry."
  :group 'org-faces)

(defun suderman/org-apply-log-entry-faces (&rest _)
  "Shade LOGBOOK entries 5% and 10% from the drawer toward the foreground.
Both differ from the drawer's own label and :END: lines."
  (let ((background (face-background 'suderman/org-drawer-block nil t))
        (foreground (face-foreground 'default nil t)))
    (when-let* (((and (stringp background) (stringp foreground)))
                (background-rgb (color-name-to-rgb background))
                (foreground-rgb (color-name-to-rgb foreground)))
      (pcase-dolist (`(,face . ,alpha) '((suderman/org-log-odd . 0.05)
                                         (suderman/org-log-even . 0.10)))
        (set-face-background face (apply #'color-rgb-to-hex
                                         (append (color-blend foreground-rgb
                                                              background-rgb alpha)
                                                 '(2))))))))

(add-hook 'enable-theme-functions #'suderman/org-apply-log-entry-faces)
(with-eval-after-load 'org-faces
  (suderman/org-apply-log-entry-faces))

(defun suderman/org-log-overlay (begin end &rest properties)
  "Add a LOGBOOK display overlay from BEGIN to END with PROPERTIES."
  (let ((overlay (make-overlay begin end nil t nil)))
    (overlay-put overlay 'suderman/org-log t)
    (overlay-put overlay 'evaporate t)
    (while properties
      (overlay-put overlay (pop properties) (pop properties)))))

(defun suderman/org-log-state-display (to from stamp quiet background)
  "Return the compact LOGBOOK line for TO from FROM at STAMP.
QUIET mutes the whole line.  BACKGROUND is the entry's background face,
which overlay faces would not otherwise give a display string."
  (let ((state (lambda (keyword)
                 (propertize keyword 'face
                             ;; State faces carry their own heading background.
                             ;; The relative size must precede the absolute one.
                             (list background 'suderman/org-drawer-entry
                                   (if quiet 'shadow (or (org-get-todo-face keyword) 'org-todo))
                                   'suderman/fixed-pitch-text))))
        (muted (lambda (text)
                 (propertize text 'face (list background 'suderman/org-drawer-entry
                                              'shadow 'suderman/fixed-pitch-text)))))
    (concat (if (string-empty-p from) "" (concat (funcall state from) (funcall muted " → ")))
            (funcall state to) (funcall muted (concat "  " stamp)))))

(defun suderman/org-decorate-log-entry (end prefix background)
  "Decorate the LOGBOOK entry whose state line was just matched, up to END.
PREFIX is the org-indent width in columns.  BACKGROUND shades the entry."
  (let* ((line (match-beginning 0))
         (to (match-string 2))
         (from (or (match-string 3) ""))
         (stamp (match-string 4))
         (bullet (match-end 1))
         (state-end (match-end 0))
         (notes (progn (forward-line 1) (point))))
    (while (and (< (point) end)
                (not (looking-at-p "^[ \t]*\\(?:- \\|CLOCK:\\|:END:\\)")))
      (forward-line 1))
    (let* ((notes-end (point))
           (text (replace-regexp-in-string
                  org-link-bracket-re ""
                  (buffer-substring-no-properties notes notes-end)))
           (quiet (string-match-p "\\`[ \t\n]*no changes?\\.?[ \t\n]*\\'"
                                  (downcase text))))
      ;; Above the per-line overlays, so its relative size scales their text.
      (suderman/org-log-overlay line notes-end
                                'face (list background 'suderman/org-drawer-entry)
                                'priority 1)
      (suderman/org-log-overlay
       bullet state-end
       'display (suderman/org-log-state-display to from stamp quiet background))
      (goto-char notes)
      (while (< (point) notes-end)
        ;; Monospace up to the note text, so its column is predictable.
        (let ((lead (point))
              (column (+ prefix (skip-chars-forward " \t"))))
          (when (looking-at org-link-bracket-re)
            ;; Link markup is hidden, so only its label takes columns.
            (setq column (+ column (length (or (match-string 2) (match-string 1)))))
            (goto-char (match-end 0))
            (setq column (+ column (skip-chars-forward " \t"))))
          (suderman/org-log-overlay lead (point) 'face 'suderman/fixed-pitch-text)
          ;; Keep org-indent's margin, then the entry's background to the text.
          ;; Monospace spaces, since a prefix string ignores :align-to.
          (suderman/org-log-overlay
           lead (line-end-position)
           'wrap-prefix (concat (propertize (make-string prefix ?\s)
                                            'face '(org-indent suderman/fixed-pitch-text))
                                (propertize (make-string (- column prefix) ?\s)
                                            'face (list background 'suderman/org-drawer-entry
                                                        'suderman/fixed-pitch-text)))
           'face (and quiet 'shadow)))
        (forward-line 1))
      (goto-char notes-end))))

(defun suderman/org-decorate-logbook (begin end)
  "Show state changes in the LOGBOOK body from BEGIN to END compactly.
Notes of \"No change.\" runs are muted, entries alternate two shades, and
wrapped notes hang under their text.  Literal view shows the raw text."
  (remove-overlays begin end 'suderman/org-log t)
  (unless suderman/org-literal
    (save-excursion
      (goto-char begin)
      (let ((prefix (if (bound-and-true-p org-indent-mode)
                        (* (or (org-current-level) 0) org-indent-indentation-per-level)
                      0))
            (odd t))
        (while (re-search-forward suderman/org-log-state-re end t)
          (suderman/org-decorate-log-entry
           end prefix (if odd 'suderman/org-log-odd 'suderman/org-log-even))
          (setq odd (not odd)))))))

(defun suderman/org-stripe-properties (begin end)
  "Shade property lines from BEGIN to END like LOGBOOK entries."
  (remove-overlays begin end 'suderman/org-log t)
  (unless suderman/org-literal
    (save-excursion
      (goto-char begin)
      (let ((odd t))
        (while (< (point) end)
          (suderman/org-log-overlay
           (point) (min (line-beginning-position 2) end)
           'face (list (if odd 'suderman/org-log-odd 'suderman/org-log-even)
                       'suderman/org-drawer-entry))
          (setq odd (not odd))
          (forward-line 1))))))

(defun suderman/org-fontify-drawer-entries (limit)
  "Decorate each LOGBOOK and PROPERTIES drawer from point to LIMIT."
  (let ((case-fold-search t))
    ;; A decorated drawer can end past LIMIT when fontification splits it.
    (while (and (< (point) limit)
                (re-search-forward "^[ \t]*:\\(LOGBOOK\\|PROPERTIES\\):[ \t]*$" limit t))
      (let* ((begin (match-beginning 0))
             (element (save-excursion (goto-char begin) (org-element-at-point)))
             (type (org-element-type element))
             (contents-begin (org-element-property :contents-begin element)))
        (when (and (memq type '(drawer property-drawer))
                   (= begin (org-element-property :post-affiliated element))
                   ;; An empty drawer has no contents to decorate.
                   contents-begin)
          (funcall (if (eq type 'drawer)
                       #'suderman/org-decorate-logbook
                     #'suderman/org-stripe-properties)
                   contents-begin (org-element-property :contents-end element)))
        (goto-char (max (point) (org-element-property :end element))))))
  nil)

(defconst suderman/org-block-font-lock-keywords
  '((suderman/org-fontify-source-block-openers)
    (suderman/org-fontify-drawer-blocks)
    (suderman/org-fontify-drawer-entries)
    (suderman/org-fontify-repeaters)
    (suderman/org-fontify-date-brackets)
    (suderman/org-fontify-list-bullets)))

(defun suderman/org-enable-drawer-blocks ()
  "Append collapsible block backgrounds after Org's fontification."
  (font-lock-remove-keywords nil suderman/org-block-font-lock-keywords)
  (font-lock-add-keywords nil suderman/org-block-font-lock-keywords t)
  (add-hook 'font-lock-extend-region-functions
            #'suderman/org-extend-drawer-region nil t))

(add-hook 'org-mode-hook #'suderman/org-enable-drawer-blocks)

(defun suderman/org-refresh-drawer-blocks ()
  "Install current block styling and refontify existing Org buffers."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'org-mode)
        (suderman/org-enable-drawer-blocks)
        (font-lock-flush)))))

(suderman/org-refresh-drawer-blocks)

(defvar-local suderman/org-fixed-pitch-cookies nil)
(defvar-local suderman/org-literal nil
  "Non-nil when `suderman/org-toggle-formatting' shows raw Org syntax.")

(defun suderman/org-enable-mixed-pitch ()
  "Use proportional prose with fixed-width structural text in GUI Org buffers."
  (when (and (not suderman/org-literal)
             (suderman/variable-pitch-available-p))
    (variable-pitch-mode 1)
    (mapc #'face-remap-remove-relative suderman/org-fixed-pitch-cookies)
    ;; Base16 gives block delimiters their own faces instead of org-meta-line.
    ;; Org gives cells starting with = the formula face.  Tags are not
    ;; column-aligned here.  Links and TODO colors stay theme-owned.
    (setq suderman/org-fixed-pitch-cookies
          (mapcar (lambda (face)
                    (face-remap-add-relative face 'suderman/fixed-pitch-text))
                  '(org-block org-block-begin-line suderman/org-drawer-label
                    org-code org-verbatim org-table org-formula org-meta-line
                    org-special-keyword org-document-info-keyword
                    org-property-value org-drawer org-checkbox org-date
                    org-todo org-done org-tag org-indent)))))

(defun suderman/org-refresh-mixed-pitch (&optional frame)
  "Enable mixed typography in existing Org buffers when GUI FRAME is created."
  (when (display-graphic-p frame)
    (with-selected-frame (or frame (selected-frame))
      (dolist (buffer (buffer-list))
        (with-current-buffer buffer
          (when (and (derived-mode-p 'org-mode)
                     (not suderman/org-literal)
                     (not suderman/org-fixed-pitch-cookies))
            (suderman/org-enable-mixed-pitch)))))))

(add-hook 'org-mode-hook #'suderman/org-enable-mixed-pitch)
(add-hook 'after-make-frame-functions #'suderman/org-refresh-mixed-pitch)
(suderman/org-refresh-mixed-pitch)

(defun suderman/org-toggle-formatting ()
  "Switch this Org buffer between formatted and literal views.
Literal shows link targets, emphasis markers, entities, stars, and images
as raw text, flush left and in monospace."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "Not an Org buffer"))
  (setq suderman/org-literal (not suderman/org-literal))
  (let ((formatted (not suderman/org-literal)))
    (setq-local org-link-descriptive formatted
                org-hide-emphasis-markers formatted
                org-pretty-entities formatted)
    (unless formatted
      (decompose-region (point-min) (point-max)))
    (org-indent-mode (if formatted 1 -1))
    (when (fboundp 'org-superstar-mode)
      (org-superstar-mode (if formatted 1 -1)))
    (if formatted
        (suderman/org-enable-mixed-pitch)
      (variable-pitch-mode -1))
    (suderman/refresh-font-lock)
    (if formatted
        (org-link-preview-region)
      (org-link-preview-clear))
    (message "Org %s" (if formatted "formatted" "literal"))))

(defun suderman/org-auto-save-visited-p ()
  "Return non-nil when the current Org file is safe to save automatically."
  (and (derived-mode-p 'org-mode)
       buffer-file-name
       (file-in-directory-p buffer-file-name org-directory)
       (verify-visited-file-modtime (current-buffer))))

(defun suderman/org-refresh-agenda-after-revert ()
  "Refresh a visible Org Agenda after reverting a synced Org file."
  (when (fboundp 'org-agenda-maybe-redo)
    (save-current-buffer
      (save-selected-window
        (org-agenda-maybe-redo)))))

(defun suderman/org-enable-synced-file-behavior ()
  "Refresh Agenda when the current file under `org-directory' is reverted."
  (when (and buffer-file-name
             (file-in-directory-p buffer-file-name org-directory))
    (add-hook 'after-revert-hook
              #'suderman/org-refresh-agenda-after-revert nil t)))

(add-hook 'org-mode-hook #'suderman/org-enable-synced-file-behavior)

(dolist (buffer (buffer-list))
  (with-current-buffer buffer
    (when (derived-mode-p 'org-mode)
      (suderman/org-enable-synced-file-behavior))))

(defvar suderman/org-todo-menu nil
  "Overlay showing the open TODO state menu, if any.")

(defun suderman/org-todo-menu-states (current)
  "Return this buffer's TODO keywords in a ring starting at CURRENT.
Keywords of the later sequences, such as AUTO, follow the first keyword."
  (let* ((main (car org-todo-sets))
         (states (append (list (car main))
                         (apply #'append (cdr org-todo-sets))
                         (cdr main)))
         (tail (member current states)))
    (append tail (butlast states (length tail)))))

(defun suderman/org-todo-menu-close ()
  "Close the TODO state menu."
  (when suderman/org-todo-menu
    (delete-overlay suderman/org-todo-menu)
    (setq suderman/org-todo-menu nil))
  (remove-hook 'pre-command-hook #'suderman/org-todo-menu-dismiss))

(defun suderman/org-todo-menu-dismiss ()
  "Close the TODO state menu before any command except a choice from it."
  (unless (memq this-command '(suderman/org-todo-menu-press
                               suderman/org-todo-menu-choose))
    (suderman/org-todo-menu-close)))

(defun suderman/org-todo-menu-press ()
  "Ignore a press on the TODO state menu; the click chooses."
  (interactive))

(put 'suderman/org-todo-menu-press 'ignored-mouse-command t)

(defun suderman/org-todo-menu-choose (event)
  "Set the state clicked by EVENT in the TODO state menu, then close it.
Clicking the current state, leftmost, only closes the menu."
  (interactive "e")
  (let* ((overlay suderman/org-todo-menu)
         (start (and overlay (overlay-start overlay)))
         (object (posn-string (event-start event)))
         (state (and object (get-text-property (cdr object) 'suderman/org-todo-state
                                               (car object)))))
    (suderman/org-todo-menu-close)
    (when (and start state (not (equal state (overlay-get overlay 'suderman/org-todo-state))))
      (select-window (posn-window (event-start event)))
      (goto-char start)
      (org-todo state))))

(defvar suderman/org-todo-menu-map
  (let ((map (make-sparse-keymap)))
    (define-key map [down-mouse-1] #'suderman/org-todo-menu-press)
    (define-key map [mouse-1] #'suderman/org-todo-menu-choose)
    (define-key map [mouse-2] #'suderman/org-todo-menu-choose)
    map)
  "Mouse bindings on the states of the TODO state menu.")

(defun suderman/org-todo-hover-face (face)
  "Return the hover face for a state shown in FACE: its own color, reversed."
  `(:inherit ,face :inverse-video t))

(defun suderman/org-mouse-todo-menu (event)
  "Show every TODO state over the keyword clicked by EVENT.
NOTE, always last, removes the state.  The menu covers the start of the
title and is padded to end exactly where a title character did, so the
rest of the line neither moves nor rewraps.  A second click on a state
sets it; any other command closes it."
  (interactive "e")
  (suderman/org-todo-menu-close)
  (mouse-set-point event)
  (when (save-excursion (org-back-to-heading t)
                        (looking-at org-complex-heading-regexp))
    (let* ((current (match-string 2))
           (start (match-beginning 2))
           ;; Separators need their own unchanged hover face, or Emacs
           ;; hovers the whole menu with the covered keyword's.  A click
           ;; on one closes the menu instead of reopening it.
           (separator-face '(shadow suderman/fixed-pitch-text))
           (separator (propertize " " 'face separator-face
                                  'mouse-face separator-face
                                  'keymap suderman/org-todo-menu-map))
           (menu (concat (mapconcat
                          (lambda (state)
                            (let ((face (or (org-get-todo-face state) 'org-todo)))
                              (propertize state
                                          'face face
                                          'mouse-face (suderman/org-todo-hover-face face)
                                          'keymap suderman/org-todo-menu-map
                                          'suderman/org-todo-state state)))
                          (suderman/org-todo-menu-states current)
                          separator)
                         separator
                         (propertize "NOTE"
                                     'face separator-face
                                     'mouse-face (suderman/org-todo-hover-face separator-face)
                                     'keymap suderman/org-todo-menu-map
                                     'suderman/org-todo-state "")
                         ;; One space keeps the covered title off NOTE.
                         (substring separator 0 1)))
           (end (match-end 2))
           (overlay (make-overlay start end))
           ;; Pixel x and glyph row; y varies with each glyph's height.
           (x-y (lambda (pos)
                  (when-let* ((posn (posn-at-point pos)))
                    (cons (car (posn-x-y posn)) (cdr (posn-actual-col-row posn))))))
           (row (cdr (funcall x-y start)))
           (menu-x (progn (overlay-put overlay 'display menu)
                          (car (funcall x-y end))))
           text-x-y)
      ;; Cover title text out to the menu's width, measured without it.
      (overlay-put overlay 'display nil)
      (while (and (setq text-x-y (funcall x-y end))
                  (eql (cdr text-x-y) row)
                  (< (car text-x-y) menu-x)
                  (< end (line-end-position)))
        (setq end (1+ end)))
      (when (and menu-x text-x-y (eql (cdr text-x-y) row) (> (car text-x-y) menu-x))
        (setq menu (concat menu (propertize " " 'display `(space :width (,(- (car text-x-y) menu-x)))
                                            'face separator-face
                                            'mouse-face separator-face
                                            'keymap suderman/org-todo-menu-map))))
      (move-overlay overlay start end)
      (overlay-put overlay 'display menu)
      (overlay-put overlay 'suderman/org-todo-state current)
      (setq suderman/org-todo-menu overlay)
      (add-hook 'pre-command-hook #'suderman/org-todo-menu-dismiss))))

(defvar suderman/org-mouse-todo-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'suderman/org-mouse-todo-menu)
    map))

(defun suderman/org-enable-mouse-todo-menu ()
  "Open the TODO state menu from TODO keywords in headlines on mouse-1."
  (font-lock-add-keywords
   nil
   `((,(concat org-outline-regexp-bol
              "\\(" org-todo-regexp "\\)\\(?:[ \t]\\|$\\)")
      1 `(face nil keymap ,suderman/org-mouse-todo-map
               mouse-face ,(suderman/org-todo-hover-face
                            (or (org-get-todo-face (match-string 1)) 'org-todo)))
      'prepend))
   t))

(add-hook 'org-mode-hook #'suderman/org-enable-mouse-todo-menu)

(defun suderman/org-open-below-heading ()
  "Open a line directly below the heading at point, showing its entry.
Planning lines or drawers can be added there by hand."
  (org-fold-show-entry)
  (end-of-line)
  (insert "\n"))

(defun suderman/org--at-link-p ()
  "Return non-nil when point is on an Org link, excluding trailing blanks."
  (when (derived-mode-p 'org-mode)
    (let ((ctx (ignore-errors (org-element-context))))
      (and (eq (car-safe ctx) 'link)
           (< (point) (- (org-element-property :end ctx)
                         (or (org-element-property :post-blank ctx) 0)))))))

(defun suderman/org--actionable-at-point-p ()
  "Return non-nil when point is on an Org link, timestamp, or footnote."
  (when (derived-mode-p 'org-mode)
    (let ((ctx (ignore-errors (org-element-context))))
      (and (memq (car-safe ctx)
                 '(link timestamp footnote-reference footnote-definition))
           (< (point) (- (org-element-property :end ctx)
                         (or (org-element-property :post-blank ctx) 0)))))))

(defun suderman/org-pick-todo ()
  "Choose a TODO state for the heading at point from a completion picker.
Uses the same states as the mouse TODO menu, with NOTE to clear the state.
Canceling or choosing the current state leaves the heading unchanged."
  (interactive)
  (when (save-excursion (org-back-to-heading t)
                        (looking-at org-complex-heading-regexp))
    (let* ((current (match-string-no-properties 2))
           (states (append (suderman/org-todo-menu-states current)
                           (list "NOTE")))
           (candidates
            (mapcar (lambda (state)
                      (propertize state 'face
                                  (if (equal state "NOTE")
                                      'shadow
                                    (or (org-get-todo-face state) 'org-todo))))
                    states))
           (table (lambda (string pred action)
                    (if (eq action 'metadata)
                        '(metadata (display-sort-function . identity))
                      (complete-with-action action candidates string pred))))
           (choice (substring-no-properties
                    (completing-read "TODO state: " table nil t)))
           (target (if (equal choice "NOTE") "" choice)))
      (unless (equal target (or current ""))
        (org-todo target)))))

(defun suderman/org--at-todo-keyword-p ()
  "Return non-nil when point is on a heading's TODO keyword."
  (and (derived-mode-p 'org-mode)
       (org-at-heading-p)
       (save-excursion
         (let ((pt (point)))
           (beginning-of-line)
           (and (looking-at org-complex-heading-regexp)
                (match-beginning 2)
                (<= (match-beginning 2) pt)
                (< pt (match-end 2)))))))

(defun suderman/org--at-tag-p ()
  "Return non-nil when point is on a heading's tag group."
  (and (derived-mode-p 'org-mode)
       (org-at-heading-p)
       (save-excursion
         (let ((pt (point)))
           (beginning-of-line)
           (and (looking-at org-complex-heading-regexp)
                (match-beginning 5)
                (<= (match-beginning 5) pt)
                (< pt (match-end 5)))))))

(defun suderman/org--at-checkbox-item-p ()
  "Return non-nil when point is inside a list item that has a checkbox."
  (and (derived-mode-p 'org-mode)
       (when-let* ((item (org-in-item-p)))
         (save-excursion
           (goto-char item)
           (org-at-item-checkbox-p)))))

(defun suderman/org-goto-body ()
  "Unfold the heading at point and move just after its planning and drawers.
Does not modify the buffer or enter Insert state."
  (interactive)
  (suderman/org-goto-adjacent-heading)
  (when (org-at-heading-p)
    (let ((heading (line-beginning-position))
          (subtree-end (save-excursion (org-end-of-subtree t t))))
      (suderman/org-show-children)
      (org-end-of-meta-data t)
      (cond
       ((and (>= (point) subtree-end) (not (eobp)))
        (let ((meta-end (save-excursion
                          (skip-chars-backward " \t\n")
                          (line-end-position))))
          (if (< (1+ meta-end) subtree-end)
              (goto-char (1+ meta-end))
            (goto-char heading))))
       ((invisible-p (point))
        (goto-char heading))))))

(defun suderman/org-open-below ()
  "Open a line below in Org, respecting headings, drawers, and lists.
On a heading, show its entry and children and open a line directly below
its planning lines and drawers (with a prefix argument, directly below the
heading itself).  On a list item, insert the next item.  Elsewhere open a
blank line below as `meow-open-below' does."
  (interactive)
  (suderman/org-goto-adjacent-heading)
  (cond
   ((org-at-heading-p)
    (if current-prefix-arg
        (suderman/org-open-below-heading)
      (suderman/org-show-children)
      (org-end-of-meta-data t)
      (skip-chars-backward " \t\n")
      (end-of-line)
      (insert "\n"))
    (when (bound-and-true-p meow-normal-mode)
      (suderman/meow-insert)))
   ((and (not current-prefix-arg)
         (org-at-item-p)
         (org-match-line org-list-full-item-re))
    (end-of-line)
    (org-insert-item (match-beginning 3))
    (when (bound-and-true-p meow-normal-mode)
      (suderman/meow-insert)))
   (t (call-interactively #'meow-open-below))))

(defun suderman/org-return ()
  "Open a link at point, or continue a heading/list item and enter Insert.
On an Org link without a prefix argument, follow the link and keep the
current Meow state.  Anywhere on a folded heading, or at the end of an
open one, show the subtree and open a line directly below its planning
lines and drawers.  Only an open heading splits at point.  With a prefix
argument, open a line directly below the heading instead.  Return on an
empty item removes it and ends the list.  Elsewhere a prefix argument
keeps Org's normal newline behavior."
  (interactive)
  (if (and (not current-prefix-arg) (suderman/org--at-link-p))
      (org-open-at-point)
    (suderman/org-goto-adjacent-heading)
    (cond
     ((and (org-at-heading-p)
           (or (eolp) (org-fold-folded-p (line-end-position) 'outline)))
      (cond
       (current-prefix-arg (suderman/org-open-below-heading))
       ;; Org's skip also passes blank lines; open directly below the metadata.
       (t (suderman/org-show-children)
          (org-end-of-meta-data t)
          (skip-chars-backward " \t\n")
          (end-of-line)
          (insert "\n"))))
     ((and (not current-prefix-arg) (eolp) (org-at-item-p)
           (org-match-line org-list-full-item-re))
      (if (= (point) (match-end 0))
          (progn
            (delete-region (line-beginning-position) (point))
            ;; Electric indentation would put point back inside the list.
            (insert "\n")
            (org-update-checkbox-count-maybe))
        (org-insert-item (match-beginning 3))))
     (t (call-interactively #'org-return)))
    (when (bound-and-true-p meow-normal-mode)
      (suderman/meow-insert))))

(defun suderman/org-meta-return ()
  "Insert a heading or list item using Org, then enter Insert from Normal.
On a heading with content, add the sibling after its subtree.  Org
would give the new heading the body instead."
  (interactive)
  (if (and (not current-prefix-arg) (suderman/org-heading-has-content-p))
      (org-insert-heading-respect-content)
    (call-interactively #'org-meta-return))
  (when (bound-and-true-p meow-normal-mode)
    (suderman/meow-insert)))

(defun suderman/org-insert-heading-after-subtree ()
  "Insert a heading after the subtree, then enter Insert from Normal.
On a heading, open a line directly below it instead."
  (interactive)
  (if (org-at-heading-p)
      (suderman/org-open-below-heading)
    (call-interactively #'org-insert-heading-respect-content))
  (when (bound-and-true-p meow-normal-mode)
    (suderman/meow-insert)))

(defun suderman/org-unfill-paragraph ()
  "Join the paragraph or list item at point onto one line.
With an active region, join each one in it.  Org prose keeps one line
per paragraph and lets the window wrap it.  Tables, drawers, planning,
and other blocks keep their lines; a source block fills by its language."
  (interactive)
  (when (and (use-region-p)
             (let ((end (region-end)))
               (save-excursion
                 (goto-char (region-beginning))
                 (or (org-in-src-block-p)
                     (re-search-forward "^[ \t]*#\\+begin_src" end t)))))
    (user-error "Region includes a source block, which Org would refill"))
  ;; Bind the local value, so source edit buffers keep their own width.
  (make-local-variable 'fill-column)
  (let ((fill-column most-positive-fixnum))
    (call-interactively #'fill-paragraph)))

(defun suderman/org-inhibit-electric-angle-pairing ()
  "Keep Org structure-template shortcuts from gaining a closing angle bracket."
  (let ((inhibit-predicate electric-pair-inhibit-predicate))
    (setq-local electric-pair-inhibit-predicate
                (lambda (char)
                  (or (eq char ?<)
                      (funcall inhibit-predicate char))))))

(add-hook 'org-mode-hook #'suderman/org-inhibit-electric-angle-pairing)

(defun suderman/org--archived-path-p (file)
  "Return non-nil when FILE is archived or trashed by name or directory.
A trash.org holds tasks deleted from June's desk until its nightly purge."
  (or (member (file-name-nondirectory file) '("archive.org" "trash.org"))
      (member "archive"
              (file-name-split
               (directory-file-name (file-name-directory file))))))

(defun suderman/org--direct-org-files (directory)
  "Return sorted active, non-hidden Org files directly inside DIRECTORY."
  (when (file-directory-p directory)
    (delq nil
          (mapcar (lambda (file)
                    (and (file-regular-p file)
                         (not (suderman/org--archived-path-p file))
                         file))
                  (directory-files directory t "\\`[^.].*\\.org\\'")))))

(defun suderman/org-project-agenda-files (directory)
  "Return sorted active Org files recursively under DIRECTORY.
Skip hidden files, hidden directories, and archives.  Do not follow
symlinks to directories."
  (when (file-directory-p directory)
    (sort
     (seq-filter
      (lambda (file)
        (and (file-regular-p file)
             (not (suderman/org--archived-path-p file))))
      (directory-files-recursively
       directory "\\`[^.].*\\.org\\'" nil
       (lambda (dir)
         (let ((name (file-name-nondirectory dir)))
           (not (or (string-prefix-p "." name)
                    (equal name "archive")))))))
     #'string<)))

(defconst suderman/org-context-directories '("areas" "finance" "health" "notes")
  "Directories below `org-directory' whose direct Org files take refiles.")

(defun suderman/org--direct-org-files-in (directories)
  "Return direct Org files of DIRECTORIES below `org-directory', in order."
  (mapcan (lambda (directory)
            (suderman/org--direct-org-files (expand-file-name directory org-directory)))
          directories))

(defun suderman/org-context-files ()
  "Return active Org files from area, finance, health, notes, and project contexts."
  (append
   (suderman/org--direct-org-files-in suderman/org-context-directories)
   (suderman/org-project-agenda-files (expand-file-name "projects" org-directory))))

(defun suderman/org--agenda-direct-files ()
  "Return non-recursive Agenda files under `org-directory'.
A folder's direct Org files are on the Agenda and its subfolders are not, so
generated mirrors below feeds/ stay off it."
  (append
   (seq-filter #'file-regular-p
               (mapcar (lambda (file) (expand-file-name file org-directory))
                       '("inbox.org" "todo.org")))
   (suderman/org--direct-org-files-in
    (append '("calendar" "feeds") suderman/org-context-directories))))

(defun suderman/org-agenda-files ()
  "Return the current Agenda file set, including active project subdirectories."
  (append
   (suderman/org--agenda-direct-files)
   (suderman/org-project-agenda-files (expand-file-name "projects" org-directory))))

(defvar suderman/org--default-agenda-files nil
  "Last list assigned to `org-agenda-files' by lazy discovery.")

(defvar suderman/org--bucket-cache nil
  "In-memory cache (TIME DIR BUCKETS) for per-bucket Agenda file scans.")

(defvar suderman/org--bucket-refresh-process nil
  "Running async `rg' process refreshing `suderman/org--bucket-cache', if any.")

(defvar suderman/org--file-buckets-cache nil
  "In-memory mtime cache of Org files to their Agenda bucket keywords.")

(defvar suderman/org-agenda-buckets-file
  (expand-file-name "org-agenda-buckets.eld" suderman/cache-dir)
  "Disk cache for per-bucket Org Agenda file membership.")

(defconst suderman/org--bucket-item-re
  "\\(^\\*+ \\(TODO\\|WORK\\|LOOK\\|EVAL\\|HOLD\\|AUTO\\) \\|<[0-9]\\{4\\}-[0-9][0-9]-[0-9][0-9]\\|\\(?:SCHEDULED\\|DEADLINE\\):\\|%%(\\)"
  "Regexp matching any Agenda-relevant TODO keyword, timestamp, or diary sexp.")

(defconst suderman/org--rg-bucket-re
  "(^\\*+ (TODO|WORK|LOOK|EVAL|HOLD|AUTO) |<[0-9]{4}-[0-9]{2}-[0-9]{2}|(SCHEDULED|DEADLINE):|%%\\()"
  "Ripgrep pattern matching any Agenda-relevant TODO, timestamp, or diary sexp.")

(defconst suderman/org--agenda-buckets
  '(dates work look hold auto todo)
  "Agenda file buckets classified by a single scan of `org-directory'.")

(defvar suderman/org--bucket-files-active nil
  "Non-nil inside bucketed Agenda views so an empty bucket stays empty.")

(defun suderman/org--ensure-agenda-files (&rest _)
  "Populate `org-agenda-files' lazily when first requested."
  (when (and (null org-agenda-files)
             (not suderman/org--bucket-files-active))
    (setq suderman/org--default-agenda-files (suderman/org-agenda-files)
          org-agenda-files suderman/org--default-agenda-files)))

(defun suderman/org--classify-match (match)
  "Map a matched token MATCH to its Agenda bucket symbol."
  (cond
   ((string-match-p "\\`\\*+ WORK " match) 'work)
   ((string-match-p "\\`\\*+ \\(?:LOOK\\|EVAL\\) " match) 'look)
   ((string-match-p "\\`\\*+ HOLD " match) 'hold)
   ((string-match-p "\\`\\*+ AUTO " match) 'auto)
   ((string-match-p "\\`\\*+ TODO " match) 'todo)
   (t 'dates)))

(defun suderman/org--rg-bucket-args (roots)
  "Return `rg' arguments to classify Agenda files under ROOTS."
  (append '("--color=never" "--no-ignore" "--no-heading" "-H" "-o"
            "--glob" "*.org"
            "--glob" "!archive.org"
            "--glob" "!trash.org"
            "--glob" "!**/archive/**")
          (list suderman/org--rg-bucket-re)
          roots))

(defun suderman/org--parse-rg-buckets (buffer)
  "Parse `rg' match lines in BUFFER into a bucket->files hash table."
  (let ((tbl (make-hash-table :test #'eq))
        (seen (make-hash-table :test #'equal)))
    (with-current-buffer buffer
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (buffer-substring-no-properties
                     (line-beginning-position)
                     (line-end-position))))
          (when (string-match "\\`\\(.*?\\.org\\):\\(.*\\)\\'" line)
            (let* ((file (match-string 1 line))
                   (match (match-string 2 line)))
              (unless (suderman/org--archived-path-p file)
                (let ((bucket (suderman/org--classify-match match)))
                  (unless (gethash (cons file 'all) seen)
                    (puthash (cons file 'all) t seen)
                    (push file (gethash 'all tbl)))
                  (unless (gethash (cons file bucket) seen)
                    (puthash (cons file bucket) t seen)
                    (push file (gethash bucket tbl))))))))
        (forward-line 1)))
    tbl))

(defun suderman/org--merge-dirty-buffers (table dir direct)
  "Add unsaved modified Org buffers under DIR/DIRECT into TABLE."
  (let ((projects-dir (expand-file-name "projects" dir)))
    (dolist (buf (buffer-list))
      (when-let* ((file (buffer-file-name buf))
                  ((buffer-modified-p buf))
                  ((string-suffix-p ".org" file))
                  ((not (suderman/org--archived-path-p file)))
                  (abs (expand-file-name file))
                  ((or (member abs direct)
                       (and (file-directory-p projects-dir)
                            (file-in-directory-p abs projects-dir)))))
        (cl-pushnew abs (gethash 'all table) :test #'equal)
        (dolist (b suderman/org--agenda-buckets)
          (cl-pushnew abs (gethash b table) :test #'equal))))))

(defun suderman/org--save-disk-buckets (dir table)
  "Persist bucket TABLE for DIR to `suderman/org-agenda-buckets-file'."
  (when (and (not noninteractive) suderman/org-agenda-buckets-file)
    (let (alist)
      (maphash (lambda (k v) (push (cons k v) alist)) table)
      (ignore-errors
        (make-directory (file-name-directory suderman/org-agenda-buckets-file) t)
        (with-temp-file suderman/org-agenda-buckets-file
          (prin1 (cons dir alist) (current-buffer)))))))

(defun suderman/org--load-disk-buckets (dir)
  "Load cached bucket hash table for DIR from disk, or return nil."
  (when (and (not noninteractive)
             suderman/org-agenda-buckets-file
             (file-readable-p suderman/org-agenda-buckets-file))
    (ignore-errors
      (with-temp-buffer
        (insert-file-contents suderman/org-agenda-buckets-file)
        (let ((data (read (current-buffer))))
          (when (and (consp data) (equal (car data) dir) (listp (cdr data)))
            (let ((table (make-hash-table :test #'eq)))
              (dolist (entry (cdr data))
                (puthash (car entry) (cdr entry) table))
              table)))))))

(defun suderman/org--finalize-bucket-table (table dir direct)
  "Sort TABLE, store it in `suderman/org--bucket-cache', and persist it."
  (suderman/org--merge-dirty-buffers table dir direct)
  (maphash (lambda (k v)
             (puthash k (sort (delete-dups v) #'string<) table))
           table)
  (setq suderman/org--bucket-cache (list (float-time) dir table))
  (suderman/org--save-disk-buckets dir table)
  table)

(defun suderman/org--refresh-buckets-async (dir)
  "Refresh `suderman/org--bucket-cache' for DIR asynchronously via `rg'."
  (when (and (not noninteractive)
             (not (process-live-p suderman/org--bucket-refresh-process)))
    (when-let* ((rg (executable-find "rg")))
      (let* ((org-directory dir)
             (direct (suderman/org--agenda-direct-files))
             (projects-dir (expand-file-name "projects" dir))
             (roots (append direct (and (file-directory-p projects-dir)
                                       (list projects-dir)))))
        (when roots
          (let ((buf (generate-new-buffer " *org-agenda-buckets-rg*")))
            (setq suderman/org--bucket-refresh-process
                  (make-process
                   :name "org-agenda-buckets-rg"
                   :buffer buf
                   :connection-type 'pipe
                   :noquery t
                   :command (cons rg (suderman/org--rg-bucket-args roots))
                   :sentinel
                   (lambda (proc _event)
                     (unless (process-live-p proc)
                       (when (eq proc suderman/org--bucket-refresh-process)
                         (setq suderman/org--bucket-refresh-process nil))
                       (unwind-protect
                           (when (memq (process-exit-status proc) '(0 1))
                             (let ((table (suderman/org--parse-rg-buckets buf)))
                               (suderman/org--finalize-bucket-table table dir direct)))
                         (when (buffer-live-p buf)
                           (kill-buffer buf)))))))))))))

(defun suderman/org--update-saved-file-buckets ()
  "Update `suderman/org--bucket-cache' for the just-saved Org buffer."
  (when (and suderman/org--bucket-cache
             buffer-file-name
             (derived-mode-p 'org-mode))
    (let* ((dir (nth 1 suderman/org--bucket-cache))
           (table (nth 2 suderman/org--bucket-cache))
           (abs (expand-file-name buffer-file-name)))
      (when (and (file-in-directory-p abs dir)
                 (not (suderman/org--archived-path-p abs)))
        (let (found)
          (save-excursion
            (save-restriction
              (widen)
              (goto-char (point-min))
              (while (re-search-forward suderman/org--bucket-item-re nil t)
                (cl-pushnew (suderman/org--classify-match
                             (match-string-no-properties 0))
                            found :test #'eq))))
          (dolist (b (cons 'all suderman/org--agenda-buckets))
            (let* ((want (if (eq b 'all) (and found t) (memq b found)))
                   (list (delete abs (copy-sequence (gethash b table)))))
              (when want
                (setq list (sort (cons abs list) #'string<)))
              (puthash b list table)))
          (suderman/org--save-disk-buckets dir table))))))

(add-hook 'after-save-hook #'suderman/org--update-saved-file-buckets)

(defun suderman/org--scan-file-buckets-lisp (files)
  "Classify FILES into Agenda buckets using an mtime-cached Lisp scan."
  (unless (hash-table-p suderman/org--file-buckets-cache)
    (setq suderman/org--file-buckets-cache (make-hash-table :test #'equal)))
  (let ((table (make-hash-table :test #'eq)))
    (dolist (file files)
      (when-let* ((attrs (file-attributes file)))
        (let* ((sig (cons (file-attribute-modification-time attrs)
                          (file-attribute-size attrs)))
               (cached (gethash file suderman/org--file-buckets-cache))
               (buckets
                (if (and cached (equal (car cached) sig))
                    (cdr cached)
                  (let (found)
                    (with-temp-buffer
                      (insert-file-contents file)
                      (while (re-search-forward suderman/org--bucket-item-re nil t)
                        (let ((b (suderman/org--classify-match
                                  (match-string-no-properties 0))))
                          (cl-pushnew b found :test #'eq))))
                    (puthash file (cons sig found) suderman/org--file-buckets-cache)
                    found))))
          (when buckets
            (push file (gethash 'all table))
            (dolist (b buckets)
              (push file (gethash b table)))))))
    table))

(defun suderman/org--scan-agenda-buckets (&optional force-sync)
  "Scan active Agenda roots and return a bucket->files hash table.
Uses one `rg' call when installed, otherwise an mtime-cached Lisp scan.
Persists the bucket index to disk so Android cold opens avoid blocking on
FUSE directory walks, refreshing asynchronously in the background."
  (let* ((dir (expand-file-name org-directory))
         (ttl (if (eq system-type 'android) 300.0 10.0))
         (now (float-time)))
    (cond
     ((and (not force-sync)
           suderman/org--bucket-cache
           (equal (nth 1 suderman/org--bucket-cache) dir)
           (< (- now (nth 0 suderman/org--bucket-cache)) ttl))
      (let ((table (nth 2 suderman/org--bucket-cache)))
        (suderman/org--merge-dirty-buffers table dir (suderman/org--agenda-direct-files))
        table))
     ((when-let* (((not force-sync))
                  (disk (suderman/org--load-disk-buckets dir)))
        (suderman/org--merge-dirty-buffers disk dir (suderman/org--agenda-direct-files))
        (setq suderman/org--bucket-cache (list (float-time) dir disk))
        (suderman/org--refresh-buckets-async dir)
        disk))
     (t
      (let* ((direct (suderman/org--agenda-direct-files))
             (projects-dir (expand-file-name "projects" dir))
             (rg (executable-find "rg"))
             (roots (append direct (and (file-directory-p projects-dir)
                                       (list projects-dir))))
             (table
              (cond
               ((null roots) (make-hash-table :test #'eq))
               (rg
                (with-temp-buffer
                  (let ((status (apply #'call-process rg nil t nil
                                       (suderman/org--rg-bucket-args roots))))
                    (if (memq status '(0 1))
                        (suderman/org--parse-rg-buckets (current-buffer))
                      (suderman/org--scan-file-buckets-lisp
                       (append direct (suderman/org-project-agenda-files projects-dir)))))))
               (t
                (suderman/org--scan-file-buckets-lisp
                 (append direct (suderman/org-project-agenda-files projects-dir)))))))
        (suderman/org--finalize-bucket-table table dir direct))))))

(defun suderman/org-agenda-files-for (buckets)
  "Return active Agenda files matching BUCKETS (a symbol or list of symbols).
BUCKETS may be `all' or any subset of `suderman/org--agenda-buckets'.
When `org-agenda-files' is dynamically overridden by a caller outside the
`projects/' tree, return it unchanged."
  (let ((projects-dir (file-name-as-directory
                       (expand-file-name "projects" org-directory))))
    (if (and (boundp 'org-agenda-files)
             (listp org-agenda-files)
             org-agenda-files
             (not (eq org-agenda-files suderman/org--default-agenda-files))
             (not (cl-some (lambda (f)
                             (string-prefix-p projects-dir (expand-file-name f)))
                           org-agenda-files)))
        org-agenda-files
      (let ((table (suderman/org--scan-agenda-buckets)))
        (if (listp buckets)
            (sort (delete-dups
                   (cl-mapcan (lambda (b) (copy-sequence (gethash b table)))
                              buckets))
                  #'string<)
          (copy-sequence (gethash buckets table)))))))

(defun suderman/org-agenda-active-files (&optional files)
  "Return FILES (default `org-agenda-files') with inactive files pruned.
Explicit caller-supplied lists without projects/ entries pass through unchanged."
  (if (null files)
      (suderman/org-agenda-files-for 'all)
    (let* ((projects-dir (file-name-as-directory
                          (expand-file-name "projects" org-directory)))
           (other nil)
           (has-project nil))
      (dolist (file files)
        (if (string-prefix-p projects-dir (expand-file-name file))
            (setq has-project t)
          (push file other)))
      (if (not has-project)
          files
        (let* ((active (gethash 'all (suderman/org--scan-agenda-buckets)))
               (project-files (seq-filter (lambda (f)
                                            (string-prefix-p projects-dir
                                                             (expand-file-name f)))
                                          active)))
          (delete-dups (append (nreverse other) project-files)))))))

(defconst suderman/org--ui-hooks
  '(org-superstar-mode
    org-phscroll-mode
    suderman/org-enable-fold-taps
    suderman/org-enable-heading-gaps
    suderman/org-enable-fold-arrows
    suderman/org-enable-final-line-reveal
    suderman/org-enable-mouse-todo-menu
    suderman/org-enable-mixed-pitch
    suderman/org-enable-drawer-blocks
    suderman/org-enable-tag-face)
  "Display-only `org-mode-hook' functions deferred for background Agenda opens.")

(defvar-local suderman/org--deferred-ui nil
  "Non-nil when this Org buffer was opened in the background by Agenda.")

(defun suderman/org--mark-deferred-ui ()
  "Mark a newly opened background Agenda buffer for deferred UI setup."
  (setq suderman/org--deferred-ui t))

(defun suderman/org--finish-deferred-ui (&optional frame)
  "Run deferred Org display hooks once a background Agenda buffer is shown."
  (dolist (win (window-list frame 'no-mini))
    (let ((buf (window-buffer win)))
      (when (buffer-local-value 'suderman/org--deferred-ui buf)
        (with-current-buffer buf
          (setq suderman/org--deferred-ui nil)
          (dolist (fn suderman/org--ui-hooks)
            (when (fboundp fn)
              (funcall fn)))
          (when (and (bound-and-true-p org-startup-indented)
                     (not (bound-and-true-p org-indent-mode))
                     (fboundp 'org-indent-mode))
            (org-indent-mode 1))
          (when (fboundp 'vc-refresh-state)
            (vc-refresh-state))
          (when (fboundp 'font-lock-flush)
            (font-lock-flush)))))))

(defun suderman/org-agenda-fast-prepare (original files)
  "Open background Agenda buffers without VC, modeline, or display-only hooks."
  (let ((vc-handled-backends nil)
        (org-element-cache-persistent nil)
        (find-file-hook
         (cl-remove-if
          (lambda (fn)
            (memq fn '(vc-refresh-state
                       doom-modeline-update-persp-name
                       doom-modeline-update-vcs
                       doom-modeline-update-buffer-file-name
                       doom-modeline-update-buffer-file-icon
                       doom-modeline-update-env)))
          find-file-hook))
        (org-mode-hook
         (cons #'suderman/org--mark-deferred-ui
               (cl-remove-if
                (lambda (fn) (memq fn suderman/org--ui-hooks))
                org-mode-hook))))
    (funcall original files)))

(defun suderman/org-closed-files (days)
  "Return Agenda files plus archives written in the last DAYS days.
A task closed in that window reached its archive afterwards, so an older
archive cannot hold one."
  (let ((cutoff (time-subtract nil (days-to-time days)))
        (root (file-name-as-directory org-directory))
        dirs archives)
    (dolist (file (org-agenda-files))
      (let ((dir (file-name-directory file)))
        (while (and dir (file-in-directory-p dir root) (not (member dir dirs)))
          (push dir dirs)
          (setq dir (and (not (equal dir root))
                         (file-name-directory (directory-file-name dir)))))))
    (dolist (dir dirs)
      (let ((file (expand-file-name "archive.org" dir))
            (subdir (expand-file-name "archive" dir)))
        (when (file-regular-p file) (push file archives))
        (when (file-directory-p subdir)
          (setq archives (append (directory-files-recursively subdir "\\.org\\'")
                                 archives)))))
    (append (org-agenda-files)
            (seq-filter (lambda (file)
                          (and (not (string-search ".sync-conflict-" file))
                               (time-less-p cutoff (file-attribute-modification-time
                                                    (file-attributes file)))))
                        archives))))

(defun suderman/org-closed-category ()
  "Return the category an archived entry had before it was archived."
  (concat (or (org-entry-get nil "ARCHIVE_CATEGORY") (org-get-category)) ":"))

(defun suderman/org-agenda-refresh (&optional all)
  "Rediscover Agenda files and rebuild the current view, or ALL views.
On Android, refresh the file index asynchronously unless called with a
prefix argument, so `r' does not stall on FUSE directory walks."
  (interactive "P")
  (if (and (eq system-type 'android) (not all) suderman/org--bucket-cache)
      (suderman/org--refresh-buckets-async (expand-file-name org-directory))
    (suderman/org--scan-agenda-buckets t))
  (when (eq org-agenda-files suderman/org--default-agenda-files)
    (setq suderman/org--default-agenda-files nil
          org-agenda-files nil))
  (when (fboundp 'org-refile-cache-clear)
    (org-refile-cache-clear))
  (org-agenda-redo all))

(defun suderman/org-agenda-refresh-all (&optional exhaustive)
  "Rediscover files and rebuild all views, or all buffers with EXHAUSTIVE.
On Android, refresh the file index asynchronously unless EXHAUSTIVE is set."
  (interactive "P")
  (if (and (eq system-type 'android) (not exhaustive) suderman/org--bucket-cache)
      (suderman/org--refresh-buckets-async (expand-file-name org-directory))
    (suderman/org--scan-agenda-buckets t))
  (when (eq org-agenda-files suderman/org--default-agenda-files)
    (setq suderman/org--default-agenda-files nil
          org-agenda-files nil))
  (when (fboundp 'org-refile-cache-clear)
    (org-refile-cache-clear))
  (org-agenda-redo-all exhaustive))

(defun suderman/org-refile-files ()
  "Return valid refile destinations, including the current Org file."
  (let* ((current (and buffer-file-name (expand-file-name buffer-file-name)))
         (inbox (expand-file-name "inbox.org" org-directory))
         (calendar (expand-file-name "calendar" org-directory))
         (feeds (expand-file-name "feeds" org-directory)))
    (delete-dups
     (append
      (and current
           (not (equal current inbox))
           (not (file-in-directory-p current calendar))
           ;; Generated feeds are rewritten wholesale.
           (not (file-in-directory-p current feeds))
           (not (suderman/org--archived-path-p current))
           (list current))
      (mapcar (lambda (file) (expand-file-name file org-directory))
              '("todo.org"))
      (suderman/org-context-files)))))

(defun suderman/org--call-contextually
    (org-command &optional agenda-command fallback-command)
  "Call the command appropriate for the current Org context."
  (cond
   ((derived-mode-p 'org-agenda-mode)
    (if agenda-command
        (call-interactively agenda-command)
      (user-error "This command requires an Org buffer")))
   ((derived-mode-p 'org-mode)
    (call-interactively org-command))
   (fallback-command
    (call-interactively fallback-command))
   (t
    (user-error "This command requires an Org buffer"))))

(defun suderman/org--archive-task (&optional agenda-buffer)
  "Archive the current subtree, updating AGENDA-BUFFER if given."
  (interactive)
  (org-with-wide-buffer
    (org-back-to-heading t)
    (when agenda-buffer
      (let ((org-agenda-buffer-name agenda-buffer))
        (org-remove-subtree-entries-from-agenda)))
    ;; Archive one subtree, even when a region spans other headings.
    (let ((org-loop-over-headlines-in-active-region nil))
      (org-archive-subtree))))

(defun suderman/org--agenda-archive-task ()
  "Archive the current Agenda entry's subtree."
  (interactive)
  (let ((marker (or (org-get-at-bol 'org-hd-marker)
                    (org-get-at-bol 'org-marker)))
        (agenda-buffer (buffer-name))
        (org-archive-from-agenda t))
    (unless (and (markerp marker) (marker-buffer marker))
      (user-error "No Org entry at point"))
    (org-with-remote-undo (marker-buffer marker)
      (org-with-point-at marker
        (suderman/org--archive-task agenda-buffer)))))

(defun suderman/org-archive ()
  "Archive a subtree in Org or Agenda, or selected files in Dired."
  (interactive)
  (if (derived-mode-p 'dired-mode)
      (call-interactively #'suderman/dired-archive)
    (suderman/org--call-contextually
     #'suderman/org--archive-task #'suderman/org--agenda-archive-task)))

(defun suderman/org--closed-days-ago (days)
  "Return non-nil when the heading at point was closed at least DAYS ago.
Headings without a CLOSED timestamp never qualify."
  (let ((closed (org-entry-get nil "CLOSED")))
    (and closed
         (>= (float-time (time-subtract nil (org-time-string-to-time closed)))
             (* days 86400)))))

(defun suderman/org-archive-done (&optional no-confirm min-days dry-run)
  "Archive completed headings in this buffer, keeping unfinished descendants.
Ask for confirmation in Emacs, unless given a prefix argument or NO-CONFIRM.
Batch calls do not prompt.  Save changed files before returning.
With MIN-DAYS, archive only headings closed at least that many days ago; a
more recent completed heading keeps its whole subtree.  With DRY-RUN, print
the headings that would be archived and return their count."
  (interactive "P")
  (unless (derived-mode-p 'org-mode)
    (user-error "This command requires an Org buffer"))
  (unless buffer-file-name
    (user-error "Save this Org buffer before archiving"))
  (org-with-wide-buffer
    (let (headings)
      (unwind-protect
          (progn
            (org-map-entries
             (lambda ()
               (let ((parent (point)))
                 (when (and (member (org-get-todo-state) org-done-keywords)
                            (not (memq t
                                       (org-map-entries
                                        (lambda ()
                                          (and (> (point) parent)
                                               (member (org-get-todo-state)
                                                       org-not-done-keywords)
                                               t))
                                        nil 'tree))))
                   (when (or (null min-days)
                             (suderman/org--closed-days-ago min-days))
                     (push (point-marker) headings))
                   (setq org-map-continue-from
                         (save-excursion (org-end-of-subtree t t))))))
             nil nil 'archive 'comment)
            (setq headings (nreverse headings))
            (when dry-run
              (dolist (heading headings)
                (goto-char heading)
                (princ (format "%s: %s\n" (abbreviate-file-name buffer-file-name)
                               (org-get-heading t t t t)))))
            (let ((count (length headings))
                  (archive-p (and headings (not dry-run)
                                  (or no-confirm noninteractive
                                      (yes-or-no-p
                                       (format "Archive %d completed Org headings? "
                                               (length headings)))))))
              (when archive-p
                (let ((org-archive-subtree-save-file-p t)
                      (org-loop-over-headlines-in-active-region nil))
                  (dolist (heading headings)
                    (goto-char heading)
                    (org-archive-subtree))
                  (save-buffer))
                (suderman/org-refresh-agenda-after-revert)
                (message "Archived %d completed Org headings" count))
              (unless headings
                (when (called-interactively-p 'interactive)
                  (message "No completed Org headings to archive")))
              (cond (archive-p count)
                    (dry-run count)
                    (t 0))))
        (dolist (heading headings)
          (set-marker heading nil))))))

(defun suderman/org-archive-old-done (days &optional dry-run)
  "Archive headings closed at least DAYS ago in every Agenda file.
With DRY-RUN, only print what would be archived.  Meant for batch runs, such
as the nightly archive timer; return the number of headings."
  (let ((total 0))
    (dolist (file (org-agenda-files))
      (with-current-buffer (find-file-noselect file)
        (setq total (+ total (suderman/org-archive-done t days dry-run)))))
    (princ (format "%s %d completed Org headings closed %d+ days ago\n"
                   (if dry-run "Would archive" "Archived") total days))
    total))

(defun suderman/org-agenda-dirvish ()
  "Open Dirvish at the file for the selected Agenda entry."
  (interactive)
  (let* ((marker (or (org-get-at-bol 'org-marker)
                     (org-get-at-bol 'org-hd-marker)))
         (file (and (markerp marker)
                    (buffer-live-p (marker-buffer marker))
                    (buffer-file-name (marker-buffer marker)))))
    (suderman/dirvish (or file org-directory))))

(defun suderman/org--attach-dir ()
  "Return the current Org heading or file's attachment directory, creating it.
Works from an Org buffer or on an entry in Org Agenda."
  (require 'org-attach)
  (with-current-buffer (window-buffer (selected-window))
    (cond
     ((derived-mode-p 'org-mode)
      (or (org-attach-dir t)
          (user-error "Could not determine attachment directory")))
     ((derived-mode-p 'org-agenda-mode)
      (let ((marker (or (org-get-at-bol 'org-marker)
                        (org-get-at-bol 'org-hd-marker))))
        (unless (and (markerp marker) (buffer-live-p (marker-buffer marker)))
          (user-error "No Org entry on this line"))
        (org-with-point-at marker
          (or (org-attach-dir t)
              (user-error "Could not determine attachment directory")))))
     (t (user-error "Not in an Org buffer or Agenda entry")))))

(defun suderman/org-attach-dirvish ()
  "Open the current Org heading or file's attachment directory in Dirvish."
  (interactive)
  (suderman/dirvish (suderman/org--attach-dir)))

(defun suderman/org-attach-file-manager ()
  "Open the current Org heading or file's attachment directory externally."
  (interactive)
  (suderman/open-directory-externally (suderman/org--attach-dir)))

(defun suderman/org-dashboard ()
  "Open the custom Org Agenda dashboard."
  (interactive)
  (org-agenda nil "d"))

(defun suderman/org-daily ()
  "Show today's calendar and tasks in progress."
  (interactive)
  (org-agenda nil "D"))

(defun suderman/org-closed ()
  "Show tasks closed this week, archived ones included."
  (interactive)
  (org-agenda nil "c"))

(defun suderman/org-inbox ()
  "Open the Inbox for processing tasks, notes, and ideas."
  (interactive)
  (find-file (expand-file-name "inbox.org" org-directory)))

(defun suderman/org-agenda-goto-other-window (original &rest args)
  "Keep Agenda visible when ORIGINAL displays an entry with ARGS."
  ;; Follow and preview must not fall back to replacing the Agenda pane.
  (let ((display-buffer-overriding-action '(nil (inhibit-same-window . t))))
    (apply original args)))

(defun suderman/org-agenda-setup ()
  "Keep Meow off locally while retaining direct keypad access."
  (suderman/meow-off))

(defun suderman/org-deadline ()
  "Set an Org item's deadline, or open the TODO list."
  (interactive)
  (suderman/org--call-contextually
   #'org-deadline #'org-agenda-deadline #'org-todo-list))

(defun suderman/org-export ()
  "Export the current Org buffer or Agenda view."
  (interactive)
  (suderman/org--call-contextually
   #'org-export-dispatch #'org-agenda-write))

(defun suderman/org-heading ()
  "Jump to an Org heading in the current buffer or agenda files."
  (interactive)
  (suderman/org--call-contextually
   #'consult-org-heading #'consult-org-agenda #'consult-org-agenda))

(defun suderman/org-insert-link ()
  "Insert a link in an Org buffer."
  (interactive)
  (suderman/org--call-contextually #'org-insert-link))

(defun suderman/org-collapse-all ()
  "Collapse all headings, keeping a lone top-level heading open as a title."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "This command requires an Org buffer"))
  (org-overview)
  (let ((top (org-map-entries #'point "LEVEL=1")))
    (when (length= top 1)
      (save-excursion
        (goto-char (car top))
        (org-fold-show-entry)
        (org-fold-show-children)))))

(defun suderman/org-refile ()
  "Refile an Org item, or open the TODO list."
  (interactive)
  (suderman/org--call-contextually
   #'org-refile #'org-agenda-refile #'org-todo-list))

(defvar suderman/org-asana-project-history nil
  "Project files chosen by `suderman/org-asana-track'.")

(defun suderman/org--asana-entry ()
  "Return (GID TITLE) for the Asana heading at point or Agenda line."
  (let ((marker (and (derived-mode-p 'org-agenda-mode)
                     (or (org-get-at-bol 'org-hd-marker)
                         (user-error "No Org entry on this line")))))
    (org-with-point-at (or marker (point))
      (org-back-to-heading t)
      (let ((gid (or (org-entry-get nil "ASANA_ID")
                     (user-error "Not a feeds/asana.org task")))
            (title (org-get-heading t t t t))
            (project (save-excursion
                       (and (re-search-forward
                             "^Project: \\(.+\\)$"
                             (save-excursion (outline-next-heading) (point)) t)
                            (match-string-no-properties 1)))))
        (when (and project (string-prefix-p (concat project " > ") title))
          (setq title (substring title (+ (length project) 3))))
        (list gid title)))))

(defun suderman/org-asana-track ()
  "Open the project heading that tracks the Asana task at point.
Create a heading without a TODO keyword in a chosen project file when none
links to the task yet, so the Agenda lists the Asana task once."
  (interactive)
  (pcase-let* ((`(,gid ,title) (suderman/org--asana-entry))
               (link (format "[[id:asana-%s]" gid))
               (root (expand-file-name "projects" org-directory))
               ;; Project files sit at PROJECT/PROJECT.org; owner files sit
               ;; directly in projects/.
               (projects (seq-filter
                          (lambda (file)
                            (let ((parts (file-name-split
                                          (file-relative-name file root))))
                              (and (= 2 (length parts))
                                   (equal (nth 1 parts)
                                          (concat (nth 0 parts) ".org")))))
                          (suderman/org-project-agenda-files root)))
               (existing (seq-find
                          (lambda (file)
                            (if-let* ((buffer (find-buffer-visiting file)))
                                (with-current-buffer buffer
                                  (org-with-wide-buffer
                                   (goto-char (point-min))
                                   (search-forward link nil t)))
                              (with-temp-buffer
                                (insert-file-contents file)
                                (search-forward link nil t))))
                          projects)))
    (if existing
        (progn
          (pop-to-buffer-same-window (find-file-noselect existing))
          (widen)
          (goto-char (point-min))
          (search-forward link)
          (org-back-to-heading t))
      (let* ((names (mapcar (lambda (file)
                              (cons (file-name-directory
                                     (file-relative-name file root))
                                    file))
                            projects))
             (file (cdr (assoc (completing-read
                                (format "Track \"%s\" in project: " title)
                                names nil t nil
                                'suderman/org-asana-project-history)
                               names))))
        (pop-to-buffer-same-window (find-file-noselect file))
        (widen)
        (goto-char (point-min))
        (if (re-search-forward org-outline-regexp-bol nil t)
            (goto-char (match-beginning 0))
          (goto-char (point-max))
          (unless (bolp) (insert "\n"))
          (unless (or (bobp) (looking-back "\n\n" nil)) (insert "\n")))
        (save-excursion
          (insert (format "* %s :asana:\n%s[Asana task]]\n\n" title link)))))))

(defun suderman/org-asana-delegate ()
  "Add an agent step under the project heading for the Asana task at point.
The step starts as TODO so org-dispatch cannot launch it while its
instructions are being written; set AUTO when they are ready."
  (interactive)
  (suderman/org-asana-track)
  (let ((title (org-get-heading t t t t)))
    (org-end-of-subtree t t)
    (unless (bolp) (insert "\n"))
    (unless (looking-back "\n\n" nil) (insert "\n"))
    (insert (format "** TODO %s :kit:\n" title))
    (save-excursion (insert "\n\n"))))

(defun suderman/org-schedule ()
  "Schedule an Org item, or open the TODO list."
  (interactive)
  (suderman/org--call-contextually
   #'org-schedule #'org-agenda-schedule #'org-todo-list))

(defun suderman/org-todo (&optional state)
  "Change an Org item's TODO state, or set it directly to STATE.
Without STATE, open the TODO list outside Org or Agenda."
  (interactive)
  (if state
      (suderman/org--call-contextually
       (lambda () (interactive) (org-todo state))
       (lambda () (interactive) (org-agenda-todo state)))
    (suderman/org--call-contextually
     #'org-todo #'org-agenda-todo #'org-todo-list)))

(defun suderman/org--goto-task (&optional create)
  "Move to the nearest heading at or above point with a TODO state.
With CREATE and no such heading, move to the heading at point instead.
Return non-nil when there is a heading; otherwise leave point alone."
  (when-let* ((task (save-excursion
                      (unless (org-before-first-heading-p)
                        (org-back-to-heading t)
                        (let ((start (point)))
                          (while (and (not (org-get-todo-state))
                                      (org-up-heading-safe)))
                          (cond ((org-get-todo-state) (point))
                                (create start)))))))
    (goto-char task)))

(defun suderman/org--new-task-line-p ()
  "Return non-nil where a new top-level task should be typed.
That is the empty line after the final newline, or a blank line before
the first heading."
  (or (and (eobp) (bolp))
      (and (org-before-first-heading-p)
           (save-excursion
             (beginning-of-line)
             (looking-at-p "[ \t]*$")))))

(defun suderman/org-todo-task (state &optional fold create)
  "Change the enclosing task heading to STATE, folding it when FOLD.
The task is the heading at point or its nearest ancestor that already
has a state.  Without one, do nothing, or with CREATE make the heading
at point the task.  With CREATE on a line from
`suderman/org--new-task-line-p', start a new STATE heading there in
Insert.  Agenda entries change directly."
  (suderman/org--call-contextually
   (lambda ()
     (interactive)
     (cond
      ((and create (suderman/org--new-task-line-p))
       (delete-region (line-beginning-position) (line-end-position))
       (insert "* " state " ")
       ;; The line after the final newline is not real until it ends in one.
       (when (eobp)
         (save-excursion (insert "\n")))
       (when (bound-and-true-p meow-normal-mode)
         (suderman/meow-insert)))
      (fold
       (when (suderman/org--goto-task create)
         (org-todo state)
         (org-fold-hide-subtree)))
      (t
       (save-excursion
         (when (suderman/org--goto-task create)
           (org-todo state))))))
   (lambda () (interactive) (org-agenda-todo state))))

(defun suderman/org-goto-task ()
  "Move to the heading at point, or its nearest ancestor, that has a state."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "This command requires an Org buffer"))
  (suderman/org--goto-task))

(defun suderman/org-fold-task ()
  "Fold the heading at point, or its nearest ancestor, that has a state."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "This command requires an Org buffer"))
  (when (suderman/org--goto-task)
    (org-fold-hide-subtree)))

(defun suderman/org-todo-todo ()
  "Set the enclosing Org task, or else the heading at point, to TODO.
In Agenda, set the entry at point."
  (interactive)
  (suderman/org-todo-task "TODO" nil t))

(defun suderman/org-todo-work ()
  "Set the enclosing Org task or Agenda entry to WORK."
  (interactive)
  (suderman/org-todo-task "WORK"))

(defun suderman/org-todo-look ()
  "Set the enclosing Org task or Agenda entry to LOOK."
  (interactive)
  (suderman/org-todo-task "LOOK"))

(defun suderman/org-todo-hold ()
  "Set the enclosing Org task or Agenda entry to HOLD."
  (interactive)
  (suderman/org-todo-task "HOLD"))

(defun suderman/org-todo-auto ()
  "Set the enclosing Org task, or else the heading at point, to AUTO.
In Agenda, set the entry at point.  org-dispatch runs AUTO tasks."
  (interactive)
  (suderman/org-todo-task "AUTO" nil t))

(defvar suderman/org-dispatch-hosts '(("bot" . ?b) ("kit" . ?k) ("cog" . ?c) ("lux" . ?l))
  "Host tags org-dispatch recognizes, with their fast-selection keys.
Keep the names in step with the dispatcher's `org-dispatch-hosts'.")

(defun suderman/org-auto-setup ()
  "Offer a dispatch host and a schedule when a heading enters AUTO.
Hosts resolve as org-dispatch does: local tags, then #+FILETAGS, never
parent headings.  Only user commands prompt; Lisp, timers, emacsclient
and batch state changes pass through untouched."
  (when (and (equal org-state "AUTO") this-command (not noninteractive))
    (condition-case nil
        (let* ((hosts (mapcar #'car suderman/org-dispatch-hosts))
               (local (org-get-tags nil t))
               (found (or (seq-intersection local hosts)
                          (seq-intersection org-file-tags hosts))))
          (unless (= (length found) 1)
            (let* ((prompt (concat "AUTO host: "
                                   (mapconcat (lambda (h)
                                                (format "[%c]%s" (cdr h) (substring (car h) 1)))
                                              suderman/org-dispatch-hosts " ")
                                   " [RET] skip: "))
                   (key (read-char-choice
                         prompt (cons ?\r (mapcar #'cdr suderman/org-dispatch-hosts))))
                   (host (car (rassq key suderman/org-dispatch-hosts))))
              (when host
                (org-set-tags (append (seq-difference local hosts) (list host))))))
          (unless (org-entry-get nil "SCHEDULED")
            (when (eq (read-char-choice
                       "AUTO schedule: [RET] next dispatch, [s] schedule: " '(?\r ?s))
                      ?s)
              (org-schedule nil))))
      ;; Let org-todo finish, so an Agenda line still refreshes.
      (quit (message "AUTO setup quit")))))

(add-hook 'org-after-todo-state-change-hook #'suderman/org-auto-setup)

(defun suderman/org-todo-done ()
  "Set the enclosing Org task or Agenda entry to DONE and fold it."
  (interactive)
  (suderman/org-todo-task "DONE" t))

(defun suderman/org-delete-subtree ()
  "Discard the current Org subtree, keeping it in the kill ring."
  (interactive)
  (suderman/org--call-contextually
   (lambda ()
     (interactive)
     (org-with-wide-buffer
       (org-back-to-heading t)
       (org-cut-subtree)))))

(defun suderman/org-toggle-checkbox ()
  "Toggle a checkbox in an Org buffer, adding one where it is missing.
A list item without a box gains one, and any other line becomes a
checkbox item; on a blank line, enter Insert from Normal.  A prefix
argument, active region, or heading uses Org's toggle unchanged."
  (interactive)
  (if (or current-prefix-arg (use-region-p)
          (not (derived-mode-p 'org-mode)) (org-at-heading-p))
      (suderman/org--call-contextually #'org-toggle-checkbox)
    ;; A blank line inside a list still belongs to the item above it.
    (let ((item (and (not (org-match-line "[ \t]*$")) (org-in-item-p))))
      (if item
          (save-excursion
            (goto-char item)
            (org-toggle-checkbox (unless (org-at-item-checkbox-p) '(4))))
        (back-to-indentation)
        (insert "- [ ] ")
        (org-update-checkbox-count-maybe)
        (when (and (eolp) (bound-and-true-p meow-normal-mode))
          (suderman/meow-insert))))))

(defun suderman/org-goto-adjacent-heading ()
  "Move to the visible heading when point borders its folded subtree."
  (when (and (not (org-invisible-p))
             (or (and (eolp)
                      (not (bobp))
                      (org-fold-folded-p (1- (point)) 'outline))
                 (save-excursion
                   (beginning-of-line)
                   (and (not (bobp))
                        (looking-at-p "[ \t]*$")
                        ;; The final newline stays visible; test the one before.
                        (org-fold-folded-p
                         (max (point-min) (- (point) (if (eobp) 2 1)))
                         'outline)))))
    ;; At EOF the visible newline can belong to a hidden, nonblank body line.
    ;; Skip hidden child headings to find the visible parent.
    (org-back-to-heading)))

(defun suderman/org-fold-keep-final-newline (args)
  "Leave the buffer's final newline outside a fold described by ARGS.
Otherwise a folded last subtree hides the empty line below it."
  (pcase-let ((`(,from ,to ,flag . ,rest) args))
    (if (and flag
             (> to (1+ from))
             (= to (save-restriction (widen) (point-max)))
             (eq (char-before to) ?\n))
        `(,from ,(1- to) ,flag . ,rest)
      args)))

(defun suderman/org-keep-planning-folded (add &rest args)
  "Call ADD with ARGS, keeping new planning text hidden under a folded heading.
Org inserts CLOSED, SCHEDULED, and DEADLINE where the heading's fold
starts, so the line would show.  An empty heading counts as folded."
  (let ((folded (save-excursion
                  (org-back-to-heading t)
                  (or (org-fold-folded-p (line-end-position) 'outline)
                      (not (suderman/org-heading-has-content-p))))))
    (prog1 (apply add args)
      (when folded
        (save-excursion
          (org-back-to-heading t)
          (org-fold-hide-entry))))))

;; Org 9.8 counts an active timestamp with a repeater anywhere in an entry
;; as its repeater, property values and drawer notes included.  June and her
;; workers quote dates there, so marking a one-off task DONE made it repeat
;; and advanced the quote a year each time.  While Org looks for a repeater,
;; a timestamp in a drawer is not one; planning lines and body text still
;; are.  June's org-dispatch.el applies the same rule to her own edits.
(defvar suderman/org--finding-repeater nil
  "Non-nil while Org looks for the repeater of the entry at point.")

(defun suderman/org-find-repeater (find &rest args)
  "Call FIND with ARGS, so that timestamps in drawers are not a repeater."
  (let ((suderman/org--finding-repeater t))
    (apply find args)))

(defun suderman/org-repeater-timestamp-p (at &optional extended)
  "Call AT with EXTENDED, but answer nil in a drawer while finding a repeater."
  (let ((found (funcall at extended)))
    (if (and found suderman/org--finding-repeater (eq extended 'agenda)
             (save-match-data
               (org-element-lineage (org-element-at-point)
                                    '(drawer property-drawer) t)))
        nil
      found)))

(defvar-local suderman/org--final-line-edit nil
  "Start of this command's edits on the line below a folded last subtree.")

(defun suderman/org--below-folded-end-p (pos)
  "Return non-nil when POS is on the line below a folded last subtree.
`suderman/org-fold-keep-final-newline' leaves that line visible, but it
belongs to the subtree, so typing there would hide its context."
  (save-restriction
    (widen)
    (let ((bol (save-excursion (goto-char (point-max)) (pos-bol))))
      (and (>= pos (1- bol))
           (> bol (1+ (point-min)))
           (org-fold-folded-p (- bol 2) 'outline)))))

(defun suderman/org--show-subtree-at (pos)
  "Show the visible subtree whose hidden body contains POS."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char pos)
      (org-back-to-heading t)
      (while (and (org-invisible-p) (org-up-heading-safe)))
      (org-fold-show-subtree))))

(defun suderman/org-reveal-final-line-insert ()
  "Show a folded last subtree when Insert starts on the line below it."
  (when (and (suderman/org--below-folded-end-p (point))
             (not (org-at-heading-p)))
    (suderman/org--show-subtree-at (1- (pos-bol)))))

(defun suderman/org-reveal-final-line-edit (beg _end)
  "Note an interactive edit at BEG on the line below a folded last subtree."
  ;; Fast-path: edits away from the buffer end cannot touch the trailing line.
  (when (and this-command
             (or (buffer-narrowed-p)
                 (>= beg (- (point-max) 2)))
             (suderman/org--below-folded-end-p beg))
    (setq suderman/org--final-line-edit
          (min beg (or suderman/org--final-line-edit beg)))))

(defun suderman/org-reveal-after-final-line-edit ()
  "Show a folded last subtree after a command edited body text below it.
Org builds a new heading in several changes, so decide once the command
ends.  An edit that starts a heading leaves the subtree folded."
  (when-let* ((beg suderman/org--final-line-edit))
    (setq suderman/org--final-line-edit nil)
    (unless (save-excursion
              (goto-char (min beg (point-max)))
              (skip-chars-forward "\n")
              (and (bolp) (org-at-heading-p)))
      (suderman/org--show-subtree-at (max (point-min) (1- beg))))))

(defun suderman/org-enable-final-line-reveal ()
  "Show a folded last subtree before body edits on the line below it."
  (add-hook 'before-change-functions #'suderman/org-reveal-final-line-edit nil t)
  (add-hook 'post-command-hook #'suderman/org-reveal-after-final-line-edit nil t)
  (add-hook 'meow-insert-enter-hook #'suderman/org-reveal-final-line-insert nil t))

(add-hook 'org-mode-hook #'suderman/org-enable-final-line-reveal)

(defun suderman/org-mouse-toggle-fold (event)
  "Toggle the heading or drawer whose trailing arrow received EVENT."
  (interactive "e")
  (mouse-set-point event)
  (suderman/org-toggle-fold))

(defun suderman/org--drawer-start-p ()
  "Return non-nil when point is on the opening line of a drawer."
  (let ((element (org-element-at-point)))
    (and (memq (org-element-type element) '(drawer property-drawer))
         (= (line-beginning-position)
            (org-element-property :post-affiliated element)))))

(defun suderman/org--block-delimiter-p ()
  "Return non-nil when point is on a #+begin_ or #+end_ line."
  (org-match-line "[ \t]*#\\+\\(?:begin\\|end\\)_"))

(defun suderman/org--foldable-line-p ()
  "Return non-nil on a heading, a drawer's first line, or a block delimiter."
  (or (org-at-heading-p)
      (suderman/org--drawer-start-p)
      (suderman/org--block-delimiter-p)))

(defun suderman/org-enable-fold-taps ()
  "Let a second Android tap on a foldable line toggle it."
  (suderman/enable-fold-taps #'suderman/org--foldable-line-p
                             #'suderman/org-toggle-fold))

(defun suderman/org-mouse-open (event)
  "Open the link or timestamp clicked in EVENT.
On Android, and in June's terminal Emacs, the first tap only moves point onto
it; a second tap opens it."
  (interactive "e")
  (let ((pos (posn-point (event-start event))))
    (if (or (not (suderman/tap-frame-p))
            (and (get-char-property pos 'mouse-face)
                 (suderman/tap-repeats-p
                  (previous-single-char-property-change (1+ pos) 'mouse-face)
                  (next-single-char-property-change pos 'mouse-face))))
        (org-open-at-mouse event)
      (mouse-set-point event))))

(defun suderman/org-fold-arrow-press ()
  "Ignore a press on a fold arrow; the click toggles it."
  (interactive))

;; A touch that starts on an arrow still scrolls instead of dragging a region.
(put 'suderman/org-fold-arrow-press 'ignored-mouse-command t)

(defvar suderman/org-fold-arrow-map
  (let ((map (make-sparse-keymap)))
    (define-key map [down-mouse-1] #'suderman/org-fold-arrow-press)
    (define-key map [mouse-1] #'suderman/org-mouse-toggle-fold)
    (define-key map [mouse-2] #'suderman/org-mouse-toggle-fold)
    map)
  "Mouse bindings on trailing heading and drawer arrows.")

(defun suderman/org-heading-has-content-p ()
  "Return non-nil when the heading at point has body text or child headings."
  (and (org-at-heading-p)
       (< (line-end-position) (save-excursion (org-end-of-subtree t)))))

(defun suderman/org-fontify-fold-arrows (beg end)
  "Refresh heading and drawer arrow displays between BEG and END."
  (save-excursion
    (goto-char end)
    (setq end (min (point-max) (1+ (line-end-position))))
    (goto-char beg)
    (setq beg (line-beginning-position))
    (goto-char beg)
    (remove-overlays beg end 'suderman/org-fold-arrow t)
    (while (re-search-forward (concat org-outline-regexp-bol "\\|" org-drawer-regexp)
                             end t)
      (let* ((eol (line-end-position))
             (pos (1- eol))
             (kind (cond ((suderman/org-heading-has-content-p) 'outline)
                         ((suderman/org--drawer-start-p) 'drawer))))
        (when kind
          ;; Put the display on visible label text, not the folded newline or
          ;; hidden link brackets.  After-strings at the newline disappear folded.
          (while (and (> pos (line-beginning-position))
                      (invisible-p (get-text-property pos 'invisible)))
            (setq pos (1- pos)))
          ;; Open arrows sit as a `before-string' on the newline with `cursor t'
          ;; on the leading space, so point at EOL draws right after the text
          ;; instead of after the arrow.  Folding hides the newline (and its
          ;; `before-string'), so a folded-only `display' on the last visible
          ;; character shows the closed arrow instead.
          (let* ((char (buffer-substring-no-properties pos (1+ pos)))
                 (help (if (eq kind 'drawer) "Toggle drawer" "Toggle subtree"))
                 (arrow-props (list 'face '(org-ellipsis suderman/fixed-pitch-text)
                                    'mouse-face 'highlight
                                    'pointer 'hand
                                    'help-echo help
                                    'keymap suderman/org-fold-arrow-map))
                 (folded `(with-current-buffer object
                            (save-excursion
                              (goto-char buffer-position)
                              (org-fold-folded-p (line-end-position) ',kind))))
                 (closed-overlay (make-overlay pos (1+ pos))))
            (overlay-put closed-overlay 'suderman/org-fold-arrow t)
            (overlay-put closed-overlay 'evaporate t)
            (overlay-put
             closed-overlay 'display
             `((when ,folded
                 . ,(concat char (apply #'propertize " ▸" arrow-props)))))
            (when (< eol (point-max))
              (let ((open-overlay (make-overlay eol (1+ eol) nil t nil)))
                (overlay-put open-overlay 'suderman/org-fold-arrow t)
                (overlay-put open-overlay 'evaporate t)
                (overlay-put
                 open-overlay 'before-string
                 (concat (propertize " " 'cursor t
                                     'mouse-face 'highlight
                                     'pointer 'hand
                                     'help-echo help
                                     'keymap suderman/org-fold-arrow-map)
                         (apply #'propertize "▾" arrow-props)))))))
        (goto-char eol)))))

(defun suderman/org-extend-fold-arrow-region (beg _end _old-len)
  "Refontify the preceding heading or drawer when its contents change at BEG."
  ;; Runs inside `replace-match', which still needs the caller's match data.
  (save-match-data
    (save-excursion
      (goto-char beg)
      (beginning-of-line)
      (while (and (re-search-backward
                   (concat org-outline-regexp-bol "\\|" org-drawer-regexp) nil t)
                  (equal (upcase (or (match-string 1) "")) "END")))
      (setq jit-lock-start (min jit-lock-start (point))))))

(defun suderman/org-remove-fold-arrows ()
  "Remove heading and drawer displays when leaving Org mode."
  (remove-hook 'jit-lock-after-change-extend-region-functions
               #'suderman/org-extend-fold-arrow-region t)
  (jit-lock-unregister #'suderman/org-fontify-fold-arrows)
  (save-restriction
    (widen)
    (remove-overlays (point-min) (point-max) 'suderman/org-fold-arrow t)))

(defun suderman/org-enable-fold-arrows (&optional refontify)
  "Show clickable heading and drawer arrows independently of hidden text."
  (dolist (kind '(outline drawer))
    (org-fold-core-set-folding-spec-property
     (org-fold-core-get-folding-spec-from-alias kind) :ellipsis nil))
  (jit-lock-register #'suderman/org-fontify-fold-arrows)
  (add-hook 'jit-lock-after-change-extend-region-functions
            #'suderman/org-extend-fold-arrow-region nil t)
  (when refontify
    (jit-lock-refontify))
  (add-hook 'change-major-mode-hook #'suderman/org-remove-fold-arrows nil t))

(add-hook 'org-mode-hook #'suderman/org-enable-fold-arrows)

(defun suderman/org-heading-gap-p (overlay)
  "Return non-nil when an open subtree ends at OVERLAY.
OVERLAY covers the newline above a heading.  A visible blank line there
already separates them."
  (let ((newline (overlay-start overlay)))
    (save-excursion
      (save-match-data
        (goto-char (1+ newline))
        (when (and (eq (char-after newline) ?\n)
                   (looking-at org-outline-regexp)
                   (not (and (eq (char-before newline) ?\n)
                             (not (invisible-p (1- newline))))))
          (let ((level (- (match-end 0) (match-beginning 0) 1))
                (regexp org-outline-regexp-bol))
            (goto-char newline)
            ;; Climb the headings whose subtrees end here: the one above,
            ;; then each shallower one, until the sibling of the heading.
            (catch 'gap
              (while (re-search-backward regexp nil t)
                (let ((depth (- (match-end 0) (match-beginning 0) 1)))
                  (when (< depth level)
                    (throw 'gap nil))
                  (when (and (not (invisible-p (match-end 0)))
                             (< (pos-eol) newline)
                             (not (org-fold-folded-p (pos-eol) 'outline)))
                    (throw 'gap t))
                  (when (= depth level)
                    (throw 'gap nil))
                  (setq regexp (format "^\\*\\{1,%d\\} " (1- depth))))))))))))

(defun suderman/org-fontify-heading-gaps (beg end)
  "Mark the newline above each heading between BEG and END for a gap.
The newline shows as a blank line too while `suderman/org-heading-gap-p'
holds.  Redisplay checks that, so folding needs no hook."
  (save-excursion
    (goto-char end)
    (setq end (min (point-max) (1+ (line-end-position))))
    (goto-char beg)
    (setq beg (line-beginning-position))
    (goto-char beg)
    (remove-overlays (max (point-min) (1- beg)) (1- end) 'suderman/org-heading-gap t)
    (while (re-search-forward org-outline-regexp-bol end t)
      (when (> (match-beginning 0) (point-min))
        ;; Typing at the end of the line above stays outside the overlay.
        (let ((overlay (make-overlay (1- (match-beginning 0)) (match-beginning 0)
                                     nil t nil)))
          (overlay-put overlay 'suderman/org-heading-gap t)
          (overlay-put overlay 'evaporate t)
          ;; The space carries the cursor, which Emacs would otherwise
          ;; draw on the blank line instead of at the end of this one.
          (overlay-put overlay 'display
                       `(when (suderman/org-heading-gap-p ,overlay)
                          . ,(concat (propertize " " 'cursor t) "\n\n"))))))))

(defun suderman/org-remove-heading-gaps ()
  "Remove heading gaps when leaving Org mode."
  (jit-lock-unregister #'suderman/org-fontify-heading-gaps)
  (save-restriction
    (widen)
    (remove-overlays (point-min) (point-max) 'suderman/org-heading-gap t)))

(defun suderman/org-enable-heading-gaps (&optional refontify)
  "Show a blank line below open subtrees without adding one to the file.
Folded siblings stay adjacent."
  (jit-lock-register #'suderman/org-fontify-heading-gaps)
  (when refontify
    (jit-lock-refontify))
  (add-hook 'change-major-mode-hook #'suderman/org-remove-heading-gaps nil t))

(add-hook 'org-mode-hook #'suderman/org-enable-heading-gaps)

(defun suderman/org-show-children ()
  "Show the heading's body and its direct child headings, like Org's
children cycling state.  Deeper levels stay folded."
  (org-fold-show-entry)
  (org-fold-show-children))

(defun suderman/org-toggle-fold (&optional bounce)
  "Toggle a heading, drawer, or block, then move to the line end.
A folded heading opens to its body and direct children.  Empty headings
and lines that cannot fold only move to the line end.  With BOUNCE, as
from a key, a fold that closes moves to the line start instead, and on a
line that cannot fold a press at the end moves to the start."
  (interactive (list t))
  (let ((start (point)))
    (suderman/org-goto-adjacent-heading)
    (let* ((moved (/= start (point)))
           (foldable
            (cond
             ((org-fold-hide-drawer-toggle nil t))
             ((org-at-heading-p)
              (when (suderman/org-heading-has-content-p)
                (if (org-fold-folded-p (line-end-position) 'outline)
                    (suderman/org-show-children)
                  (org-fold-hide-subtree))
                t))
             ;; Only the delimiter lines toggle; a line inside the block just moves.
             ((suderman/org--block-delimiter-p)
              (org-fold-hide-block-toggle nil t)
              t))))
      (suderman/meow--fold-move
       bounce (if moved -1 start)
       (and foldable
            (if (org-fold-folded-p (line-end-position)) 'folded 'open))))))

(defun suderman/org--folded-subtree-bounds ()
  "Return the bounds of a folded subtree, or nil.
Point must be on its heading with no selection, or the selection must
cover exactly the heading line.  Acting on only a folded heading line
would leave its hidden body under the previous heading."
  (when-let* ((line (if (use-region-p)
                        (let ((end (region-end)))
                          (save-excursion
                            (goto-char (region-beginning))
                            (and (bolp)
                                 (<= (line-end-position) end
                                     (1+ (line-end-position)))
                                 (point))))
                      (line-beginning-position))))
    (save-excursion
      (goto-char line)
      (when (and (org-at-heading-p)
                 (org-fold-folded-p (line-end-position) 'outline))
        (cons (point) (org-end-of-subtree t t))))))

(defun suderman/org-delete-line ()
  "Delete the current line, or the whole subtree of a folded heading."
  (interactive)
  (if-let* ((bounds (suderman/org--folded-subtree-bounds)))
      (progn
        (suderman/meow--cancel-active-selection)
        (delete-region (car bounds) (cdr bounds)))
    (call-interactively #'suderman/meow-delete-line)))

(defun suderman/org-kill-line ()
  "Cut the current line, or the whole subtree of a folded heading.
Stay in Normal, like `suderman/meow-kill-line'."
  (interactive)
  (if-let* ((bounds (suderman/org--folded-subtree-bounds)))
      (progn
        (suderman/meow--cancel-active-selection)
        (let ((select-enable-clipboard meow-use-clipboard))
          (kill-region (car bounds) (cdr bounds))))
    (call-interactively #'suderman/meow-kill-line)))

(defun suderman/org-save ()
  "Copy the selection, or a folded heading's whole subtree.
The subtree is copied when the selection covers exactly that heading line."
  (interactive)
  (if-let* ((bounds (and (use-region-p) (suderman/org--folded-subtree-bounds))))
      (let ((select-enable-clipboard meow-use-clipboard))
        (kill-ring-save (car bounds) (cdr bounds))
        (suderman/meow--cancel-active-selection))
    (call-interactively #'suderman/meow-save)))

(defun suderman/org-paste ()
  "Paste the current kill, after the whole subtree of a folded heading.
Linewise text would otherwise land inside the heading's hidden body.
On the empty line below a folded last subtree, paste onto that line
rather than below it.  Fold pasted subtrees, as `org-yank' does."
  (interactive)
  (let* ((text (and kill-ring (current-kill 0 t)))
         (linewise (and text (not (use-region-p)) (string-suffix-p "\n" text)))
         (bounds (and linewise (suderman/org--folded-subtree-bounds)))
         (start (cond (bounds (cdr bounds))
                      ((and linewise
                            (suderman/org--below-folded-end-p (point))
                            (org-match-line "[ \t]*$"))
                       (pos-bol)))))
    (if (not start)
        (call-interactively #'suderman/meow-paste)
      (goto-char start)
      (unless (bolp) (insert "\n"))
      (setq start (point))
      (insert-for-yank text)
      (when (and org-yank-folded-subtrees (org-kill-is-subtree-p text))
        (let ((end (point)))
          (goto-char start)
          (while (< (point) end)
            (org-fold-hide-subtree)
            (org-end-of-subtree t t))))
      (goto-char start))))

(defun suderman/org--keep-selection (command)
  "Call COMMAND, then restore an active selection so it can be repeated.
Org's structure commands deactivate the region."
  (if (not (use-region-p))
      (call-interactively command)
    (let ((anchor (copy-marker (mark)))
          (active (copy-marker (point)))
          (line (equal (meow--selection-type) '(expand . line))))
      (unwind-protect
          (progn
            (call-interactively command)
            (set-mark anchor)
            (goto-char active)
            (activate-mark)
            (meow-purrsist-adopt-region line)
            (setq deactivate-mark nil
                  disable-point-adjustment t))
        (set-marker anchor nil)
        (set-marker active nil)))))

(defun suderman/org-promote ()
  "Promote with Org, keeping the selection for repeated use."
  (interactive)
  (let ((org-metaleft-final-hook
         (list (lambda () (suderman/meow--shift-lines -2) t))))
    (suderman/org--keep-selection #'org-metaleft)))

(defun suderman/org-demote ()
  "Demote with Org, then open a folded new parent to its children.
Otherwise the demoted headings show under a parent that looks folded
and hides its own body.  Keep the selection for repeated use."
  (interactive)
  (let ((start (copy-marker (if (use-region-p) (region-beginning) (point)))))
    ;; Shift plain lines, where Org would only move by a word.
    (let ((org-metaright-final-hook
           (list (lambda () (suderman/meow--shift-lines 2) t))))
      (suderman/org--keep-selection #'org-metaright))
    (save-excursion
      (goto-char start)
      (when (and (org-at-heading-p)
                 (org-up-heading-safe)
                 (org-fold-folded-p (pos-eol) 'outline))
        (suderman/org-show-children)))
    (set-marker start nil)))

(defun suderman/org-move-selected-subtrees (down)
  "Move the subtrees the selection covers past a sibling, DOWN or up.
Org's region move reopens folds, so swap the sibling's text instead,
refold it, and keep the selection for repeated moves."
  (let* ((beg (save-excursion (goto-char (region-beginning)) (pos-bol)))
         (end (save-excursion
                (goto-char (max beg (1- (region-end))))
                (org-back-to-heading t)
                (org-end-of-subtree t t)
                (point)))
         (level (save-excursion (goto-char beg) (org-current-level)))
         (other-beg (save-excursion
                      (if down
                          (progn (goto-char end)
                                 (and (org-at-heading-p) (point)))
                        (goto-char beg)
                        (and (org-get-previous-sibling) (point)))))
         (other-end (and other-beg
                         (save-excursion
                           (goto-char other-beg)
                           (org-end-of-subtree t t)
                           (point)))))
    (unless (and other-beg
                 (= level (save-excursion (goto-char other-beg) (org-current-level))))
      (user-error "Cannot move past superior level or buffer limit"))
    (let* ((folded (save-excursion
                     (goto-char other-beg)
                     (org-fold-folded-p (pos-eol) 'outline)))
           (text (buffer-substring other-beg other-end))
           (text (if (string-suffix-p "\n" text) text (concat text "\n")))
           (shift (if down (length text) (- (length text))))
           (new-mark (+ (mark) shift))
           (new-point (+ (point) shift)))
      (delete-region other-beg other-end)
      (goto-char (if down beg (+ end shift)))
      (unless (bolp) (insert "\n"))
      (let ((start (point)))
        (insert text)
        (org-fold-core--process-delayed)
        (when folded
          (goto-char start)
          (org-fold-subtree t)))
      (set-mark new-mark)
      (goto-char new-point)
      (setq deactivate-mark nil
            disable-point-adjustment t))))

(defun suderman/org-move (command)
  "Move the Org element at point with COMMAND, keeping a folded heading folded.
Point just past a folded heading's line moves to that heading first.
Org's delayed fold repair reopens some moved subtrees, such as the last
one in the buffer, so run it now and fold again.  A selection starting
on a heading moves its subtrees together."
  (if (and (use-region-p)
           (save-excursion (goto-char (region-beginning)) (beginning-of-line)
                           (org-at-heading-p)))
      (suderman/org-move-selected-subtrees (eq command #'org-metadown))
    (suderman/org-move-heading command)))

(defun suderman/org-move-heading (command)
  "Move the Org element at point with COMMAND; see `suderman/org-move'."
  (suderman/org-goto-adjacent-heading)
  (if (not (and (org-at-heading-p)
                (org-fold-folded-p (line-end-position) 'outline)))
      (call-interactively command)
    ;; Org restores the column with `move-to-column', which can pass the
    ;; line end into the hidden body.
    (let ((offset (- (point) (line-beginning-position))))
      (beginning-of-line)
      (call-interactively command)
      (org-fold-core--process-delayed)
      (org-fold-subtree t)
      (goto-char (min (+ (line-beginning-position) offset)
                      (line-end-position))))))

(defun suderman/org-cycle-adjacent-heading ()
  "Move from a folded subtree's boundary to its visible heading.
Return nil so Org continues its normal TAB action."
  (unless current-prefix-arg
    (suderman/org-goto-adjacent-heading))
  nil)

(defun suderman/org-mouse-todo-menu-with-clear (original state)
  "Add a menu item that clears the current TODO state."
  (append (funcall original state)
          (list "--"
                (vector "Clear" '(org-todo "") (and state t)))))

(defun suderman/org-enable-mouse-todo-clearing ()
  "Add the clear action to Org Mouse TODO menus."
  (unless (advice-member-p #'suderman/org-mouse-todo-menu-with-clear
                           #'org-mouse-todo-menu)
    (advice-add 'org-mouse-todo-menu :around
                #'suderman/org-mouse-todo-menu-with-clear)))

(defun suderman/org-herdr-follow-android (path)
  "Open a Termux session attached to the Herdr pane for herdr: link PATH.
The link's host is an ssh host in Termux, and Termux must set
allow-external-apps = true in ~/.termux/termux.properties.  Termux's
ssh-unlock adds the ssh key with a fingerprint before ssh runs."
  (let ((host (car (split-string path "/"))))
    (with-temp-buffer
      (unless (zerop (call-process
                      "am" nil t nil "startservice"
                      "-n" "com.termux/com.termux.app.RunCommandService"
                      "-a" "com.termux.RUN_COMMAND"
                      "--es" "com.termux.RUN_COMMAND_PATH"
                      "/data/data/com.termux/files/home/bin/ssh-unlock"
                      "--esa" "com.termux.RUN_COMMAND_ARGUMENTS"
                      (string-join
                       (list "ssh" "-t" host "herdr-link" "attach" path) ",")
                      "--ez" "com.termux.RUN_COMMAND_BACKGROUND" "false"
                      ;; 0 switches to the new session and shows Termux.
                      "--es" "com.termux.RUN_COMMAND_SESSION_ACTION" "0"))
        (message "%s" (string-trim (buffer-string)))))))

(defun suderman/org-herdr-follow (path _arg)
  "Jump to the Herdr pane for the agent session in herdr: link PATH."
  (if (featurep 'android)
      (suderman/org-herdr-follow-android path)
    (unless (executable-find "herdr-link")
      (user-error "herdr-link is not available here"))
    (let ((buffer (generate-new-buffer " *herdr-link*")))
      (make-process
       :name "herdr-link"
       :buffer buffer
       :command (list "herdr-link" "jump" path)
       :sentinel (lambda (process _event)
                   (unless (process-live-p process)
                     (unless (zerop (process-exit-status process))
                       (message "%s" (with-current-buffer buffer
                                       (string-trim (buffer-string)))))
                     (kill-buffer buffer)))))))

(use-package june-links
  :vc (:url "https://github.com/suderman/june" :lisp-dir "org/links" :rev :newest)
  :ensure nil
  :if t
  :demand t
  :custom (june-host "bot"))

(use-package org
  :ensure nil
  :init
  (setq org-modules '(ol-docview ol-info)
        auto-save-visited-interval (if (featurep 'android) 10 3)
        auto-save-visited-predicate #'suderman/org-auto-save-visited-p
        org-M-RET-may-split-line '((default . nil))
        org-insert-heading-respect-content nil
        org-blank-before-new-entry '((heading . nil) (plain-list-item . auto))
        ;; Keep a folded subtree's trailing blank lines folded with it.
        org-cycle-separator-lines 0
        org-log-done 'time
        org-log-into-drawer t
        org-fontify-whole-block-delimiter-line nil
        org-startup-indented t
        org-startup-folded 'fold
        org-ellipsis " ▾"
        org-hide-emphasis-markers t
        org-pretty-entities t
        ;; Only a_{b} and a^{b} raise or lower text, not snake_case names.
        org-use-sub-superscripts '{}
        org-hide-drawer-startup t
        org-startup-with-link-previews t
        org-tags-column 0
        org-auto-align-tags nil
        ;; Host tags exclude each other; one key toggles one and closes.
        org-tag-persistent-alist
        `((:startgroup) ,@suderman/org-dispatch-hosts (:endgroup))
        org-fast-tag-selection-single-key t
        org-id-link-to-org-use-id 'create-if-interactive-and-no-custom-id
        org-todo-keywords
        ;; EVAL is LOOK's old word, kept so archived headings still read as tasks.
        '((sequence "TODO" "WORK" "LOOK" "EVAL" "HOLD" "|" "DONE")
          ;; Agent work for org-dispatch; its own sequence keeps it out of cycling.
          (sequence "AUTO" "|"))
        org-directory (expand-file-name "~/org")
        org-attach-id-dir (expand-file-name ".attach/" org-directory)
        org-attach-use-inheritance t
        org-default-notes-file (expand-file-name "inbox.org" org-directory)
        org-capture-templates
        `(("t" "Task" entry (file ,org-default-notes-file)
            "* TODO %?\n  %U\n  %a")
          ("n" "Note" entry (file ,org-default-notes-file)
            "* %?\n  %U\n  %a")
          ("i" "Idea" entry (file ,org-default-notes-file)
            "* %?\n  %U\n  %a"))
        org-refile-targets '((suderman/org-refile-files :maxlevel . 3))
        org-refile-use-cache t
        org-refile-use-outline-path 'file
        org-outline-path-complete-in-steps nil
        org-refile-allow-creating-parent-nodes 'confirm
        org-archive-location "archive.org::"
        org-archive-file-header-format nil
        org-agenda-inhibit-startup t
        org-agenda-sticky (not noninteractive)
        org-agenda-dim-blocked-tasks nil
        org-agenda-ignore-properties '(effort appt)
        org-agenda-use-tag-inheritance nil
        org-element-cache-persistent (not (eq system-type 'android))
        org-agenda-skip-scheduled-if-done t
        org-agenda-skip-deadline-if-done t
        org-agenda-window-setup 'current-window
        org-agenda-restore-windows-after-quit t
        org-agenda-span 7
        org-agenda-start-on-weekday nil
        org-agenda-custom-commands
        '(("d" "Dashboard"
           ((agenda "" ((org-agenda-span 7)
                        (org-agenda-files (suderman/org-agenda-files-for 'dates))))
            (todo "WORK" ((org-agenda-overriding-header "In progress")
                          (org-agenda-files (suderman/org-agenda-files-for 'work))))
            (todo "LOOK|EVAL" ((org-agenda-overriding-header "In review")
                               (org-agenda-files (suderman/org-agenda-files-for 'look))))
            (todo "HOLD" ((org-agenda-overriding-header "On hold")
                          (org-agenda-files (suderman/org-agenda-files-for 'hold))))
            (todo "AUTO" ((org-agenda-overriding-header "Agents")
                          (org-agenda-files (suderman/org-agenda-files-for 'auto))))
            (todo "TODO" ((org-agenda-overriding-header "Todo")
                          (org-agenda-files (suderman/org-agenda-files-for 'todo)))))
           ((suderman/org--bucket-files-active t)
            (org-agenda-files (suderman/org-agenda-files-for 'all))))
          ("D" "Daily"
           ((agenda "" ((org-agenda-span 1)
                        (org-agenda-files (suderman/org-agenda-files-for 'dates))))
            (todo "WORK" ((org-agenda-overriding-header "In progress")
                          (org-agenda-files (suderman/org-agenda-files-for 'work)))))
           ((suderman/org--bucket-files-active t)
            (org-agenda-files (suderman/org-agenda-files-for '(dates work)))))
          ("w" "Monday-based week" agenda ""
           ((org-agenda-span 7)
            (org-agenda-start-on-weekday 1)
            (suderman/org--bucket-files-active t)
            (org-agenda-files (suderman/org-agenda-files-for 'dates))))
          ;; Archives are read only here, and only those written recently,
          ;; so p reaches back about a month.
          ("c" "Closed" agenda ""
           ((org-agenda-span 7)
            (org-agenda-start-on-weekday 1)
            (org-agenda-files (suderman/org-closed-files 35))
            (org-agenda-start-with-log-mode 'only)
            (org-agenda-log-mode-items '(closed))
            (org-agenda-prefix-format
             " %-12(suderman/org-closed-category)%?-12t% s")))))
  (auto-save-visited-mode 1)
  :config
  (org-link-set-parameters "herdr" :follow #'suderman/org-herdr-follow
                           :face '(org-link suderman/fixed-pitch-text))
  (keymap-set org-mode-map "RET" #'suderman/org-return)
  (keymap-set org-mode-map "<remap> <org-meta-return>" #'suderman/org-meta-return)
  (keymap-set org-mode-map "<remap> <fill-paragraph>" #'suderman/org-unfill-paragraph)
  (keymap-set org-mode-map "<remap> <org-insert-heading-respect-content>"
              #'suderman/org-insert-heading-after-subtree)
  ;; `keymap-set' rejects the slash in these command names.
  (define-key org-mode-map [remap meow-open-below] #'suderman/org-open-below)
  (define-key org-mode-map [remap suderman/meow-toggle-fold]
              #'suderman/org-toggle-fold)
  (define-key org-mode-map [remap suderman/meow-delete-line]
              #'suderman/org-delete-line)
  (define-key org-mode-map [remap suderman/meow-kill-line]
              #'suderman/org-kill-line)
  (define-key org-mode-map [remap suderman/meow-save] #'suderman/org-save)
  (define-key org-mode-map [remap suderman/meow-paste] #'suderman/org-paste)
  (define-key org-mode-map [remap suderman/meow-indent] #'suderman/org-demote)
  (define-key org-mode-map [remap suderman/meow-outdent] #'suderman/org-promote)
  (keymap-set org-mode-map "<mouse-1>" #'suderman/mouse-set-point-or-fold)
  ;; Android taps on links arrive as mouse-2.
  (keymap-set org-mouse-map "<mouse-2>" #'suderman/org-mouse-open)
  (add-hook 'org-mode-hook #'suderman/org-enable-fold-taps)
  (add-hook 'org-cycle-tab-first-hook #'suderman/org-cycle-adjacent-heading)
  (advice-add 'org-agenda-files :before #'suderman/org--ensure-agenda-files)
  (advice-add 'org-fold-core-region :filter-args
              #'suderman/org-fold-keep-final-newline)
  (advice-add 'org-add-planning-info :around
              #'suderman/org-keep-planning-folded)
  (advice-add 'org-get-repeat :around #'suderman/org-find-repeater)
  (advice-add 'org-auto-repeat-maybe :around #'suderman/org-find-repeater)
  (advice-add 'org-at-timestamp-p :around #'suderman/org-repeater-timestamp-p)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'org-mode)
        (suderman/org-enable-fold-arrows t)
        (suderman/org-enable-heading-gaps t)
        (suderman/org-enable-final-line-reveal)))))

(use-package org-agenda
  :ensure nil
  :after org
  :hook (org-agenda-mode . suderman/org-agenda-setup)
  :config
  (advice-add 'org-agenda-prepare-buffers :around #'suderman/org-agenda-fast-prepare)
  (add-hook 'window-buffer-change-functions #'suderman/org--finish-deferred-ui)
  (advice-add 'org-agenda-goto :around #'suderman/org-agenda-goto-other-window)
  (keymap-set org-agenda-mode-map "SPC" #'meow-keypad)
  (keymap-set org-agenda-mode-map "j" #'org-agenda-next-line)
  (keymap-set org-agenda-mode-map "k" #'org-agenda-previous-line)
  (keymap-set org-agenda-mode-map "n" #'org-agenda-later)
  (keymap-set org-agenda-mode-map "p" #'org-agenda-earlier)
  (keymap-set org-agenda-mode-map "l" #'org-agenda-switch-to)
  (keymap-set org-agenda-mode-map "h" #'org-agenda-quit)
  (keymap-set org-agenda-mode-map "m" #'org-agenda-bulk-toggle)
  (keymap-set org-agenda-mode-map "M" #'org-agenda-bulk-unmark-all)
  (keymap-set org-agenda-mode-map "B" #'org-agenda-bulk-action)
  (keymap-set org-agenda-mode-map "C-SPC" #'org-agenda-show-and-scroll-up)
  (keymap-set org-agenda-mode-map "r" #'suderman/org-agenda-refresh)
  (keymap-set org-agenda-mode-map "g" #'suderman/org-agenda-refresh-all)
  (keymap-set org-agenda-mode-map "M-p" #'consult-recent-file)
  (keymap-set org-agenda-mode-map "M-U" #'suderman/split-window-below-and-focus)
  (keymap-set org-agenda-mode-map "M-I" #'suderman/split-window-right-and-focus)
  (keymap-set org-agenda-mode-map "," #'suderman/ibuffer-toggle)
  (keymap-set org-agenda-mode-map "." #'suderman/org-agenda-dirvish)
  (keymap-set org-agenda-mode-map "`" #'suderman/dashboard)
  (keymap-set org-agenda-mode-map "\\" #'suderman/dirvish-side-toggle)
  (keymap-set org-agenda-mode-map "<" #'previous-buffer)
  (keymap-set org-agenda-mode-map ">" #'next-buffer)
  (keymap-set org-agenda-mode-map "C-c ." #'org-agenda-goto-today)
  ;; Keep displaced native actions reachable without giving up navigation.
  (keymap-set org-agenda-mode-map "C-c j" #'org-agenda-goto-date)
  (keymap-set org-agenda-mode-map "C-c k" #'org-agenda-capture)
  (keymap-set org-agenda-mode-map "C-c l" #'org-agenda-log-mode)
  (keymap-set org-agenda-mode-map "C-c M" #'org-agenda-phases-of-moon)
  (keymap-set org-agenda-mode-map "C-c >" #'org-agenda-date-prompt)
  (keymap-set org-agenda-mode-map "C-c <" #'org-agenda-filter-by-category)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'org-agenda-mode)
        (suderman/org-agenda-setup)))))

(use-package org-tempo
  :ensure nil
  :after org
  :demand t
  :config
  (dolist (template '(("el" . "src emacs-lisp")
                      ("sh" . "src shell")
                      ("py" . "src python")
                      ("js" . "src js")
                      ("ts" . "src typescript")
                      ("php" . "src php")
                      ("html" . "src html")
                      ("twig" . "src twig")
                      ("css" . "src css")
                      ("scss" . "src scss")
                      ("nix" . "src nix")
                      ("lua" . "src lua")
                      ("sql" . "src sql")
                      ("json" . "src json")
                      ("yaml" . "src yaml")
                      ("xml" . "src xml")
                      ("md" . "src markdown")
                      ("conf" . "src conf")
                      ("docker" . "src dockerfile")))
    (add-to-list 'org-structure-template-alist template))
  (suderman/treesit-map-org-src))

(defun suderman/org-babel-load-languages (&rest _)
  "Load configured Org Babel languages lazily on first block execution."
  (advice-remove 'org-babel-execute-src-block #'suderman/org-babel-load-languages)
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t)
     (shell . t)
     (python . t)
     (js . t)
     (sqlite . t))))

(use-package ob
  :ensure nil
  :after org
  :config
  (advice-add 'org-babel-execute-src-block :before
              #'suderman/org-babel-load-languages)
  ;; J and K move blocks with M-up and M-down, not load or pop to sessions.
  (remove-hook 'org-metaup-hook #'org-babel-load-in-session-maybe)
  (remove-hook 'org-metadown-hook #'org-babel-pop-to-session-maybe))

(use-package org-superstar
  :after org
  :hook (org-mode . org-superstar-mode)
  :custom
  ;; `suderman/org-fontify-list-bullets' draws list bullets like Markdown's.
  (org-superstar-prettify-item-bullets nil))

;; Scroll wide tables sideways while the surrounding text keeps wrapping.
(use-package phscroll
  :vc (:url "https://github.com/misohena/phscroll" :rev :newest)
  :ensure nil
  :if t
  :after org
  :demand t
  :config
  (require 'org-phscroll))

(use-package org-mouse
  :ensure nil
  :after org
  :demand t
  :config
  (suderman/org-enable-mouse-todo-clearing))

(provide 'suderman-org)
;;; suderman-org.el ends here
