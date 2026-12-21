;;; suderman-org-test.el --- Org workflow and export checks -*- lexical-binding: t; -*-

;;; Commentary:
;; Tests for custom behavior with enough moving parts to merit a safety net.

;;; Code:

(require 'ert)
(require 'org-agenda)
(require 'org-archive)
(require 'suderman-org)

;; Agenda discovery

(ert-deftest suderman/org-discovers-active-work-files-recursively ()
  (let* ((work (make-temp-file "suderman-org-work-" t))
         (nonfiction (expand-file-name "nonfiction" work))
         (project (expand-file-name "beefresearch" nonfiction))
         (task (expand-file-name "2026-09-14-economic-value-of-feeds" project))
         (archive (expand-file-name "archive" nonfiction))
         (suderman (expand-file-name "suderman" work)))
    (unwind-protect
        (progn
          (dolist (directory (list task
                                   (expand-file-name "archive/2025" task)
                                   (expand-file-name ".hidden" task)
                                   (expand-file-name "gta" archive)
                                   (expand-file-name "upick" nonfiction)
                                   (expand-file-name "not-a-file.org" nonfiction)
                                   (expand-file-name ".secret" nonfiction)
                                   (expand-file-name ".hidden" work)
                                   (expand-file-name "emacs" suderman)))
            (make-directory directory t))
          (dolist (file (list (expand-file-name "overview.org" work)
                              (expand-file-name "bcrc.org" nonfiction)
                              (expand-file-name "archive.org" nonfiction)
                              (expand-file-name "gta/gta.org" archive)
                              (expand-file-name ".private.org" nonfiction)
                              (expand-file-name "beefresearch.org" project)
                              (expand-file-name "quote-review.org" task)
                              (expand-file-name "archive.org" project)
                              (expand-file-name "trash.org" project)
                              (expand-file-name "archive/2025/old.org" task)
                              (expand-file-name ".hidden/notes.org" task)
                              (expand-file-name ".private.org" task)
                              (expand-file-name "hyprland.org"
                                                (expand-file-name "emacs" suderman))
                              (expand-file-name "notes.org"
                                                (expand-file-name "upick" nonfiction))
                              (expand-file-name ".secret.org"
                                                (expand-file-name ".secret" nonfiction))
                              (expand-file-name "client.org"
                                                (expand-file-name ".hidden" work))
                              (expand-file-name "davy.org" suderman)
                              (expand-file-name "emacs.org"
                                                (expand-file-name "emacs" suderman))))
            (with-temp-file file))
          (should
           (equal (suderman/org-work-agenda-files work)
                  (list (expand-file-name "bcrc.org" nonfiction)
                        (expand-file-name "quote-review.org" task)
                        (expand-file-name "beefresearch.org" project)
                        (expand-file-name "upick/notes.org" nonfiction)
                        (expand-file-name "overview.org" work)
                        (expand-file-name "davy.org" suderman)
                        (expand-file-name "emacs/emacs.org" suderman)
                        (expand-file-name "emacs/hyprland.org" suderman))))
          (should-not
           (suderman/org-work-agenda-files
            (expand-file-name "missing" work))))
      (delete-directory work t))))

(ert-deftest suderman/org-builds-context-and-refile-file-lists ()
  (let* ((org-directory (make-temp-file "suderman-org-contexts-" t))
         (life (expand-file-name "life/kids.org" org-directory))
         (finance (expand-file-name "finance/finance.org" org-directory))
         (notes (expand-file-name "notes/reference.org" org-directory))
         (calendar (expand-file-name "calendar/import.org" org-directory))
         (client (expand-file-name "work/acme/acme.org" org-directory))
         (project (expand-file-name "work/acme/widget/widget.org" org-directory))
         (sibling (expand-file-name "work/acme/widget/extra.org" org-directory))
         (nested (expand-file-name "work/acme/widget/task/notes.org" org-directory))
         (inbox (expand-file-name "inbox.org" org-directory))
         (todo (expand-file-name "todo.org" org-directory))
         (routines (expand-file-name "routines.org" org-directory))
         (draft (expand-file-name "draft.org" org-directory))
         (archive (expand-file-name "notes/archive.org" org-directory))
         (nested-personal (mapcar (lambda (file) (expand-file-name file org-directory))
                                  '("life/nested/notes.org"
                                    "finance/inbox/notes.org"
                                    "notes/nested/notes.org"
                                    "calendar/nested/notes.org")))
         (contexts (list life finance notes client sibling nested project))
         (destinations (cons todo contexts)))
    (unwind-protect
        (progn
          (dolist (directory (list (file-name-directory life)
                                   (file-name-directory notes)
                                   (file-name-directory calendar)
                                   (file-name-directory nested)))
            (make-directory directory t))
          (dolist (file (append (list inbox todo routines draft calendar archive)
                                contexts nested-personal))
            (make-directory (file-name-directory file) t)
            (with-temp-file file))
          (should (equal (suderman/org-context-files) contexts))
          (should (equal (suderman/org-agenda-files)
                         (append (list inbox todo
                                       (expand-file-name "asana.org" org-directory)
                                       calendar)
                                 contexts)))
          (with-temp-buffer
            (setq buffer-file-name inbox)
            (should (equal (suderman/org-refile-files) destinations))
            ;; routines.org left the refile targets on 2026-10-16.
            (should-not (member routines (suderman/org-refile-files))))
          (with-temp-buffer
            (setq buffer-file-name draft)
            (should (equal (suderman/org-refile-files)
                           (cons draft destinations))))
          (dolist (excluded (list inbox calendar archive))
            (with-temp-buffer
              (setq buffer-file-name excluded)
              (should-not (member excluded (suderman/org-refile-files)))))
          (should (cl-every #'file-regular-p destinations)))
      (delete-directory org-directory t))))

(ert-deftest suderman/org-agenda-active-files-prunes-inactive-work-files ()
  (let* ((org-directory (make-temp-file "suderman-org-active-" t))
         (todo-file (expand-file-name "todo.org" org-directory))
         (active-work (expand-file-name "work/suderman/app/app.org" org-directory))
         (date-work (expand-file-name "work/suderman/app/2026-10-01-x/meet.org" org-directory))
         (notes-work (expand-file-name "work/suderman/app/2026-10-01-x/brief.org" org-directory))
         (dirty-work (expand-file-name "work/suderman/app/2026-10-01-x/draft.org" org-directory))
         dirty-buf)
    (unwind-protect
        (progn
          (make-directory (file-name-directory date-work) t)
          (with-temp-file todo-file (insert "* Plain\n"))
          (with-temp-file active-work (insert "* TODO Ship it\n"))
          (with-temp-file date-work (insert "* Meeting\n<2026-10-05 Mon>\n"))
          (with-temp-file notes-work (insert "* Reference notes only\n"))
          (with-temp-file dirty-work (insert "* Notes\n"))
          (setq dirty-buf (find-file-noselect dirty-work))
          (with-current-buffer dirty-buf
            (goto-char (point-max))
            (insert "* TODO Unsaved task\n"))
          (let* ((all (list todo-file active-work date-work notes-work dirty-work))
                 (active (suderman/org-agenda-active-files all)))
            (should (member todo-file active))
            (should (member active-work active))
            (should (member date-work active))
            (should (member dirty-work active))
            (should-not (member notes-work active)))
          ;; Caller-supplied lists without work/ files pass through untouched.
          (let ((custom (list todo-file)))
            (should (equal (suderman/org-agenda-active-files custom) custom))))
      (when (buffer-live-p dirty-buf)
        (with-current-buffer dirty-buf (set-buffer-modified-p nil))
        (kill-buffer dirty-buf))
      (delete-directory org-directory t))))

(ert-deftest suderman/org-asana-track-creates-one-project-heading ()
  (let* ((org-directory (make-temp-file "suderman-org-asana-" t))
         (asana (expand-file-name "asana.org" org-directory))
         (project (expand-file-name "work/acme/widget/widget.org" org-directory))
         (client (expand-file-name "work/acme/acme.org" org-directory))
         (sibling (expand-file-name "work/acme/widget/extra.org" org-directory))
         (noncanonical (expand-file-name "work/acme/other/notes.org" org-directory))
         (nested (expand-file-name "work/acme/widget/task/task.org" org-directory))
         (prompts 0))
    (unwind-protect
        (progn
          (make-directory (file-name-directory project) t)
          (with-temp-file client)
          (dolist (file (list sibling noncanonical nested))
            (make-directory (file-name-directory file) t)
            (with-temp-file file
              (insert "* Existing link outside a canonical project file\n"
                      "[[id:asana-42][Asana task]]\n")))
          (with-temp-file project
            (insert "#+TITLE: Widget\n\n* TODO Older task\n"))
          (with-temp-file asana
            (insert "* TODO Site > Fix form\n:PROPERTIES:\n:ID: asana-42\n"
                    ":ASANA_ID: 42\n:END:\nProject: Site\n"))
          (cl-letf (((symbol-function 'completing-read)
                     (lambda (_prompt names &rest _)
                       (setq prompts (1+ prompts))
                       (should (equal (mapcar #'car names) '("acme/widget/")))
                       "acme/widget/")))
            (dotimes (_ 2)
              (with-current-buffer (find-file-noselect asana)
                (goto-char (point-min))
                (suderman/org-asana-track))))
          (should (= prompts 1))
          (with-current-buffer (find-buffer-visiting project)
            (should (looking-at-p "\\* Fix form :asana:$"))
            (should (equal (buffer-string)
                           (concat "#+TITLE: Widget\n\n* Fix form :asana:\n"
                                   "[[id:asana-42][Asana task]]\n\n"
                                   "* TODO Older task\n")))))
      (dolist (file (list asana project))
        (when-let* ((buffer (find-buffer-visiting file)))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory org-directory t))))

(ert-deftest suderman/org-asana-delegate-adds-a-todo-step ()
  (let* ((org-directory (make-temp-file "suderman-org-asana-" t))
         (asana (expand-file-name "asana.org" org-directory))
         (project (expand-file-name "work/acme/widget/widget.org" org-directory)))
    (unwind-protect
        (progn
          (make-directory (file-name-directory project) t)
          (with-temp-file project
            (insert "#+TITLE: Widget\n\n* Fix form :asana:\n"
                    "[[id:asana-42][Asana task]]\n\n* TODO Older task\n"))
          (with-temp-file asana
            (insert "* TODO Fix form\n:PROPERTIES:\n:ASANA_ID: 42\n:END:\n"))
          (with-current-buffer (find-file-noselect asana)
            (suderman/org-asana-delegate))
          (with-current-buffer (find-buffer-visiting project)
            (should (looking-at-p "\n\n\\* TODO Older"))
            (should (equal (buffer-string)
                           (concat "#+TITLE: Widget\n\n* Fix form :asana:\n"
                                   "[[id:asana-42][Asana task]]\n\n"
                                   "** TODO Fix form :kit:\n\n\n"
                                   "* TODO Older task\n")))))
      (dolist (file (list asana project))
        (when-let* ((buffer (find-buffer-visiting file)))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory org-directory t))))

(ert-deftest suderman/org-excludes-archive-files-and-directories ()
  (let* ((directory (make-temp-file "suderman-org-files-" t))
         (active (expand-file-name "active.org" directory))
         (archive-file (expand-file-name "archive.org" directory))
         (archive-directory (expand-file-name "archive" directory))
         (archived (expand-file-name "client.org" archive-directory)))
    (unwind-protect
        (progn
          (make-directory archive-directory)
          (dolist (file (list active archive-file archived))
            (with-temp-file file))
          (should (equal (suderman/org--direct-org-files directory)
                         (list active)))
          (should-not (suderman/org--direct-org-files archive-directory)))
      (delete-directory directory t))))


;; Archiving and synced files

(ert-deftest suderman/org-archive-cuts-only-the-current-subtree ()
  (dolist (case '(("* TODO Parent\nBody\n** Notes\n*** Details\nChild body\n"
                   "Body" "Parent" nil)
                  ("* PROG Parent\n** Notes\n*** Details\nChild body\n"
                   "Child body" "Details" t)
                  ("* TODO Parent\n** TODO Child\nChild body\n"
                   "Child body" "Child" nil)
                  ("* DONE Parent\n** Notes\nChild body\n"
                   "Child body" "Notes" nil)
                  ("* TODO Parent\nBody\n"
                   "Parent" "Parent" nil)
                  ("* TODO Parent\nBody\n"
                   "Body" "Parent" nil t)))
    (let* ((directory (make-temp-file "suderman-org-archive-task-" t))
           (source (expand-file-name "tasks.org" directory))
           (archive (expand-file-name "archive.org" directory))
           (org-archive-location "archive.org::")
           (transient-mark-mode t)
           (org-loop-over-headlines-in-active-region t))
      (unwind-protect
          (progn
            (with-temp-file source
              (insert (nth 0 case) "* TODO Keep\nKeep body\n"))
            (with-current-buffer (find-file-noselect source)
              (goto-char (point-min))
              (search-forward (nth 1 case))
              (when (nth 3 case)
                ;; The enclosing task can be outside the accessible text.
                (narrow-to-region (line-beginning-position) (line-end-position)))
              (when (nth 4 case)
                (set-mark (point-max))
                (setq mark-active t))
              (call-interactively #'suderman/org-archive)
              (widen)
              (goto-char (point-min))
              (should-not (search-forward (nth 2 case) nil t))
              (goto-char (point-min))
              (should (search-forward "TODO Keep" nil t))
              (when (member (nth 2 case) '("Child" "Details" "Notes"))
                (goto-char (point-min))
                (should (search-forward "Parent" nil t))))
            (with-current-buffer (find-buffer-visiting archive)
              (goto-char (point-min))
              (should (search-forward (nth 2 case) nil t))
              (should (search-forward "ARCHIVE_FILE" nil t))
              (should-not (search-forward "TODO Keep" nil t))))
        (dolist (file (list source archive))
          (when-let* ((buffer (find-buffer-visiting file)))
            (with-current-buffer buffer (set-buffer-modified-p nil))
            (kill-buffer buffer)))
        (delete-directory directory t)))))

(ert-deftest suderman/org-archive-refuses-to-archive-before-first-heading ()
  (dolist (text '("Before first heading\n* TODO Later\n"))
    (with-temp-buffer
      (insert text)
      (org-mode)
      (goto-char (if (string-prefix-p "Before" text) (point-min) (point-max)))
      (let ((position (point)))
        (should-error (suderman/org-archive) :type 'user-error)
        (should (= (point) position))
        (should (equal (buffer-string) text))))))

(ert-deftest suderman/org-agenda-archive-removes-only-the-selected-subtree ()
  (let* ((directory (make-temp-file "suderman-agenda-archive-task-" t))
         (source (expand-file-name "tasks.org" directory))
         (archive (expand-file-name "archive.org" directory))
         (org-agenda-files (list source))
         (org-agenda-buffer-name "*Agenda archive task test*")
         (org-agenda-start-day "2026-09-29")
         (org-archive-location "archive.org::"))
    (unwind-protect
        (save-window-excursion
          (with-temp-file source
            (insert "* TODO Parent\n** Note\n<2026-09-29 Tue>\nBody\n"
                    "* TODO Keep\n* Plain\n<2026-09-29 Tue>\n"))
          (suderman/org-dashboard)
          (goto-char (point-min))
          (search-forward "Plain")
          (suderman/org-archive)
          (should-not (string-match-p "Plain" (buffer-string)))
          (goto-char (point-min))
          (search-forward "Note")
          (suderman/org-archive)
          (should-not (string-match-p "Note" (buffer-string)))
          (should (string-match-p "Parent" (buffer-string)))
          (should (string-match-p "Keep" (buffer-string)))
          (with-current-buffer (find-file-noselect source)
            (should-not (string-match-p "Note" (buffer-string)))
            (should (string-match-p "Parent" (buffer-string)))
            (should (string-match-p "TODO Keep" (buffer-string)))))
      (when-let* ((buffer (get-buffer org-agenda-buffer-name)))
        (kill-buffer buffer))
      (dolist (file (list source archive))
        (when-let* ((buffer (find-buffer-visiting file)))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory directory t))))

(ert-deftest suderman/org-bulk-archive-saves-only-current-buffer-completed-trees ()
  (let* ((directory (make-temp-file "suderman-org-bulk-" t))
         (first (expand-file-name "first.org" directory))
         (second (expand-file-name "second.org" directory))
         (archive (expand-file-name "archive.org" directory))
         (override (expand-file-name "special.org" directory))
         (org-agenda-files (list first second))
         (org-archive-location "archive.org::")
         (org-archive-file-header-format nil)
         refreshed)
    (unwind-protect
        (progn
          (with-temp-file first
            (insert "#+TODO: TODO | DONE CLOSED\n"
                    "* DONE Finished parent\n** DONE Finished child\n"
                    "* DONE Mixed parent\n** TODO Still open\n"
                    "** DONE Finished under mixed parent\n"
                    "* TODO Keep working\n"
                    "* CLOSED Special\n:PROPERTIES:\n"
                    ":ARCHIVE: special.org::\n:END:\n"))
          (with-temp-file second
            (insert "* DONE Special\n:PROPERTIES:\n"
                    ":ARCHIVE: special.org::\n:END:\n"))
          (with-current-buffer (find-file-noselect first)
            (goto-char (point-min))
            (re-search-forward "^\\* DONE")
            (org-narrow-to-subtree)
            (cl-letf (((symbol-function 'yes-or-no-p)
                       (lambda (&rest _) (error "Batch archiving prompted")))
                      ((symbol-function 'org-agenda-maybe-redo)
                       (lambda () (setq refreshed t))))
              (should (= (suderman/org-archive-done) 3))))
          (should refreshed)
          (should (string-match-p "Still open"
                                  (with-temp-buffer
                                    (insert-file-contents first)
                                    (buffer-string))))
          (should-not (string-match-p "Finished parent"
                                      (with-temp-buffer
                                        (insert-file-contents first)
                                        (buffer-string))))
          (with-temp-buffer
            (insert-file-contents archive)
            (should (search-forward "Finished parent" nil t))
            (should (search-forward "Finished child" nil t))
            (should (search-forward "Finished under mixed parent" nil t)))
          (with-temp-buffer
            (insert-file-contents override)
            (should (search-forward "Special" nil t))
            (should (search-forward "ARCHIVE_FILE" nil t)))
          (with-temp-buffer
            (insert-file-contents second)
            (should (equal (buffer-string)
                           "* DONE Special\n:PROPERTIES:\n:ARCHIVE: special.org::\n:END:\n")))
          (with-current-buffer (find-file-noselect first)
            (should (= (suderman/org-archive-done) 0))))
      (dolist (file (list first second archive override))
        (when-let* ((buffer (find-buffer-visiting file)))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory directory t))))

(ert-deftest suderman/org-bulk-archive-confirms-or-accepts-prefix ()
  (let* ((directory (make-temp-file "suderman-org-confirm-" t))
         (source (expand-file-name "tasks.org" directory))
         (org-agenda-files (list source))
         (org-archive-location "archive.org::")
         (org-archive-file-header-format nil)
         (noninteractive nil)
         asked)
    (unwind-protect
        (progn
          (with-temp-file source (insert "* DONE Finished\n"))
          (with-current-buffer (find-file-noselect source)
            (cl-letf (((symbol-function 'yes-or-no-p)
                       (lambda (_prompt) (setq asked t) nil)))
              (should (= (call-interactively #'suderman/org-archive-done) 0))
              (should asked)
              (should (= (let ((current-prefix-arg '(4)))
                           (call-interactively #'suderman/org-archive-done))
                         1))))
          (should (file-exists-p (expand-file-name "archive.org" directory))))
      (dolist (file (list source (expand-file-name "archive.org" directory)))
        (when-let* ((buffer (find-buffer-visiting file)))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory directory t))))

(ert-deftest suderman/org-bulk-archive-honors-minimum-age-and-dry-run ()
  (let* ((directory (make-temp-file "suderman-org-age-" t))
         (source (expand-file-name "tasks.org" directory))
         (archive (expand-file-name "archive.org" directory))
         (org-agenda-files (list source))
         (org-archive-location "archive.org::")
         (org-archive-file-header-format nil)
         (closed (lambda (days)
                   (format-time-string
                    "CLOSED: [%Y-%m-%d %a %H:%M]"
                    (time-subtract nil (days-to-time days)))))
         original)
    (unwind-protect
        (progn
          (with-temp-file source
            (insert "* DONE Old\n" (funcall closed 30) "\n"
                    "* DONE Recent\n" (funcall closed 2) "\n"
                    "* DONE Never closed\n"
                    "* DONE Recent parent\n" (funcall closed 2) "\n"
                    "** DONE Old child\n" (funcall closed 30) "\n"))
          (setq original (with-temp-buffer
                           (insert-file-contents source)
                           (buffer-string)))
          (with-current-buffer (find-file-noselect source)
            (let ((report (with-output-to-string
                            (should (= (suderman/org-archive-done t 14 t) 1)))))
              (should (string-match-p ": Old$" report))
              (should-not (string-match-p "Recent\\|Never" report)))
            (should-not (file-exists-p archive))
            (should (equal (buffer-string) original))
            (should (= (suderman/org-archive-done t 14) 1)))
          (with-temp-buffer
            (insert-file-contents source)
            (should-not (search-forward "* DONE Old\n" nil t))
            (dolist (kept '("Recent" "Never closed" "Recent parent" "Old child"))
              (goto-char (point-min))
              (should (search-forward kept nil t))))
          (with-temp-buffer
            (insert-file-contents archive)
            (should (search-forward "Old" nil t))
            (should-not (search-forward "Recent" nil t))))
      (dolist (file (list source archive))
        (when-let* ((buffer (find-buffer-visiting file)))
          (with-current-buffer buffer (set-buffer-modified-p nil))
          (kill-buffer buffer)))
      (delete-directory directory t))))

(ert-deftest suderman/org-auto-saves-only-safe-files-under-org-directory ()
  (let* ((org-directory (make-temp-file "suderman-org-" t))
         (inside (expand-file-name "todo.org" org-directory))
         (outside (make-temp-file "suderman-org-outside-" nil ".org"))
         (current t))
    (unwind-protect
        (cl-letf (((symbol-function 'verify-visited-file-modtime)
                   (lambda (&optional _buffer) current)))
          (with-temp-buffer
            (setq buffer-file-name inside)
            (org-mode)
            (should (suderman/org-auto-save-visited-p))
            (setq current nil)
            (should-not (suderman/org-auto-save-visited-p))
            (setq current t)
            (text-mode)
            (should-not (suderman/org-auto-save-visited-p)))
          (with-temp-buffer
            (setq buffer-file-name outside)
            (org-mode)
            (should-not (suderman/org-auto-save-visited-p))))
      (delete-directory org-directory t)
      (delete-file outside))))

;; Context-sensitive commands

(ert-deftest suderman/org-delete-cuts-one-complete-subtree-to-kill-ring ()
  (let ((kill-ring nil)
        (kill-ring-yank-pointer nil))
    (with-temp-buffer
      (insert "* TODO Discard\nBody\n** Child\nChild body\n* TODO Keep\n")
      (org-mode)
      (goto-char (point-min))
      (search-forward "Body")
      (narrow-to-region (line-beginning-position) (line-end-position))
      (call-interactively #'suderman/org-delete-subtree)
      (widen)
      (should (equal (buffer-string) "* TODO Keep\n"))
      (should (equal (current-kill 0 t)
                     "* TODO Discard\nBody\n** Child\nChild body\n")))
    (with-temp-buffer
      (should-error (suderman/org-delete-subtree) :type 'user-error)
      (should-error (suderman/org-archive-done) :type 'user-error))))

(ert-deftest suderman/org-item-commands-follow-buffer-context ()
  (let (called)
    (cl-letf (((symbol-function 'consult-org-agenda)
               (lambda () (interactive) (setq called 'consult-org-agenda)))
              ((symbol-function 'suderman/org--agenda-archive-task)
               (lambda () (interactive) (setq called 'agenda-archive-task)))
              ((symbol-function 'consult-org-heading)
               (lambda () (interactive) (setq called 'consult-org-heading)))
              ((symbol-function 'org-agenda-deadline)
               (lambda () (interactive) (setq called 'org-agenda-deadline)))
              ((symbol-function 'org-agenda-refile)
               (lambda () (interactive) (setq called 'org-agenda-refile)))
              ((symbol-function 'org-agenda-schedule)
               (lambda () (interactive) (setq called 'org-agenda-schedule)))
              ((symbol-function 'org-agenda-todo)
               (lambda () (interactive) (setq called 'org-agenda-todo)))
              ((symbol-function 'org-agenda-write)
               (lambda () (interactive) (setq called 'org-agenda-write)))
              ((symbol-function 'org-deadline)
               (lambda () (interactive) (setq called 'org-deadline)))
              ((symbol-function 'org-export-dispatch)
               (lambda () (interactive) (setq called 'org-export-dispatch)))
              ((symbol-function 'suderman/org--archive-task)
               (lambda () (interactive) (setq called 'archive-task)))
              ((symbol-function 'org-insert-link)
               (lambda () (interactive) (setq called 'org-insert-link)))
              ((symbol-function 'org-refile)
               (lambda () (interactive) (setq called 'org-refile)))
              ((symbol-function 'org-schedule)
               (lambda () (interactive) (setq called 'org-schedule)))
              ((symbol-function 'org-todo)
               (lambda () (interactive) (setq called 'org-todo)))
              ((symbol-function 'org-todo-list)
               (lambda () (interactive) (setq called 'org-todo-list))))
      (dolist (case '((org-mode suderman/org-archive archive-task)
                      (org-mode suderman/org-deadline org-deadline)
                      (org-mode suderman/org-export org-export-dispatch)
                      (org-mode suderman/org-heading consult-org-heading)
                      (org-mode suderman/org-insert-link org-insert-link)
                      (org-mode suderman/org-refile org-refile)
                      (org-mode suderman/org-schedule org-schedule)
                      (org-mode suderman/org-todo org-todo)
                      (org-agenda-mode suderman/org-archive agenda-archive-task)
                      (org-agenda-mode suderman/org-deadline org-agenda-deadline)
                      (org-agenda-mode suderman/org-export org-agenda-write)
                      (org-agenda-mode suderman/org-heading consult-org-agenda)
                      (org-agenda-mode suderman/org-refile org-agenda-refile)
                      (org-agenda-mode suderman/org-schedule org-agenda-schedule)
                      (org-agenda-mode suderman/org-todo org-agenda-todo)
                      (markdown-ts-mode suderman/org-deadline org-todo-list)
                      (markdown-ts-mode suderman/org-heading consult-org-agenda)
                      (markdown-ts-mode suderman/org-refile org-todo-list)
                      (markdown-ts-mode suderman/org-schedule org-todo-list)
                      (markdown-ts-mode suderman/org-todo org-todo-list)))
        (setq called nil)
        (with-temp-buffer
          (funcall (nth 0 case))
          (call-interactively (nth 1 case)))
        (should (eq called (nth 2 case))))
      (dolist (case '((org-agenda-mode suderman/org-insert-link)
                      (org-agenda-mode suderman/org-toggle-checkbox)
                      (markdown-ts-mode suderman/org-archive)
                      (markdown-ts-mode suderman/org-export)
                      (markdown-ts-mode suderman/org-insert-link)
                      (markdown-ts-mode suderman/org-toggle-checkbox)))
        (with-temp-buffer
          (funcall (nth 0 case))
          (should-error (call-interactively (nth 1 case))
                        :type 'user-error))))))

;; Mouse clicks beside a folded heading can land after its hidden subtree.

(ert-deftest suderman/org-cycle-from-folded-trailing-blank-line ()
  (dolist (text '("* Parent\nBody\n\n* Next\n"
                  "* Parent\nBody\n** Child\nChild body\n\n* Next\n"
                  "* Parent\nBody\n\n"
                  "* Parent\nBody\n"
                  "* Parent\nBody"
                  "* Parent\nBody\n** Child\nChild body\n"))
    (with-temp-buffer
      (insert text)
      (org-mode)
      (org-fold-show-all)
      (goto-char (point-min))
      (org-fold-hide-sublevels 1)
      (goto-char (point-max))
      (if (search-backward "* Next" nil t)
          (forward-line -1)
        ;; A mouse click past the last ellipsis lands before the final newline.
        (when (bolp) (backward-char)))
      (should-not (org-invisible-p))
      (should (org-fold-folded-p (1- (point)) 'outline))
      (let ((org-cycle-emulate-tab t)
            (last-command nil))
        (call-interactively #'org-cycle))
      (should (org-at-heading-p))
      (should (equal (org-get-heading t t t t) "Parent"))
      (should-not (org-fold-folded-p (line-end-position) 'outline))
      (should (equal (buffer-substring-no-properties (point-min) (point-max))
                     text)))))

;; Font-lock regressions

(ert-deftest suderman/org-drawer-blocks-preserve-content-and-folding ()
  (with-temp-buffer
    (insert "* Task\n:PROPERTIES:\n:CREATED: [2026-09-17 Thu]\n:END:\n"
            ":LOGBOOK:\n- Note taken on [2026-09-17 Thu] \\\\\n  Prose with [[https://example.com][a link]].\n:END:\n\nOutside\n")
    (let ((text (buffer-string)))
      (org-mode)
      (org-fold-show-all)
      (set-buffer-modified-p nil)
      (font-lock-ensure)
      (should (equal text (buffer-substring-no-properties (point-min) (point-max))))
      (should-not (buffer-modified-p))
      (dolist (drawer '((":PROPERTIES:" "CREATED")
                       (":LOGBOOK:" "Prose")))
        (goto-char (point-min))
        (search-forward (car drawer))
        (let ((faces (ensure-list (get-text-property (1- (point)) 'face))))
          (should (eq (car faces) 'suderman/org-drawer-label))
          (should-not (memq 'suderman/org-drawer-block faces)))
        (should-not (memq 'suderman/org-drawer-block
                          (ensure-list (get-text-property (point) 'face))))
        (org-fold-hide-drawer-toggle t)
        (search-forward (cadr drawer))
        (should (org-invisible-p (1- (point))))
        (goto-char (point-min))
        (search-forward (car drawer))
        (org-fold-hide-drawer-toggle nil)
        (search-forward (cadr drawer))
        (should-not (org-invisible-p (1- (point))))
        (should (memq 'suderman/org-drawer-block
                      (ensure-list (get-text-property (1- (point)) 'face))))
        (search-forward ":END:")
        (let ((faces (ensure-list (get-text-property (1- (point)) 'face))))
          (should (eq (car faces) 'suderman/org-drawer-label))
          (should-not (memq 'suderman/org-drawer-block faces))))
      (goto-char (point-min))
      (search-forward ":CREATED:")
      (should (memq 'org-special-keyword
                    (ensure-list (get-text-property (1- (point)) 'face))))
      (search-forward "2026-09-17")
      (should (memq 'suderman/org-date-inactive
                    (ensure-list (get-text-property (1- (point)) 'face))))
      (search-forward "a link")
      (should (memq 'org-link (ensure-list (get-text-property (1- (point)) 'face))))
      (search-forward "Outside")
      (should-not (memq 'suderman/org-drawer-block
                        (ensure-list (get-text-property (1- (point)) 'face)))))))

(ert-deftest suderman/org-drawer-blocks-refontify-after-edits ()
  (with-temp-buffer
    (insert "* Task\n:LOGBOOK:\nFirst note\n:END:\nOutside\n")
    (org-mode)
    (org-fold-show-all)
    (font-lock-ensure)
    (goto-char (point-min))
    (search-forward "First")
    (insert " edited")
    (font-lock-ensure (line-beginning-position) (line-end-position))
    (should (memq 'suderman/org-drawer-block
                  (ensure-list (get-text-property (1- (point)) 'face))))
    (search-forward ":END:")
    (delete-region (match-beginning 0) (match-end 0))
    (font-lock-ensure (line-beginning-position) (line-beginning-position 2))
    (goto-char (point-min))
    (search-forward "First")
    (should-not (memq 'suderman/org-drawer-block
                      (ensure-list (get-text-property (1- (point)) 'face)))))
  (with-temp-buffer
    (insert "* Task\n:LOGBOOK:\nNew note\n")
    (org-mode)
    (font-lock-ensure)
    (goto-char (point-max))
    (insert ":END:")
    (font-lock-ensure (line-beginning-position) (point-max))
    (goto-char (point-min))
    (search-forward "New note")
    (should (memq 'suderman/org-drawer-block
                  (ensure-list (get-text-property (1- (point)) 'face))))))

(ert-deftest suderman/org-heading-gap-follows-the-fold ()
  ;; Redisplay asks the predicate, so folding changes the gap, never the text.
  (let ((text (concat "* TODO Task\n** Scope\nBody\n\n** Sessions\n- link\n\n"
                      "* TODO Next\n** Child\n*** TODO Deep\nText\n** Sibling\n"
                      "* Plain\n** People\nText\n\n*** Last\n- item\n\n** Events\n")))
    (with-temp-buffer
      (insert text)
      (org-mode)
      (suderman/org-fontify-heading-gaps (point-min) (point-max))
      (cl-flet ((gap (heading)
                  (goto-char (point-min))
                  (re-search-forward (concat "^" (regexp-quote heading) "$"))
                  (suderman/org-heading-gap-p
                   (seq-find (lambda (overlay)
                               (overlay-get overlay 'suderman/org-heading-gap))
                             (overlays-at (1- (line-beginning-position)))))))
        (org-overview)
        (should-not (gap "* TODO Next"))
        ;; An open task whose last section is folded hides its blank line.
        (goto-char (point-min))
        (suderman/org-show-children)
        (should (gap "* TODO Next"))
        (should-not (gap "** Sessions"))
        ;; Any open heading counts: People shows its folded children.
        (re-search-forward "^\\* Plain$")
        (suderman/org-show-children)
        (re-search-forward "^\\*\\* People$")
        (suderman/org-show-children)
        (should-not (gap "*** Last"))
        (should (gap "** Events"))
        ;; Fully open, the blank line in the file already separates them.
        (org-fold-show-all)
        (should-not (gap "* TODO Next"))
        (should-not (gap "** Child"))
        (should (gap "** Sibling"))
        (should (equal (buffer-substring-no-properties (point-min) (point-max))
                       text))))))

(ert-deftest suderman/org-todo-change-leaves-previous-heading-alone ()
  ;; The fold-arrow change hook once clobbered `replace-match' data,
  ;; upcasing the heading above.
  (with-temp-buffer
    (insert "* Servers :kit:\n** TODO Update\n")
    (org-mode)
    (goto-char (point-min))
    (forward-line 1)
    (org-todo "PROG")
    (should (equal (buffer-substring-no-properties (point-min) (point-max))
                   "* Servers :kit:\n** PROG Update\n"))))

(ert-deftest suderman/org-move-keeps-last-folded-subtree-folded ()
  ;; Org's delayed fold repair reopened the last subtree after moving it up.
  (with-temp-buffer
    (insert "* A\na body\n* B\nb body\n\n\n* Last\n- x\n- y\n")
    (org-mode)
    (org-fold-hide-sublevels 1)
    (goto-char (point-max))
    (backward-char)
    (suderman/org-move #'org-metaup)
    (org-fold-core--process-delayed)
    (should (equal (buffer-substring-no-properties (line-beginning-position)
                                                   (line-end-position))
                   "* Last"))
    (should (org-fold-folded-p (line-end-position) 'outline))))

(ert-deftest suderman/org-move-drags-src-blocks ()
  ;; Babel's M-up and M-down hooks errored on blocks without a session.
  (with-temp-buffer
    (insert "* H\n\n#+begin_src bash\necho\n#+end_src\n\nText.\n\n"
            "#+begin_src css\np {}\n#+end_src\n")
    (org-mode)
    (goto-char (point-min))
    (search-forward "#+begin_src bash")
    (suderman/org-move #'org-metadown)
    (should (string-match-p "Text\\.\n\n#\\+begin_src bash"
                            (buffer-string)))
    (goto-char (point-min))
    (search-forward "p {}")
    (suderman/org-move #'org-metaup)
    (should (string-match-p "Text\\.\n\n#\\+begin_src css\\(.\\|\n\\)*bash"
                            (buffer-string)))))

(ert-deftest suderman/org-demote-shifts-plain-lines ()
  ;; Org's M-right only moved by a word on a plain line.
  (with-temp-buffer
    (insert "* H\nhello world.\nI am Jon.\n")
    (org-mode)
    (org-fold-show-all)
    (search-backward "Jon.")
    (suderman/org-demote)
    (suderman/org-demote)
    (should (equal (buffer-string) "* H\nhello world.\n    I am Jon.\n"))
    (suderman/org-promote)
    (should (equal (buffer-string) "* H\nhello world.\n  I am Jon.\n"))
    (goto-char (point-min))
    (suderman/org-demote)
    (should (equal (buffer-string) "** H\nhello world.\n  I am Jon.\n"))))

(ert-deftest suderman/org-child-block-from-folded-heading-end ()
  ;; A click after a folded heading leaves point at the end of its hidden
  ;; body, where } found the last list item and had no nested item.
  (with-temp-buffer
    (insert "* A\n* Malfoid\nNotes.\n- one\n- two\n* hi\n")
    (org-mode)
    (org-fold-hide-sublevels 1)
    (goto-char (point-min))
    (search-forward "- two")
    (should (org-invisible-p (1- (point))))
    (suderman/meow-child-block)
    (should (looking-at-p "Notes\\."))
    (org-fold-hide-sublevels 1)
    (goto-char (point-min))
    (search-forward "- two")
    (suderman/meow-next-block)
    (should (looking-at-p "\\* hi"))))

(ert-deftest suderman/org-toggle-fold-follows-the-fold ()
  ;; o puts the cursor at the line start when it folds and at the end when
  ;; it opens.  Lines that cannot fold alternate between their ends.
  (with-temp-buffer
    (insert "* A\n* Malfoid\nNotes.\n* hi\n  plain line\n")
    (org-mode)
    (org-fold-show-all)
    (org-fold-hide-sublevels 1)
    (goto-char (point-min))
    (search-forward "Malf")
    (call-interactively #'suderman/org-toggle-fold)
    (should (eolp))
    (should-not (org-fold-folded-p (line-end-position) 'outline))
    (backward-char 3)
    (call-interactively #'suderman/org-toggle-fold)
    (should (bolp))
    (should (org-fold-folded-p (line-end-position) 'outline))
    (forward-char 4)
    (call-interactively #'suderman/org-toggle-fold)
    (should (eolp))
    (should-not (org-fold-folded-p (line-end-position) 'outline))
    (org-fold-show-all)
    (search-forward "plain")
    (call-interactively #'suderman/org-toggle-fold)
    (should (eolp))
    (call-interactively #'suderman/org-toggle-fold)
    (should (looking-at-p "plain line"))
    ;; Mouse clicks call it without BOUNCE and end at the line end.
    (goto-char (point-min))
    (search-forward "Malf")
    (suderman/org-toggle-fold)
    (should (eolp))
    (should (org-fold-folded-p (line-end-position) 'outline))))

(ert-deftest suderman/meow-fold-all-shows-top-level-headings ()
  ;; SPC z folds the whole buffer to its top-level headings.
  (with-temp-buffer
    (insert "* A\na body\n** A1\n* B\n:PROPERTIES:\n:ID: 1\n:END:\n")
    (org-mode)
    (org-fold-show-all)
    (goto-char (point-max))
    (forward-line -2)
    (suderman/meow-fold-all)
    (let (lines)
      (save-excursion
        (goto-char (point-min))
        (while (not (eobp))
          (unless (invisible-p (point))
            (push (buffer-substring-no-properties (point) (line-end-position))
                  lines))
          (forward-line 1)))
      (should (equal (nreverse lines) '("* A" "* B"))))
    ;; Pressed again on a fully folded buffer, it opens all but the drawer.
    (suderman/meow-fold-all)
    (should (equal (mapcar (lambda (range)
                             (buffer-substring-no-properties (car range) (cdr range)))
                           (suderman/meow--hidden-ranges))
                   '("\n:ID: 1\n:END:")))
    (suderman/meow-fold-all)
    ;; Point left the hidden drawer for the heading that shows it.
    (should (equal (buffer-substring-no-properties (line-beginning-position)
                                                   (line-end-position))
                   "* B"))))

(ert-deftest suderman/org-planning-stays-under-a-folded-heading ()
  ;; Org inserts CLOSED where the heading's fold starts, outside the fold.
  (dolist (text '("* TODO empty\n* next\n" "* TODO body\ntext\n** child\n* next\n"))
    (with-temp-buffer
      (insert text)
      (org-mode)
      (org-overview)
      (goto-char (point-min))
      (let ((org-log-done 'time))
        (org-todo "DONE"))
      (forward-line 1)
      (should (looking-at-p "CLOSED:"))
      (should (invisible-p (point)))))
  (with-temp-buffer
    (insert "* TODO open\ntext\n")
    (org-mode)
    (org-fold-show-all)
    (goto-char (point-min))
    (let ((org-log-done 'time))
      (org-todo "DONE"))
    (forward-line 1)
    (should-not (invisible-p (point)))))

(ert-deftest suderman/org-quoted-repeater-does-not-repeat ()
  ;; A date quoted in a drawer once made a one-off review repeat on DONE.
  (with-temp-buffer
    (insert "* TODO once\n:PROPERTIES:\n:NOTE: <2026-12-08 09:00 +1y>\n:END:\n"
            ":LOGBOOK:\n- Note taken on [2026-12-06 Sun 02:00] \\\\\n"
            "  <2026-12-15 Tue +1w>\n:END:\n"
            "* TODO weekly\nSCHEDULED: <2026-10-01 Thu +1w>\n"
            ":PROPERTIES:\n:NOTE: <2026-09-24 Thu +1w>\n:END:\n")
    (org-mode)
    (let ((org-log-done 'time) (org-log-repeat nil) (org-todo-repeat-to-state nil))
      (goto-char (point-min))
      (org-todo "DONE")
      (should (looking-at-p "\\* DONE once"))
      (should (search-forward "<2026-12-08 09:00 +1y>" nil t))
      (should (search-forward "<2026-12-15 Tue +1w>" nil t))
      (re-search-forward "^\\* TODO weekly")
      (org-todo "DONE")
      (forward-line 0)
      (should (looking-at-p "\\* TODO weekly"))
      (should (search-forward "<2026-10-08 Thu +1w>" nil t))
      (should (search-forward "<2026-09-24 Thu +1w>" nil t)))))

(ert-deftest suderman/org-toggle-formatting-restores-font-lock ()
  (should-not jit-lock-defer-time)
  (let ((noninteractive nil)
        (buf (generate-new-buffer "suderman-org-format-test")))
    (unwind-protect
        (with-current-buffer buf
          (insert "* TODO Heading\nBody with *bold* text.\n")
          (org-mode)
          (font-lock-mode -1)
          (should-not font-lock-mode)
          (suderman/org-toggle-formatting)
          (should font-lock-mode)
          (goto-char (point-min))
          (search-forward "TODO")
          (should (get-text-property (1- (point)) 'face))
          (suderman/org-toggle-formatting)
          (should font-lock-mode)
          (goto-char (point-min))
          (search-forward "TODO")
          (should (get-text-property (1- (point)) 'face)))
      (when (buffer-live-p buf) (kill-buffer buf)))))

(ert-deftest suderman/indirect-org-buffer-refontifies-after-base-revert ()
  (let* ((noninteractive nil)
         (file (make-temp-file "suderman-indirect-" nil ".org"))
         (base (find-file-noselect file))
         (indirect nil))
    (unwind-protect
        (progn
          (with-current-buffer base
            (insert "* TODO Task\nBody line.\n")
            (save-buffer)
            (font-lock-mode 1)
            (font-lock-ensure))
          (setq indirect (make-indirect-buffer base "suderman-indirect [June]" t))
          (with-current-buffer indirect
            (font-lock-mode -1))
          (with-current-buffer base
            (revert-buffer t t t))
          (with-current-buffer indirect
            (should font-lock-mode)
            (font-lock-ensure (point-min) (point-max))
            (goto-char (point-min))
            (search-forward "TODO")
            (should (get-text-property (1- (point)) 'face))))
      (when (buffer-live-p indirect) (kill-buffer indirect))
      (when (buffer-live-p base) (kill-buffer base))
      (delete-file file))))

(ert-deftest suderman/org-return-follows-links-and-keeps-normal-elsewhere ()
  (with-temp-buffer
    (insert "See [[https://example.com][example]] here.\n")
    (org-mode)
    (let (opened inserted)
      (cl-letf (((symbol-function 'org-open-at-point) (lambda (&rest _) (setq opened t)))
                ((symbol-function 'suderman/meow-insert) (lambda () (setq inserted t))))
        (let ((meow-normal-mode t))
          (goto-char (point-min))
          (search-forward "examp")
          (suderman/org-return)
          (should opened)
          (should-not inserted)
          ;; Outside the link, RET keeps normal newline + Insert behavior.
          (setq opened nil inserted nil)
          (search-forward "here.")
          (suderman/org-return)
          (should-not opened)
          (should inserted)
          ;; With prefix arg on a link, RET does not follow the link.
          (setq opened nil inserted nil)
          (goto-char (point-min))
          (search-forward "examp")
          (let ((current-prefix-arg '(4)))
            (suderman/org-return))
          (should-not opened)
          (should inserted))))))

(ert-deftest suderman/meow-return-in-org-follows-and-enters-headings ()
  (with-temp-buffer
    (insert "* Heading with [[https://example.com][link]]\n"
            ":PROPERTIES:\n:ID: h1\n:END:\n"
            "Body line.\n"
            "* Empty heading\n"
            ":PROPERTIES:\n:ID: h2\n:END:\n"
            "* Sibling\n")
    (org-mode)
    (let ((original (buffer-string))
          opened inserted)
      (cl-letf (((symbol-function 'org-open-at-point) (lambda (&rest _) (setq opened t)))
                ((symbol-function 'suderman/meow-insert) (lambda () (setq inserted t))))
        (let ((meow-normal-mode t))
          ;; Keybindings resolve as expected in Normal vs Insert.
          (should (eq (key-binding (kbd "RET")) #'suderman/meow-return))
          (should (eq (key-binding (kbd "C-o")) #'suderman/org-open-below))
          (let ((meow-normal-mode nil))
            (should (eq (key-binding (kbd "RET")) #'suderman/org-return)))
          ;; Fold first heading, then RET on link inside it follows link.
          (goto-char (point-min))
          (org-fold-hide-subtree)
          (search-forward "li")
          (suderman/meow-return)
          (should opened)
          (should (equal (buffer-string) original))
          (should-not inserted)
          ;; RET on heading text unfolds and lands at start of body after drawers.
          (setq opened nil)
          (goto-char (point-min))
          (search-forward "Head")
          (suderman/meow-return)
          (should-not opened)
          (should-not inserted)
          (should (equal (buffer-string) original))
          (should (looking-at-p "Body line\\."))
          (should-not (invisible-p (point)))
          ;; RET on plain body text is a no-op.
          (let ((body-pos (point)))
            (suderman/meow-return)
            (should (= (point) body-pos))
            (should (equal (buffer-string) original))
            (should-not inserted))
          ;; RET on a heading with no body before its sibling stays on the heading.
          (goto-char (point-min))
          (search-forward "* Empty")
          (beginning-of-line)
          (org-fold-hide-subtree)
          (suderman/meow-return)
          (should (looking-at-p "\\* Empty heading"))
          (should (equal (buffer-string) original))
          (should-not inserted))))))

(ert-deftest suderman/org-open-below-skips-drawers-and-continues-lists ()
  (with-temp-buffer
    (insert "* Heading\n:PROPERTIES:\n:ID: h1\n:END:\nBody.\n- First item\n")
    (org-mode)
    (let (inserted)
      (cl-letf (((symbol-function 'suderman/meow-insert) (lambda () (setq inserted t))))
        (let ((meow-normal-mode t))
          (goto-char (point-min))
          (suderman/org-open-below)
          (should inserted)
          (should (equal (buffer-substring-no-properties (point-min) (point))
                         "* Heading\n:PROPERTIES:\n:ID: h1\n:END:\n"))
          (should (looking-at-p "\nBody\\."))
          ;; On a list item, C-o continues the list and enters Insert.
          (setq inserted nil)
          (search-forward "First item")
          (beginning-of-line)
          (suderman/org-open-below)
          (should inserted)
          (should (equal (buffer-substring-no-properties (line-beginning-position) (point))
                         "- ")))))))

(ert-deftest suderman/meow-return-org-todo-tag-checkbox-src-and-block-links ()
  (with-temp-buffer
    (insert "* TODO Task heading :work:\n"
            "Paragraph with [[https://a.example][Alpha]] link.\n\n"
            "Paragraph with [[https://b.example][Beta]] and [[https://c.example][Gamma]].\n\n"
            "- [ ] First checkbox with [[https://d.example][Delta]]\n"
            "  continued line\n\n"
            "#+begin_src emacs-lisp\n(+ 1 2)\n#+end_src\n")
    (org-mode)
    (let ((meow-normal-mode t)
          todo-state todo-cands opened-at-pts edited-special prompted-cands)
      (cl-letf (((symbol-function 'org-todo)
                 (lambda (&optional state) (setq todo-state state)))
                ((symbol-function 'org-open-at-point)
                 (lambda (&rest _) (push (point) opened-at-pts)))
                ((symbol-function 'org-edit-special)
                 (lambda (&rest _) (setq edited-special t)))
                ((symbol-function 'completing-read)
                 (lambda (prompt table &rest _)
                   (let ((cands (all-completions "" table)))
                     (if (string-prefix-p "TODO" prompt)
                         (progn
                           (setq todo-cands cands)
                           ;; Selecting the current state (first) must be a no-op.
                           (car cands))
                       (setq prompted-cands cands)
                       (cadr cands))))))
        ;; On TODO keyword -> opens picker; keeping current state does not mutate.
        (goto-char (point-min))
        (search-forward "TO")
        (suderman/meow-return)
        (should (equal (car todo-cands) "TODO"))
        (should (member "NOTE" todo-cands))
        (should-not todo-state)
        (should (org-at-heading-p))
        ;; Choosing another state from the picker applies it.
        (cl-letf (((symbol-function 'completing-read)
                   (lambda (&rest _) "DONE")))
          (suderman/meow-return)
          (should (equal todo-state "DONE")))
        ;; On :work: tag -> calls org-open-at-point.
        (setq todo-state nil)
        (search-forward "wor")
        (suderman/meow-return)
        (should opened-at-pts)
        ;; On paragraph with 1 Org link -> opens link directly without prompting.
        (setq opened-at-pts nil)
        (search-forward "Paragraph with")
        (beginning-of-line)
        (let ((origin (point)))
          (suderman/meow-return)
          (should (= (length opened-at-pts) 1))
          (should-not prompted-cands)
          ;; Restores point when org-open-at-point did not jump internally.
          (should (= (point) origin)))
        ;; On paragraph with 2 Org links -> prompts in order and opens chosen one.
        (setq opened-at-pts nil)
        (search-forward "Beta")
        (beginning-of-line)
        (suderman/meow-return)
        (should (= (length prompted-cands) 2))
        (should (string-prefix-p "Beta" (car prompted-cands)))
        (should (string-prefix-p "Gamma" (cadr prompted-cands)))
        (should (= (length opened-at-pts) 1))
        ;; On Org checkbox continuation line -> toggles checkbox.
        (search-forward "continued")
        (suderman/meow-return)
        (should (string-match-p "^- \\[X\\] First checkbox" (buffer-string)))
        ;; Directly on link inside checkbox -> follows link instead of toggling.
        (setq opened-at-pts nil)
        (search-backward "Delta")
        (suderman/meow-return)
        (should (= (length opened-at-pts) 1))
        (should (string-match-p "^- \\[X\\] First checkbox" (buffer-string)))
        ;; Inside src block -> calls org-edit-special.
        (search-forward "(+ 1 2)")
        (beginning-of-line)
        (suderman/meow-return)
        (should edited-special)))))

(ert-deftest suderman/org-agenda-files-for-buckets-and-deferred-ui ()
  (let* ((org-directory (make-temp-file "suderman-org-buckets-" t))
         (org-agenda-files nil)
         (suderman/org--bucket-cache nil)
         (suderman/org--file-buckets-cache nil)
         (prog-file (expand-file-name "work/suderman/app/app.org" org-directory))
         (date-file (expand-file-name "calendar/events.org" org-directory))
         (inert-note (expand-file-name "notes/ref.org" org-directory))
         (dirty-file (expand-file-name "work/suderman/app/draft.org" org-directory))
         dirty-buf)
    (unwind-protect
        (progn
          (dolist (f (list prog-file date-file inert-note dirty-file))
            (make-directory (file-name-directory f) t))
          (with-temp-file prog-file (insert "* PROG Ship it\n"))
          (with-temp-file date-file (insert "* Event\n<2026-12-21 Mon>\n"))
          (with-temp-file inert-note (insert "* Reference\nJust notes.\n"))
          (with-temp-file dirty-file (insert "* Draft\n"))
          (setq dirty-buf (find-file-noselect dirty-file))
          (with-current-buffer dirty-buf
            (goto-char (point-max))
            (insert "* HOLD Unsaved\n"))
          (let ((prog-list (suderman/org-agenda-files-for 'prog))
                (date-list (suderman/org-agenda-files-for 'dates))
                (hold-list (suderman/org-agenda-files-for 'hold))
                (combo (suderman/org-agenda-files-for '(dates prog))))
            (should (member prog-file prog-list))
            (should-not (member date-file prog-list))
            (should-not (member inert-note prog-list))
            (should (member date-file date-list))
            (should-not (member prog-file date-list))
            (should (member dirty-file hold-list))
            (should (member prog-file combo))
            (should (member date-file combo))
            (should-not (member inert-note combo)))
          ;; Empty buckets inside Dashboard must stay empty (never open inert files).
          (let ((org-agenda-buffer-name "*Agenda empty bucket test*"))
            (save-window-excursion
              (suderman/org-dashboard))
            (should-not (find-buffer-visiting inert-note))
            (when-let* ((ab (get-buffer "*Agenda empty bucket test*")))
              (kill-buffer ab)))
          ;; Background Agenda prepare defers UI hooks until displayed.
          (let ((opened-before (find-buffer-visiting prog-file)))
            (when opened-before (kill-buffer opened-before)))
          (org-agenda-prepare-buffers (list prog-file))
          (let ((buf (find-buffer-visiting prog-file)))
            (should buf)
            (should (buffer-local-value 'suderman/org--deferred-ui buf))
            (save-window-excursion
              (set-window-buffer (selected-window) buf)
              (suderman/org--finish-deferred-ui (selected-frame))
              (should-not (buffer-local-value 'suderman/org--deferred-ui buf)))))
      (dolist (f (list prog-file date-file inert-note dirty-file))
        (when-let* ((b (find-buffer-visiting f)))
          (with-current-buffer b (set-buffer-modified-p nil))
          (kill-buffer b)))
      (setq suderman/org--bucket-cache nil)
      (delete-directory org-directory t))))

(provide 'suderman-org-test)
;;; suderman-org-test.el ends here
