;;; suderman-nix.el --- Embedded languages in Nix strings -*- lexical-binding: t; -*-

;;; Commentary:
;; Fontify Nix indented strings according to their preceding language comment.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'use-package)

(defconst suderman/nix-embedded-languages '(bash elisp html lua org python))

;; Tree-sitter capture names cannot contain the usual `suderman/' separator.
(defun suderman--nix-fontify-included-ranges
    (node face override start end)
  "Fontify NODE with FACE only inside its parser's included ranges."
  (dolist (range (treesit-parser-included-ranges
                  (treesit-node-parser node)))
    (let ((range-start (max (treesit-node-start node) (car range)))
          (range-end (min (treesit-node-end node) (cdr range))))
      (when (< range-start range-end)
        (treesit-fontify-with-override
         range-start range-end face override start end)))))

(defun suderman--nix-fontify-embedded-default
    (node override start end &rest _)
  "Remove the host string face from embedded parser NODE."
  (when (null (treesit-node-parent node))
    (suderman--nix-fontify-included-ranges
     node 'default override start end)))

(defun suderman--nix-fontify-embedded-string
    (node override start end &rest _)
  "Fontify embedded string NODE without covering Nix interpolation."
  (suderman--nix-fontify-included-ranges
   node 'font-lock-string-face override start end))

(defun suderman--nix-fontify-elisp-symbol (node override start end &rest _)
  "Fontify Elisp symbol NODE like `emacs-lisp-mode'."
  (let* ((symbol (intern-soft (treesit-node-text node t)))
         (parent (treesit-node-parent node))
         (function-position
          (and parent
               (equal (treesit-node-type parent) "list")
               (treesit-node-eq node (treesit-node-child parent 0 t))))
         (face
          (cond
           ((and function-position
                 (memq symbol '(cl-assert cl-check-type error signal
                                         user-error warn)))
            'font-lock-warning-face)
           ((and function-position
                 symbol
                 (or (special-form-p symbol) (macrop symbol))
                 (not (get symbol 'no-font-lock-keyword)))
            'font-lock-keyword-face)
           (t 'default))))
    (treesit-fontify-with-override
     (treesit-node-start node) (treesit-node-end node)
     face override start end)))

(defun suderman--nix-fontify-org-heading (node override start end &rest _)
  "Fontify Org heading NODE according to its outline level."
  (let* ((stars (treesit-node-child (treesit-node-parent node) 0 t))
         (level (min 8 (- (treesit-node-end stars)
                          (treesit-node-start stars)))))
    (suderman--nix-fontify-included-ranges
     node (intern (format "org-level-%d" level)) override start end)))

(defun suderman--nix-fontify-org-indented-heading
    (node override start end &rest _)
  "Fontify indented Org headings that the grammar parses as paragraphs."
  (let* ((parent (treesit-node-parent node))
         (bullet (and (equal (treesit-node-type parent) "listitem")
                      (treesit-node-child parent 0 t)))
         (stars (if (and bullet
                         (string-match-p "\\`\\*+\\'" (treesit-node-text bullet t)))
                    (treesit-node-text bullet t)
                  (when (string-match "\\`\\(\\*+\\) " (treesit-node-text node t))
                    (match-string 1 (treesit-node-text node t))))))
    (when stars
      (suderman--nix-fontify-included-ranges
       node (intern (format "org-level-%d" (min 8 (length stars))))
       override start end))))

(defun suderman--nix-fontify-org-verbatim (node override start end &rest _)
  "Fontify Org verbatim expressions in NODE."
  (when (string-match "\\`=[^=\n]+=" (treesit-node-text node t))
    (let ((verbatim-end (+ (treesit-node-start node) (match-end 0))))
      (dolist (range (treesit-parser-included-ranges (treesit-node-parser node)))
        (when (< (max (treesit-node-start node) (car range))
                 (min verbatim-end (cdr range)))
          (treesit-fontify-with-override
           (max (treesit-node-start node) (car range))
           (min verbatim-end (cdr range))
           'org-verbatim override start end))))))

(defun suderman/nix-embedded-language (node)
  "Return the supported language named by Nix comment NODE."
  (let ((language
         (intern-soft
          (string-trim
           (string-remove-prefix "#" (treesit-node-text node t))))))
    (when (eq language 'sh)
      (setq language 'bash))
    (and (memq language suderman/nix-embedded-languages)
         (treesit-language-available-p language)
         language)))

(defun suderman--nix-embedded-ranges (node offset)
  "Return all string fragments in NODE as one range group using OFFSET."
  (treesit-query-range
   node '((string_fragment) @content) nil nil offset))

(defun suderman--nix-embedded-query-source (query)
  "Make string captures in compiled QUERY respect included ranges."
  (let ((source (treesit-query-source query)))
    (cl-labels ((replace-capture
                 (form)
                 (cond
                  ((eq form '@font-lock-string-face)
                   '@suderman--nix-fontify-embedded-string)
                  ((consp form)
                   (cons (replace-capture (car form))
                         (replace-capture (cdr form))))
                  ((vectorp form)
                   (apply #'vector (mapcar #'replace-capture form)))
                  ((stringp form)
                   (string-replace
                    "@font-lock-string-face"
                    "@suderman--nix-fontify-embedded-string"
                    form))
                  (t form))))
      (replace-capture source))))

(defun suderman/nix-language-at-point (position)
  "Return the Tree-sitter language at POSITION in a Nix buffer."
  (let ((node (treesit-node-at position 'nix)))
    (while (and node (not (equal (treesit-node-type node) "interpolation")))
      (setq node (treesit-node-parent node)))
    (if node
        'nix
      (treesit-language-at-point-default position))))

(defvar suderman/nix--embedded-font-lock-cache nil
  "Cached compiled font-lock settings for embedded languages in Nix strings.")

(defun suderman/nix-embedded-font-lock-settings ()
  "Return font-lock settings for supported languages in Nix strings."
  (or suderman/nix--embedded-font-lock-cache
      (setq suderman/nix--embedded-font-lock-cache
            (progn
              (require 'html-ts-mode)
              (require 'lua-ts-mode)
              (require 'python)
              (require 'sh-script)
              (let* ((elisp-query
                      (with-temp-buffer
                        (insert-file-contents
                         (expand-file-name "assets/elisp-highlights.scm"
                                           user-emacs-directory))
                        (buffer-string)))
                     (settings
                      `((bash . ,(symbol-value 'sh-mode--treesit-settings))
                        (elisp . ,(and (treesit-language-available-p 'elisp)
                                       (treesit-font-lock-rules
                                        :language 'elisp
                                        :feature 'embedded
                                        :override t
                                        elisp-query)))
                        (html . ,(symbol-value 'html-ts-mode--font-lock-settings))
                        (lua . ,(symbol-value 'lua-ts--font-lock-settings))
                        (org . ,(and (treesit-language-available-p 'org)
                                     (treesit-font-lock-rules
                                      :language 'org
                                      :feature 'embedded
                                      :override t
                                      '((headline (item) @suderman--nix-fontify-org-heading)
                                        (paragraph) @suderman--nix-fontify-org-indented-heading
                                        (bullet) @font-lock-builtin-face
                                        (link_desc) @org-link
                                        (expr) @suderman--nix-fontify-org-verbatim))))
                        (python . ,(symbol-value 'python--treesit-settings)))))
                ;; Rules need their grammar to compile; Android may lack some.
                (cl-mapcan
                 (lambda (entry)
                   (when (treesit-language-available-p (car entry))
                     (append
                      (treesit-font-lock-rules
                       :language (car entry)
                       :feature 'embedded
                       :override t
                       '((_) @suderman--nix-fontify-embedded-default))
                      (cl-mapcan
                       (lambda (setting)
                         (treesit-font-lock-rules
                          :language (car entry)
                          :feature 'embedded
                          :override t
                          (suderman--nix-embedded-query-source
                           (treesit-font-lock-setting-query setting))))
                       (cdr entry)))))
                 settings))))))

(defun suderman/nix-embedded-languages-setup ()
  "Fontify Nix indented strings according to the preceding comment."
  (setq-local treesit-font-lock-level 4)
  (unless (memq 'embedded (apply #'append treesit-font-lock-feature-list))
    (setq-local treesit-primary-parser
                (or treesit-primary-parser (car (treesit-parser-list))))
    (setq-local treesit-range-settings
                (treesit-range-rules
                 :embed #'suderman/nix-embedded-language
                 :host 'nix
                 :local t
                 :range-fn #'suderman--nix-embedded-ranges
                 "((comment) @language
                    .
                    (indented_string_expression) @content)"))
    (setq-local treesit-language-at-point-function
                #'suderman/nix-language-at-point)
    (setq-local treesit-font-lock-settings
                (append treesit-font-lock-settings
                        (suderman/nix-embedded-font-lock-settings)))
    (setq-local treesit-font-lock-feature-list
                (treesit-merge-font-lock-feature-list
                 treesit-font-lock-feature-list '((embedded))))
    (treesit-update-ranges)
    (treesit-font-lock-recompute-features)
    (font-lock-flush)))

(defun suderman/nix-folding-setup ()
  "Fold Nix brackets and indented strings by their tree-sitter nodes.
The mode defines no tree-sitter `list' thing, so Hideshow paired brackets
by syntax, including those in shell code inside indented strings."
  (setq-local treesit-thing-settings (copy-tree treesit-thing-settings))
  (push `(list ,(rx bos (or "attrset_expression" "rec_attrset_expression"
                            "list_expression" "parenthesized_expression"
                            "formals" "indented_string_expression")
                   eos))
        (alist-get 'nix treesit-thing-settings))
  ;; What `treesit-major-mode-setup' sets when a mode defines `list'.
  (setq-local forward-list-function #'treesit-forward-list
              hs-c-start-regexp nil
              hs-block-start-regexp nil
              hs-block-end-regexp #'treesit-hs-block-end
              hs-forward-sexp-function #'forward-list
              hs-find-block-beginning-function #'treesit-hs-find-block-beginning
              hs-find-next-block-function #'treesit-hs-find-next-block
              hs-looking-at-block-start-predicate
              #'treesit-hs-looking-at-block-start-p
              hs-inside-comment-predicate #'treesit-hs-inside-comment-p))

(use-package nix-ts-mode
  :mode "\\.nix\\'"
  :hook ((nix-ts-mode . suderman/nix-embedded-languages-setup)
         (nix-ts-mode . suderman/nix-folding-setup)))

(provide 'suderman-nix)
;;; suderman-nix.el ends here
