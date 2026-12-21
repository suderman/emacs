;;; suderman-files.el --- Dired and file utilities -*- lexical-binding: t; -*-

;;; Commentary:
;; Dired and Dirvish: layouts, the sidebar, previews, navigation, marks, and
;; their keys.  Copy, paste, and drag transfers live in `suderman-transfer'.

;;; Code:

(require 'seq)
(require 'use-package)
(require 'suderman-appearance)
(require 'suderman-buffers)
(require 'suderman-windows)
(require 'suderman-transfer)

(defvar dired-mode-map)
(defvar dired-marker-char)
(defvar dired-omit-files)
(defvar dired-omit-extensions)
(defvar dired-omit-verbose)
(defvar dired-omit-mode)
(defvar dired-deletion-confirmer)
(defvar dired-no-confirm)
(defvar dired-recursive-deletes)
(defvar dired-clean-up-buffers-too)
(defvar dired-backup-overwrite)
(defvar dired-clean-confirm-killing-deleted-buffers)
(defvar dirvish-quick-access-entries)
(defvar dirvish-archive-exts)
(defvar dirvish-binary-exts)
(defvar dirvish-preview-setup-hook)
(defvar dirvish-preview-dispatchers)
(defvar dirvish-peek-key)
(defvar dirvish-peek-candidate-fetcher)
(defvar consult--completion-refresh-hook)
(defvar vertico--index)
(defvar dirvish-path-separators)
(defvar dirvish-yank-sources)
(defvar dirvish-side-attributes)
(defvar dirvish-side-mode-line-format)
(defvar dirvish-subtree--state-icons)
(defvar global-hl-line-mode)
(defvar dirvish-directory-view-mode-map)
(defvar dirvish-misc-mode-map)
(defvar dirvish-special-preview-mode-map)
(defvar dirvish-mode-map)
(defvar kitty-graphics-mode)
(declare-function dired-current-directory "dired" (&optional localp))
(declare-function dired-do-delete "dired" (&optional arg))
(declare-function dired-find-file "dired" ())
(declare-function dired-get-file-for-visit "dired" ())
(declare-function dired-get-filename "dired" (&optional localp no-error-if-not-filep))
(declare-function dired-get-marked-files "dired")
(declare-function dired-goto-file "dired" (file))
(declare-function dired-mark "dired" (arg &optional interactive))
(declare-function dired-mark-files-regexp "dired" (regexp &optional marker-char))
(declare-function dired-mouse-find-file-other-window "dired" (event))
(declare-function dired-move-to-filename "dired" (&optional raise-error eol))
(declare-function dired-next-dirline "dired" (arg &optional opoint))
(declare-function dired-next-line "dired" (arg))
(declare-function dired-omit-expunge "dired-x" (&optional regexp))
(declare-function dired-omit-mode "dired-x" (&optional arg))
(declare-function dired-prev-dirline "dired" (arg))
(declare-function dired-previous-line "dired" (arg))
(declare-function dired-rename-file "dired-aux")
(declare-function dired-create-files "dired-aux")
(declare-function dired-unmark "dired" (arg &optional interactive))
(declare-function dired-up-directory "dired" (&optional other-window))
(declare-function ibuffer-current-buffer "ibuf-ext" (&optional must-be-live))
(declare-function image-after-revert-hook "image-mode" ())
(declare-function image-animate-timer "image" (image))
(declare-function image-get-display-property "image-mode" ())
(declare-function kitty-graphics--frame-getenv "kitty-graphics" (var &optional frame))
(declare-function kitty-graphics--target-frame "kitty-graphics" ())
(declare-function kitty-graphics-setup "kitty-graphics" ())
(declare-function mailcap-file-name-to-mime-type "mailcap" (file-name))
(declare-function dirvish--get-session "dirvish" (&optional key val))
(declare-function dirvish-attribute-cache "dirvish" (file attr &rest body))
(declare-function dirvish-prop "dirvish" (prop &optional val))
(declare-function dv-size-fixed "dirvish" (dv))
(declare-function suderman/android-hold-toggle-keyboard "suderman-android" (event))
(declare-function suderman/listing-mouse-set-point "suderman-android" (event))
(declare-function suderman/tap-frame-p "suderman-android" (&optional frame))
(declare-function suderman/tap-on-selected-row-p "suderman-android" (event))
(declare-function xterm-paste "term/xterm")
(declare-function suderman/dashboard "suderman-dashboard")
(declare-function dirvish--build-layout "dirvish")
(declare-function dirvish--create-parent-buffer "dirvish")
(declare-function dirvish--find-entry "dirvish")
(declare-function dirvish--find-file-temporarily "dirvish")
(declare-function dirvish--render-attrs "dirvish")
(declare-function dirvish--run-with-delay "dirvish")
(declare-function dirvish--preview-update "dirvish")
(declare-function vertico--candidate "vertico")
(declare-function dirvish "dirvish")
(declare-function dirvish-curr "dirvish")
(declare-function dirvish-dispatch "dirvish-extras")
(declare-function dirvish-dwim "dirvish")
(declare-function dirvish-emerge-menu "dirvish-emerge")
(declare-function dirvish-fd "dirvish-fd")
(declare-function dirvish-layout-toggle "dirvish")
(declare-function dirvish-narrow "dirvish-narrow")
(declare-function dirvish-quit "dirvish")
(declare-function dirvish-move "dirvish-yank")
(declare-function dirvish-rsync "dirvish-rsync")
(declare-function dirvish-setup-menu "dirvish-extras")
(declare-function dirvish-side "dirvish-side")
(declare-function dirvish-side--session-visible-p "dirvish-side")
(declare-function dirvish-side-follow-mode "dirvish-side")
(declare-function dirvish-subtree-toggle "dirvish-subtree")
(declare-function dirvish-subtree--depth "dirvish-subtree")
(declare-function dirvish-subtree--expanded-p "dirvish-subtree")
(declare-function dirvish-subtree-toggle-or-open "dirvish-subtree")
(declare-function dirvish-yank "dirvish-yank")
(declare-function dv-curr-layout "dirvish")
(declare-function dv-index "dirvish")
(declare-function dv-root-window "dirvish")
(declare-function dv-type "dirvish")
(declare-function global-hl-line-unhighlight "hl-line")
(declare-function meow-keypad "meow-keypad")
(declare-function pdf-loader-install "pdf-loader")
(declare-function android-browse-url "android-win")
(declare-function which-key-show-keymap "which-key")

(defun suderman/revert-buffer-no-confirm ()
  "Revert the current buffer without confirmation or auto-save recovery."
  (interactive)
  (revert-buffer t t))

(defun suderman/dirvish-session ()
  "Return current Dirvish session, including a full-frame preview's session."
  (when (featurep 'dirvish)
    (or (dirvish-curr) (dirvish--get-session))))

(defun suderman/dirvish-quit-full-frame (session)
  "Quit SESSION's full-frame layout from its root window."
  (with-selected-window (dv-root-window session)
    (dirvish-quit)))

(defun suderman/dirvish (&optional path)
  "Toggle Dirvish for PATH, selecting it when it is a file.
With no PATH, select a visible sidebar in this frame instead of opening Dirvish."
  (interactive)
  (require 'dirvish)
  (let ((sidebar (and (null path) (dirvish-side--session-visible-p))))
    (cond
     ((dirvish-curr)
      (dirvish-quit))
     (sidebar
      (suderman/dirvish-side-make-resizable sidebar)
      (select-window sidebar))
     (t
      (let* ((target (expand-file-name (or path buffer-file-name
                                           default-directory)))
             (directory (if (file-directory-p target)
                            target
                          (file-name-directory target))))
        (dirvish directory)
        (when-let* ((session
                     (seq-some
                      (lambda (window)
                        (with-current-buffer (window-buffer window)
                          (when-let* ((session (dirvish-curr)))
                            (and (eq (dv-type session) 'default) session))))
                      (window-list)))
                     ((dv-curr-layout session)))
          (with-selected-window (dv-root-window session)
            (dirvish-layout-toggle)))
        (unless (file-directory-p target)
          (dired-goto-file target)))))))

(defun suderman/dirvish-ibuffer ()
  "Open IBuffer from Dirvish without replacing a visible sidebar."
  (interactive)
  (when-let* ((session (suderman/dirvish-session)))
    (cond
     ((dv-curr-layout session)
      (suderman/dirvish-quit-full-frame session))
     ((eq (dv-type session) 'side)
      (select-window
       (or (get-mru-window (selected-frame) nil t t)
           (user-error "No editor window available"))))))
  (set-buffer (window-buffer (selected-window)))
  (suderman/ibuffer-toggle))

(defun suderman/dirvish-side-find-file (file find-function)
  "Open sidebar FILE in an existing editor before loading it.
Return non-nil when handling a normal FIND-FUNCTION file visit."
  (when-let* (((eq find-function 'find-file))
              ((not (file-directory-p file)))
              (session (dirvish-curr))
              ((eq (dv-type session) 'side)))
    ;; Loading in the sidebar lets layout refreshes restore its dedication.
    (select-window
     (or (get-mru-window (selected-frame) nil t t)
         (user-error "No editor window available")))
    (find-file file)
    t))

(defun suderman/dirvish-side-hide-truncation ()
  "Clip sidebar filenames without a terminal truncation indicator."
  (when-let* ((session (dirvish-curr))
              ((eq (dv-type session) 'side)))
    (let ((table (if buffer-display-table
                     (copy-sequence buffer-display-table)
                   (make-display-table))))
      ;; Hide terminal Emacs's $ marker so filenames clip like GUI sidebars.
      (set-display-table-slot table 'truncation ?\s)
      (setq-local buffer-display-table table))))

(defun suderman/dirvish-side-make-resizable (window)
  "Allow ordinary resizing of the Dirvish sidebar WINDOW."
  (with-current-buffer (window-buffer window)
    ;; Dirvish reapplies the session's fixed width when rebuilding its layout.
    (when-let* ((session (dirvish-curr)))
      (let ((setter (symbol-function 'dv--set-size-fixed)))
        (if setter
            (funcall setter session nil)
          (eval `(setf (dv-size-fixed ',session) nil) t))))
    (setq-local window-size-fixed nil)))

(defun suderman/dirvish-side-toggle (&optional path)
  "Toggle the Dirvish sidebar for PATH without stealing editor focus."
  (interactive)
  (require 'dirvish)
  (let ((session (dirvish-curr))
        (visible (dirvish-side--session-visible-p)))
    (cond
     ((and session (eq (dv-type session) 'side))
      (dirvish-quit))
     (visible
      (with-selected-window visible
        (dirvish-quit)))
     ((and session (dv-curr-layout session))
      (user-error "Close the full-frame Dirvish view before opening the sidebar"))
     (t
      (let ((editor (selected-window)))
        (dirvish-side path)
        (when-let* ((sidebar (dirvish-side--session-visible-p)))
          (suderman/dirvish-side-make-resizable sidebar))
        (when (window-live-p editor)
          (select-window editor)))))))

(defvar suderman/dirvish-subtree-mouse-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'dirvish-subtree-toggle-or-open)
    map)
  "Mouse bindings used by Dirvish subtree state arrows.")

(defvar-keymap suderman/dirvish-keys
  :doc "Keys shared by Dired and Dirvish.  `?' shows them with their labels."
  "h" '("Parent directory" . dired-up-directory)
  "j" '("Next entry" . dired-next-line)
  "k" '("Previous entry" . dired-previous-line)
  "l" '("Open entry" . suderman/dired-open)
  "f" '("Toggle fullscreen" . dirvish-layout-toggle)
  "G" '("Open image gallery" . loupe-gallery)
  "b" '("Drag files with Ripdrag" . suderman/dired-ripdrag)
  "TAB" '("Toggle subtree" . suderman/dirvish-toggle-subtree)
  "o" '("Toggle subtree" . suderman/dirvish-toggle-subtree)
  "O" '("Open in file manager" . suderman/open-in-file-manager)
  "[" '("Previous entry at this level" . suderman/dirvish-previous-sibling)
  "]" '("Next entry at this level" . suderman/dirvish-next-sibling)
  "{" '("Containing directory" . suderman/dirvish-parent)
  "}" '("First entry inside" . suderman/dirvish-child)
  "M-o" '("Open in other window" . dired-find-file-other-window)
  "\\" '("Toggle file sidebar" . suderman/dirvish-side-toggle)
  "<" '("Previous buffer" . previous-buffer)
  ">" '("Next buffer" . next-buffer)
  "B" '("Byte-compile files" . dired-do-byte-compile)
  "C-c B" '("Byte-compile files" . dired-do-byte-compile)
  "H" '("History backward" . dirvish-history-go-backward)
  "L" '("History forward" . dirvish-history-go-forward)
  "N" '("Narrow entries" . dirvish-narrow)
  "E" '("Manage file groups" . dirvish-emerge-menu)
  "R" '("Rsync marked files" . dirvish-rsync)
  "m" '("Toggle mark" . suderman/dired-toggle-mark)
  "M" '("Mark all" . suderman/dired-mark-all)
  "t" '("Invert marks" . dired-toggle-marks)
  "u" '("Unmark" . suderman/dired-unmark)
  "U" '("Unmark all" . dired-unmark-all-marks)
  "c" '("Stage copy" . suderman/dired-copy-files)
  "x" '("Stage cut" . suderman/dired-cut-files)
  "v" '("Paste files or clipboard image" . suderman/dired-paste)
  "V" '("Receive files with Kitty" . suderman/dired-kitty-receive)
  "C" '("Copy immediately" . dired-do-copy)
  "D" '("Delete without confirmation" . suderman/dired-delete-without-confirmation)
  "d" '("Delete with confirmation" . dired-do-delete)
  "Z" '("Compress" . dired-do-compress)
  "a" '("Create file or directory" . suderman/dired-create-item)
  "r" '("Rename or move" . dired-do-rename)
  "g" '("Refresh" . revert-buffer)
  "I" '("File information" . dirvish-file-info-menu)
  "i" '("Toggle dotfiles" . suderman/dirvish-toggle-dotfiles)
  "s" '("Sort" . dirvish-quicksort)
  "z" '("Quick access" . dirvish-quick-access)
  "/" '("Search here" . suderman/dirvish-search)
  "'" '("Change view attributes" . dirvish-setup-menu)
  ";" '("Dirvish menu" . dirvish-dispatch)
  "," '("Open IBuffer" . suderman/dirvish-ibuffer)
  "." '("Toggle Dirvish" . suderman/dirvish)
  "`" '("Dashboard" . suderman/dashboard)
  "SPC" '("Meow keypad" . meow-keypad)
  "?" '("Show these bindings" . suderman/dirvish-help))

(defvar suderman/dirvish-help-map nil
  "Keymap displayed by `suderman/dirvish-help'.")

(defun suderman/dirvish-help ()
  "Show Dired, Dirvish, and window keys with Which-Key."
  (interactive)
  (require 'which-key)
  (setq suderman/dirvish-help-map
        (make-composed-keymap (list suderman/dirvish-keys suderman/window-keys)))
  (which-key-show-keymap 'suderman/dirvish-help-map))

(defun suderman/dirvish-toggle-subtree ()
  "Toggle the subtree at point only when the entry is a directory."
  (interactive)
  (when-let* ((entry (dired-get-filename nil t))
              ((file-directory-p entry)))
    (dirvish-subtree-toggle)))

(defun suderman/dirvish-next-sibling (&optional n)
  "Move to the Nth next entry at this subtree depth, or previous if N < 0.
Stop at the edge of the current subtree."
  (interactive "p")
  (let ((n (or n 1))
        (depth (dirvish-subtree--depth))
        target)
    (save-excursion
      (dotimes (_ (abs n))
        (setq target nil)
        (catch 'done
          (while (zerop (forward-line (if (> n 0) 1 -1)))
            (when (and (not (invisible-p (point))) (dired-get-filename nil t))
              (let ((other (dirvish-subtree--depth)))
                (cond ((= other depth) (setq target (point)) (throw 'done nil))
                      ((< other depth) (throw 'done nil)))))))
        (unless target
          (user-error (if (> n 0) "No next entry here" "No previous entry here")))))
    (goto-char target)
    (dired-move-to-filename)))

(defun suderman/dirvish-previous-sibling (&optional n)
  "Move to the Nth previous entry at this subtree depth."
  (interactive "p")
  (suderman/dirvish-next-sibling (- (or n 1))))

(defun suderman/dirvish-parent ()
  "Move to the directory that holds this entry.
Inside a subtree that is its directory line; at the top, the parent
directory."
  (interactive)
  (let ((depth (dirvish-subtree--depth)))
    (if (zerop depth)
        (dired-up-directory)
      (while (and (zerop (forward-line -1))
                  (not (and (dired-get-filename nil t)
                            (< (dirvish-subtree--depth) depth)))))
      (dired-move-to-filename))))

(defun suderman/dirvish-child ()
  "Expand the directory at point if needed and move to its first entry."
  (interactive)
  (let ((entry (dired-get-filename nil t))
        (depth (dirvish-subtree--depth)))
    (unless (and entry (file-directory-p entry))
      (user-error "Not a directory"))
    (unless (dirvish-subtree--expanded-p)
      (dirvish-subtree-toggle))
    (let ((child (save-excursion
                   (forward-line 1)
                   (and (> (dirvish-subtree--depth) depth)
                        (dired-get-filename nil t)
                        (point)))))
      (unless child
        ;; An empty directory expands to a blank line; fold it back.
        (when (dirvish-subtree--expanded-p) (dirvish-subtree-toggle))
        (user-error "Empty directory"))
      (goto-char child)
      (dired-move-to-filename))))

(defun suderman/dirvish-search (pattern)
  "Search below the current directory for comma-separated PATTERNs."
  (interactive (list (read-string "Search current directory: ")))
  (dirvish-fd nil pattern))

(defconst suderman/dired-external-media-re
  "\\.\\(?:epub\\|mp3\\|m4a\\|ogg\\|opus\\|wav\\|flac\\|aac\\|wma\\|mp4\\|m4v\\|mkv\\|webm\\|mov\\|avi\\|wmv\\|flv\\|ogv\\)\\'"
  "Extensions that `suderman/dired-open' checks with mailcap before visiting.")

(defun suderman/dired-open ()
  "Open the entry at point, delegating media in June or EPUB/audio/video to the system."
  (interactive)
  (let ((file (dired-get-file-for-visit)))
    (if (file-directory-p file)
        (dired-find-file)
      (if (and (frame-parameter nil 'june-terminal)
               (not current-prefix-arg)
               (fboundp 'june-preview-media-p)
               (fboundp 'june-preview)
               (june-preview-media-p file))
          (june-preview file)
        ;; Skip parsing /etc/mime.types for ordinary text/code files.
        (let ((mime-type
               (when (string-match-p suderman/dired-external-media-re
                                     (downcase file))
                 (require 'mailcap)
                 (mailcap-file-name-to-mime-type file))))
          (if (and mime-type
                   (or (equal mime-type "application/epub+zip")
                       (string-match-p "\\`\\(?:audio\\|video\\)/" mime-type)))
              (if (featurep 'android)
                  (progn
                    (require 'browse-url)
                    (android-browse-url (browse-url-file-url file)))
                (unless (executable-find "xdg-open")
                  (user-error "xdg-open is not installed"))
                (start-process "open-media" nil "xdg-open" file))
            (dired-find-file)))))))

(defun suderman/open-directory-externally (directory)
  "Open local DIRECTORY in the system's default file manager."
  (let ((dir (and directory (expand-file-name directory))))
    (unless dir
      (user-error "No directory to open"))
    (when (file-remote-p dir)
      (user-error "Cannot open remote directory in local file manager: %s" dir))
    (unless (file-directory-p dir)
      (user-error "Directory does not exist: %s" dir))
    (if (featurep 'android)
        (progn
          (require 'browse-url)
          (android-browse-url (browse-url-file-url dir)))
      (unless (executable-find "xdg-open")
        (user-error "xdg-open is not installed"))
      (let ((process-connection-type nil))
        (start-process "open-file-manager" nil "xdg-open" dir)))))

(defun suderman/current-directory ()
  "Return the directory represented by the selected window's buffer."
  (let ((window (selected-window)))
    (with-current-buffer (window-buffer window)
      (when (and (derived-mode-p 'dirvish-misc-mode)
                 (fboundp 'dirvish-curr))
        (when-let* ((session (dirvish-curr))
                    (root (dv-root-window session))
                    ((window-live-p root)))
          (set-buffer (window-buffer root))))
      (cond
       ((derived-mode-p 'dired-mode) (dired-current-directory))
       ((derived-mode-p 'org-agenda-mode)
        (let* ((marker (or (org-get-at-bol 'org-marker)
                           (org-get-at-bol 'org-hd-marker)))
               (file (and (markerp marker)
                          (buffer-live-p (marker-buffer marker))
                          (buffer-file-name (marker-buffer marker)))))
          (if file
              (file-name-directory file)
            (or (and (boundp 'org-directory) org-directory)
                default-directory))))
       (buffer-file-name (file-name-directory buffer-file-name))
       (t default-directory)))))

(defun suderman/open-in-file-manager ()
  "Open the current directory in the system's default file manager.
In Dirvish or Dired, opens the directory currently viewed.  In an editor
buffer, opens the folder containing its file (or `default-directory').  In
Org Agenda, opens the folder containing the selected entry's file."
  (interactive)
  (suderman/open-directory-externally (suderman/current-directory)))

(defun suderman/dirvish-quick-access-entries ()
  "Return configured Dirvish destinations that exist on this device."
  (seq-filter
   (lambda (entry)
     (file-directory-p (expand-file-name (nth 1 entry))))
   '(("h" "~/" "Home")
     ("d" "~/downloads/" "Downloads")
     ("k" "~/desktop/" "Desktop")
     ("b" "~/documents/" "Documents")
     ("i" "~/pictures/" "Pictures")
     ("v" "~/movies/" "Movies")
     ("m" "~/music/" "Music")
     ("g" "~/games/" "Games")
     ("s" "~/src/" "Source")
     ("n" "~/org/notes/markdown-vault/" "Notes")
     ("c" "/etc/nixos/" "NixOS")
     ("t" "/mnt/main/storage/" "Storage")
     ("x" "/mnt/main/scratch/" "Scratch"))))

(defun suderman/dired-mouse-open (event)
  "Open the Dired entry clicked in EVENT."
  (interactive "e")
  (mouse-set-point event)
  (suderman/dired-open))

(defun suderman/dired-mouse-secondary-open (event)
  "On Android, select the tapped row, or open it when already selected.
Elsewhere open the entry clicked in EVENT in another window."
  (interactive "e")
  (if (not (suderman/tap-frame-p))
      (dired-mouse-find-file-other-window event)
    (when (suderman/tap-on-selected-row-p event)
      (suderman/dired-open))))

(defun suderman/dired-mouse-select (event)
  "Set point at EVENT, as a tap on a listing does.
In June's terminal Emacs a tap on a file name comes as mouse-1, not as
Android's mouse-2, so there a tap on the selected row opens it too."
  (interactive "e")
  (if (and (suderman/tap-frame-p) (not (featurep 'android)))
      (suderman/dired-mouse-secondary-open event)
    (suderman/listing-mouse-set-point event)))

(defun suderman/dirvish-enable-subtree-mouse ()
  "Make Dirvish subtree state arrows toggle their directory on click."
  (dolist (icon (list (car dirvish-subtree--state-icons)
                      (cdr dirvish-subtree--state-icons)))
    (add-text-properties
     0 (length icon)
     `(keymap ,suderman/dirvish-subtree-mouse-map
              mouse-face highlight
              help-echo "mouse-1: toggle subtree")
     icon)))

(defun suderman/dired-disable-line-numbers ()
  "Keep line numbers disabled in the current buffer."
  (when display-line-numbers-mode
    (display-line-numbers-mode -1)))

(defun suderman/dirvish-peek-candidate ()
  "Return a selected Vertico file, not raw Consult search input."
  (when (and (boundp 'vertico--index) (>= vertico--index 0))
    (vertico--candidate)))

(defun suderman/dirvish-peek-consult-refresh ()
  "Preview Consult file results that arrive after the last keypress."
  (when-let* ((dv (dirvish-curr))
              ((eq (dv-type dv) 'peek))
              ((eq (dirvish-prop :peek-category) 'file))
              (fetcher (dirvish-prop :peek-fetcher))
              (candidate (funcall fetcher))
              (file (expand-file-name candidate)))
    (dirvish-prop :index file)
    (dirvish--preview-update dv file)))

(defun suderman/dirvish-preview-disable-line-numbers ()
  "Configure the current Dirvish preview."
  (add-hook 'display-line-numbers-mode-hook
            #'suderman/dired-disable-line-numbers nil t)
  ;; Preview buffers use real major-mode maps.  Do not change editor bindings.
  (use-local-map (if (current-local-map)
                     (copy-keymap (current-local-map))
                   (make-sparse-keymap)))
  (keymap-local-set "`" #'suderman/dashboard)
  (keymap-local-set "," #'suderman/dirvish-ibuffer)
  (suderman/dired-disable-line-numbers))

(defun suderman/dired-disable-visual-line-mode ()
  "Keep directory entries on one display row."
  (when visual-line-mode
    (visual-line-mode -1))
  (setq-local truncate-lines t))

(defun suderman/dired-disable-column-indicator ()
  "Keep the fill-column indicator out of directory buffers."
  (when (bound-and-true-p display-fill-column-indicator-mode)
    (display-fill-column-indicator-mode -1)))

(defun suderman/dired-disable-hl-line ()
  "Let Dirvish own current-row highlighting."
  (setq-local global-hl-line-mode nil)
  (when (fboundp 'global-hl-line-unhighlight)
    (global-hl-line-unhighlight)))

(defun suderman/dired-setup ()
  "Prepare a Dired or Dirvish directory buffer."
  (setq-local dired-omit-files "\\`\\."
              dired-omit-extensions nil
              dired-omit-verbose nil
              mouse-1-click-follows-link nil)
  (add-hook 'display-line-numbers-mode-hook
            #'suderman/dired-disable-line-numbers nil t)
  (add-hook 'visual-line-mode-hook
            #'suderman/dired-disable-visual-line-mode nil t)
  (add-hook 'display-fill-column-indicator-mode-hook
            #'suderman/dired-disable-column-indicator nil t)
  (suderman/meow-off)
  (suderman/dired-disable-line-numbers)
  (suderman/dired-disable-visual-line-mode)
  (suderman/dired-disable-column-indicator)
  (suderman/dired-disable-hl-line)
  (when (derived-mode-p 'dirvish-directory-view-mode)
    (setq-local context-menu-functions '(t dired-context-menu))))

(defun suderman/dired-hide-dotfiles ()
  "Hide dotfiles when a directory buffer is first created."
  (require 'dired-x)
  (dired-omit-mode 1))

(defun suderman/dirvish-create-parent-buffer
    (function session directory index level)
  "Call FUNCTION and match the parent pane to SESSION's dotfile visibility."
  (let ((buffer (funcall function session directory index level))
        (omit (with-current-buffer (cdr (dv-index session))
                (bound-and-true-p dired-omit-mode))))
    (with-current-buffer buffer
      (setq-local dired-directory directory
                  dired-omit-files "\\`\\."
                  dired-omit-extensions nil
                  dired-omit-mode omit)
      (when omit
        (let ((dired-omit-verbose nil))
          (dired-omit-expunge))))
    buffer))

(defun suderman/dirvish-focus-root ()
  "Return focus from a Dirvish auxiliary pane to its root window."
  (interactive)
  (let* ((session (dirvish-curr))
         (root (and session (dv-root-window session))))
    (unless (window-live-p root)
      (user-error "No Dirvish root window available"))
    (select-window root)))

(defun suderman/dirvish-ignore-misc-window (function &rest arguments)
  "Exclude Dirvish breadcrumb windows returned by FUNCTION with ARGUMENTS."
  (let ((window (apply function arguments)))
    (unless (and (window-live-p window)
                 (with-current-buffer (window-buffer window)
                   (derived-mode-p 'dirvish-misc-mode)))
      window)))

(defun suderman/dirvish-render-after-narrow
    (function action &optional record callback debounce throttle)
  "Call FUNCTION and repaint attributes after a delayed narrow CALLBACK."
  (if (and (eq record :narrow) callback)
      (let ((session (dirvish-curr)))
        (funcall function action record
                 (lambda (&rest arguments)
                   (prog1 (apply callback arguments)
                     (when-let* ((root (and session (dv-root-window session)))
                                 ((window-live-p root)))
                       (dirvish--render-attrs root root))))
                 debounce throttle))
    (funcall function action record callback debounce throttle)))

(defun suderman/dirvish-parent-navigate (directory)
  "Show DIRECTORY in the root while keeping focus in the parent pane."
  (let* ((session (dirvish-curr))
         (root (and session (dv-root-window session))))
    (unless (window-live-p root)
      (user-error "No Dirvish root window available"))
    (select-window root)
    (dirvish--find-entry 'find-alternate-file directory)
    (when-let* ((new-root (dv-root-window session))
                ((window-live-p new-root))
                (parent (window-in-direction 'left new-root t)))
      (select-window parent))))

(defun suderman/dirvish-parent-move (function)
  "Move to a parent directory with FUNCTION and display it in the root pane."
  (funcall function 1)
  (let ((directory (dired-get-filename nil t)))
    (unless (and directory (file-directory-p directory))
      (user-error "No directory on this line"))
    (suderman/dirvish-parent-navigate directory)))

(defun suderman/dirvish-parent-next-directory ()
  "Select the next directory in the parent pane."
  (interactive)
  (suderman/dirvish-parent-move #'dired-next-dirline))

(defun suderman/dirvish-parent-previous-directory ()
  "Select the previous directory in the parent pane."
  (interactive)
  (suderman/dirvish-parent-move #'dired-prev-dirline))

(defun suderman/dirvish-parent-up-directory ()
  "Move the root and parent panes up one directory."
  (interactive)
  (suderman/dirvish-parent-navigate (dired-current-directory)))

(defun suderman/dirvish-find-entry-at-root (function find-function entry)
  "Call FUNCTION for ENTRY from the root when a breadcrumb is selected."
  (if (derived-mode-p 'dirvish-misc-mode)
      (let* ((session (dirvish-curr))
             (root (and session (dv-root-window session))))
        (unless (window-live-p root)
          (user-error "No Dirvish root window available"))
        (select-window root)
        (funcall function find-function entry))
    (funcall function find-function entry)))

(defun suderman/dirvish-parent-mouse-select (event)
  "Navigate the root Dirvish pane to the parent entry clicked in EVENT."
  (interactive "e")
  (let* ((position (event-start event))
         (window (posn-window position))
         (point (posn-point position))
         file session)
    (unless (and (windowp window) (integer-or-marker-p point))
      (user-error "No file chosen"))
    (with-selected-window window
      (goto-char point)
      (setq file (dired-get-filename nil t)
            session (dirvish-curr)))
    (unless file
      (user-error "No file chosen"))
    (let ((root (and session (dv-root-window session))))
      (unless (window-live-p root)
        (user-error "No Dirvish root window available"))
      (select-window root)
      (if (file-directory-p file)
          (dirvish--find-entry 'find-alternate-file file)
        (dirvish--find-entry 'find-alternate-file
                             (file-name-directory file))
        (dired-goto-file file)))))

(defun suderman/dirvish-toggle-dotfiles ()
  "Toggle dotfiles in the current Dirvish layout."
  (interactive)
  (dired-omit-mode (if dired-omit-mode -1 1))
  (when-let* ((session (dirvish-curr))
              ((dv-curr-layout session)))
    (dirvish--build-layout session)))

(defun suderman/dired-toggle-mark ()
  "Toggle the current file's ordinary mark without moving."
  (interactive)
  (unless (dired-get-filename nil t)
    (user-error "No file on this line"))
  (save-excursion
    (if (eq (char-after (line-beginning-position)) dired-marker-char)
        (dired-unmark 1)
      (dired-mark 1))))

(defun suderman/dired-mark-all ()
  "Mark every displayed file."
  (interactive)
  (dired-mark-files-regexp "."))

(defun suderman/dired-unmark ()
  "Unmark at point without moving to another row."
  (interactive)
  (save-excursion
    (call-interactively #'dired-unmark)))

(defun suderman/dired-delete-without-confirmation ()
  "Delete marked files, or the current file, without confirmation.
Delete nonempty directories recursively.  Keep visiting buffers alive so
unsaved edits are not discarded or interrupted by buffer-killing prompts."
  (interactive)
  (let ((dired-deletion-confirmer (lambda (&rest _) t))
        (dired-no-confirm t)
        (dired-recursive-deletes 'always)
        (dired-clean-up-buffers-too nil))
    (dired-do-delete)))

(defun suderman/dired-create-item ()
  "Create a file, or a directory when its name ends in a slash."
  (interactive)
  (let* ((input (read-file-name "Create file or directory: "
                                default-directory))
         (directoryp (directory-name-p input))
         (path (expand-file-name input)))
    (when (file-exists-p path)
      (user-error "%s already exists" path))
    (if directoryp
        (make-directory path t)
      (make-empty-file path t))
    (revert-buffer)
    (dired-goto-file (if directoryp (directory-file-name path) path))))

(defun suderman/dired-archive ()
  "Move marked items, or the item at point, into sibling archive directories.
Skip archive.org and trash.org files and archive directories.  Timestamp names
on collisions."
  (interactive)
  (unless (derived-mode-p 'dired-mode)
    (user-error "This command requires a Dired buffer"))
  (require 'dired-aux)
  (dired-create-files
   (lambda (from to _overwrite)
     (make-directory (file-name-directory to) t)
     ;; Never overwrite, even if another entry appears after choosing the name.
     (let ((dired-backup-overwrite nil))
       (dired-rename-file from to nil)))
   "Archive" (dired-get-marked-files)
   (lambda (file)
     (let* ((file (directory-file-name file))
            (name (file-name-nondirectory file)))
       (unless (or (member name '("." ".." "archive.org" "trash.org"))
                   (and (equal name "archive") (file-directory-p file)))
         (let ((destination (expand-file-name
                             name (expand-file-name "archive/"
                                                    (file-name-directory file)))))
           (when (or (file-exists-p destination) (file-symlink-p destination))
             (let* ((extension (unless (file-directory-p file)
                                 (file-name-extension name t)))
                    (base (concat (if extension
                                      (file-name-sans-extension destination)
                                    destination)
                                  "-" (format-time-string "%Y%m%d-%H%M%S")))
                    (number 1))
               (setq destination (concat base extension))
               (while (or (file-exists-p destination) (file-symlink-p destination))
                 (setq number (1+ number)
                       destination (concat base "-" (number-to-string number)
                                           extension)))))
           destination))))))

(defun suderman/dired-clean-up-after-deletion (function file)
  "Call FUNCTION for FILE, prompting only for a modified visiting buffer."
  (let* ((buffer (get-file-buffer file))
         (dired-clean-confirm-killing-deleted-buffers
          (and buffer (buffer-modified-p buffer))))
    (funcall function file)))

(defun suderman/ibuffer-dirvish ()
  "Open Dirvish for the buffer or project group at point."
  (interactive)
  (let* ((buffer (ibuffer-current-buffer))
         (group (get-text-property (line-beginning-position)
                                   'ibuffer-filter-group-name))
         (target
          (cond
           ((buffer-live-p buffer)
            (with-current-buffer buffer
              (or buffer-file-name default-directory)))
           ((and (stringp group) (file-directory-p group))
            (file-name-as-directory (expand-file-name group)))
           (t default-directory))))
    (suderman/dirvish target)))

(defun suderman/ibuffer-dirvish-side ()
  "Toggle a sidebar for the buffer or project group at point."
  (interactive)
  (let ((buffer (ibuffer-current-buffer))
        (group (get-text-property (line-beginning-position)
                                  'ibuffer-filter-group-name)))
    (if (buffer-live-p buffer)
        (with-current-buffer buffer
          (suderman/dirvish-side-toggle))
      (suderman/dirvish-side-toggle
       (and (stringp group) (file-directory-p group)
            (file-name-as-directory (expand-file-name group)))))))

(with-eval-after-load 'dired-aux
  (advice-add 'dired-clean-up-after-deletion :around
              #'suderman/dired-clean-up-after-deletion))

(add-hook 'dired-mode-hook #'suderman/dired-setup)
(add-hook 'dired-mode-hook #'suderman/dired-hide-dotfiles t)
(with-eval-after-load 'dired
  (suderman/install-keys dired-mode-map suderman/dirvish-keys)
  (suderman/install-keys dired-mode-map suderman/window-keys)
  (keymap-unset dired-mode-map "S" t)
  (keymap-unset dired-mode-map "X" t)
  (keymap-set dired-mode-map "`" #'suderman/dashboard)
  (keymap-set dired-mode-map "<tab>" #'suderman/dirvish-toggle-subtree)
  (keymap-set dired-mode-map "<left>" #'dired-up-directory)
  (keymap-set dired-mode-map "<down>" #'dired-next-line)
  (keymap-set dired-mode-map "<up>" #'dired-previous-line)
  (keymap-set dired-mode-map "<right>" #'suderman/dired-open)
  (keymap-set dired-mode-map "<xterm-paste>" #'suderman/dired-xterm-paste)
  (keymap-set dired-mode-map "<mouse-1>" #'suderman/dired-mouse-select)
  (keymap-set dired-mode-map "<mouse-2>" #'suderman/dired-mouse-secondary-open)
  (keymap-set dired-mode-map "<double-mouse-1>" #'suderman/dired-mouse-open)
  (keymap-set dired-mode-map "<mouse-3>" #'context-menu-open)
  (keymap-set dired-mode-map "q" #'quit-window)
  (when (featurep 'android)
    (keymap-set dired-mode-map "<touchscreen-hold>"
                #'suderman/android-hold-toggle-keyboard)))

;; `pdf-loader-install' is already PDF Tools's lazy loader; calling it
;; directly registers the PDF hooks without loading `pdf-tools' at startup.
(use-package pdf-loader
  :ensure nil
  :if (and (not (eq system-type 'android))
           (locate-library "pdf-loader"))
  :demand t
  :config
  (pdf-loader-install))

(defvar server-buffer-clients)

(defun suderman/dirvish-release-client-buffer ()
  "Detach a directory that emacsclient opened from its client.
Emacs 31 segfaults when that Dirvish buffer shows in a second tab.  The
client's frame, not this buffer, keeps a terminal client alive."
  (when (derived-mode-p 'dired-mode)
    (setq server-buffer-clients nil)))

(defun suderman/dirvish-activate-before-dired (&rest _)
  "Load Dirvish before the first Dired session so it overrides Dired."
  (advice-remove 'dired-noselect #'suderman/dirvish-activate-before-dired)
  (require 'dirvish))

(defun suderman/dirvish-activate-peek ()
  "Enable `dirvish-peek-mode' lazily on the first desktop minibuffer."
  (remove-hook 'minibuffer-setup-hook #'suderman/dirvish-activate-peek)
  (unless (or noninteractive (featurep 'android))
    (require 'dirvish)
    (unless (bound-and-true-p dirvish-peek-mode)
      (dirvish-peek-mode 1))))

(use-package dirvish
  :commands (dirvish dirvish-side dirvish-fd dirvish-dwim
             dirvish-override-dired-mode)
  :init
  (advice-add 'dired-noselect :before #'suderman/dirvish-activate-before-dired)
  ;; Skip minibuffer file peeking on Android to avoid mobile storage stalls.
  (unless (or noninteractive (featurep 'android))
    (add-hook 'minibuffer-setup-hook #'suderman/dirvish-activate-peek))
  (setq dired-mouse-drag-files nil
        dired-listing-switches
        (if (featurep 'android) "-al" "-al --group-directories-first")
        dirvish-attributes
        (append '(vc-state suderman-vc-state subtree-state)
                (when (suderman/nerd-fonts-available-p) '(nerd-icons))
                '(collapse file-size))
        dirvish-default-layout '(1 0.125 0.5)
        dirvish-mode-line-format
        '(:left (sort vc-info symlink yank)
          :right (file-size file-modes index))
        dirvish-path-separators '("  ⌂" "  /" " ⋗ ")
        dirvish-preview-dired-sync-omit nil
        dirvish-preview-dispatchers
        '(video image gif audio epub archive font pdf)
        dirvish-peek-key '(:debounce 0.2 any)
        dirvish-peek-candidate-fetcher #'suderman/dirvish-peek-candidate
        dirvish-side-attributes
        (append '(suderman-vc-state subtree-state)
                (when (suderman/nerd-fonts-available-p) '(nerd-icons))
                '(collapse))
        dirvish-side-mode-line-format
        '(:left (path) :right (index))
        dirvish-use-mode-line 'global)
  :config
  (require 'dired)
  (require 'dired-x)
  (require 'dired-aux)
  (require 'dnd)
  (setq dirvish-quick-access-entries (suderman/dirvish-quick-access-entries))
  (require 'dirvish-vc)
  (dirvish-define-attribute suderman-vc-state
    "Color changed filenames in Dirvish."
    :when (and (dirvish-prop :vc-backend)
               (not (dirvish-prop :remote)))
    (when-let* ((state (dirvish-attribute-cache f-name :vc-state))
                (face (alist-get state '((edited . warning)
                                         (added . success)
                                         (removed . error)
                                         (missing . error)
                                         (needs-merge . error)
                                         (conflict . error)
                                         (unlocked-changes . warning)
                                         (needs-update . warning)
                                         (unregistered . font-lock-constant-face)))))
      (let ((ov (make-overlay f-beg f-end)))
        (overlay-put ov 'face face)
        (overlay-put ov 'priority 1)
        `(ov . ,ov))))
  (dirvish-override-dired-mode 1)
  (add-hook 'server-switch-hook #'suderman/dirvish-release-client-buffer)
  (require 'dirvish-yank)
  (require 'dirvish-rsync)
  (require 'dirvish-side)
  (add-hook 'dirvish-find-entry-hook #'suderman/dirvish-side-find-file)
  (add-hook 'dirvish-setup-hook #'suderman/dirvish-side-hide-truncation)
  (require 'dirvish-peek)
  (require 'dirvish-subtree)
  (add-to-list 'dirvish-archive-exts "gz")
  (add-to-list 'dirvish-binary-exts "gz")
  (suderman/dirvish-enable-subtree-mouse)
  (dolist (frame (frame-list))
    (with-selected-frame frame
      (when-let* ((sidebar (dirvish-side--session-visible-p)))
        (suderman/dirvish-side-make-resizable sidebar))))
  (dirvish-side-follow-mode 1)
  (unless (featurep 'android)
    (dirvish-peek-mode 1))
  (with-eval-after-load 'consult
    ;; Consult refreshes async candidates without another minibuffer command.
    (add-hook 'consult--completion-refresh-hook
              #'suderman/dirvish-peek-consult-refresh 90))
  (add-hook 'dirvish-preview-setup-hook
            #'suderman/dirvish-preview-disable-line-numbers)
  (advice-add 'dirvish--create-parent-buffer :around
               #'suderman/dirvish-create-parent-buffer)
  (advice-add 'dirvish--find-entry :around
              #'suderman/dirvish-find-entry-at-root)
  (advice-add 'windmove-find-other-window :around
              #'suderman/dirvish-ignore-misc-window)
  (advice-add 'dirvish--run-with-delay :around
              #'suderman/dirvish-render-after-narrow)
  (add-hook 'dirvish-directory-view-mode-hook #'suderman/dired-setup)
  (dolist (map (list dired-mode-map dirvish-mode-map))
    (suderman/install-keys map suderman/dirvish-keys)
    (suderman/install-keys map suderman/window-keys)
    (keymap-unset map "S" t)
    (keymap-unset map "X" t)
    (keymap-set map "<tab>" #'suderman/dirvish-toggle-subtree)
    (keymap-set map "<left>" #'dired-up-directory)
    (keymap-set map "<down>" #'dired-next-line)
    (keymap-set map "<up>" #'dired-previous-line)
    (keymap-set map "<right>" #'suderman/dired-open)
    (keymap-set map "<xterm-paste>" #'suderman/dired-xterm-paste)
    (keymap-set map "<mouse-1>" #'suderman/dired-mouse-select)
    (keymap-set map "<mouse-2>" #'suderman/dired-mouse-secondary-open)
    (keymap-set map "<double-mouse-1>" #'suderman/dired-mouse-open)
    (keymap-set map "<mouse-3>" #'context-menu-open)
    ;; Dired's own long press starts click-to-select mode.
    (when (featurep 'android)
      (keymap-set map "<touchscreen-hold>"
                  #'suderman/android-hold-toggle-keyboard)))
  (keymap-set dirvish-directory-view-mode-map
              "<mouse-1>" #'suderman/dirvish-parent-mouse-select)
  (keymap-set dirvish-directory-view-mode-map
              "<mouse-3>" #'context-menu-open)
  (keymap-set dirvish-directory-view-mode-map
              "h" #'suderman/dirvish-parent-up-directory)
  (keymap-set dirvish-directory-view-mode-map
              "<left>" #'suderman/dirvish-parent-up-directory)
  (keymap-set dirvish-directory-view-mode-map
              "j" #'suderman/dirvish-parent-next-directory)
  (keymap-set dirvish-directory-view-mode-map
              "<down>" #'suderman/dirvish-parent-next-directory)
  (keymap-set dirvish-directory-view-mode-map
              "k" #'suderman/dirvish-parent-previous-directory)
  (keymap-set dirvish-directory-view-mode-map
              "<up>" #'suderman/dirvish-parent-previous-directory)
  (keymap-set dirvish-directory-view-mode-map
              "l" #'suderman/dirvish-focus-root)
  (keymap-set dirvish-directory-view-mode-map
              "<right>" #'suderman/dirvish-focus-root)
  (dolist (map (list dirvish-directory-view-mode-map
                     dirvish-misc-mode-map
                     dirvish-special-preview-mode-map))
    (keymap-set map "`" #'suderman/dashboard)
    (keymap-set map "," #'suderman/dirvish-ibuffer)
    (keymap-set map "\\" #'suderman/dirvish-side-toggle)
    (keymap-set map "<" #'previous-buffer)
    (keymap-set map ">" #'next-buffer)
    (dolist (key '("M-h" "M-j" "M-k" "M-l"))
      (keymap-set map key #'suderman/dirvish-focus-root)))
  (keymap-set dired-mode-map "q" #'quit-window)
  (require 'dirvish-widgets)
  (dirvish-define-preview gif (file ext)
    "Preview GIF images in an Image mode buffer, where loupe animates them."
    (when (equal ext "gif")
      (dirvish--find-file-temporarily file)))
  (set-face-attribute 'dirvish-file-modes nil
                      :inherit 'font-lock-keyword-face
                      :foreground 'unspecified)
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (or (derived-mode-p 'dired-mode)
                (derived-mode-p 'dirvish-directory-view-mode))
        (suderman/dired-setup)))))

(defun suderman/kitty-graphics-probe-with-redraw (function &rest arguments)
  "Call FUNCTION with ARGUMENTS and repaint after a fresh terminal probe."
  (let ((frame (selected-frame))
        (cached (terminal-parameter nil 'kitty-graphics-text-sizing)))
    (unwind-protect
        (apply function arguments)
      ;; The probe erases a row and its scaled test space touches the next row.
      (unless cached
        (redraw-frame frame)))))

(defun suderman/kitty-graphics-june-p (&optional frame)
  "Return non-nil when running in June's embedded terminal Emacs.
June's embedded Ghostty viewport renders text cells only; running
`kitty-graphics-mode' there emits unused APC escapes and triggers
per-overlay `window-end' layout scans on every scroll tick."
  (or (equal (daemonp) "june")
      (frame-parameter frame 'june-terminal)))

(defun suderman/kitty-graphics-herdr-p ()
  "Return non-nil when kitty-graphics targets a Herdr pane.
Herdr speaks the Kitty protocol but hides Kitty's environment markers and
its outer terminal may lack Sixel."
  (let ((frame (kitty-graphics--target-frame)))
    (and (not (suderman/kitty-graphics-june-p frame))
         (equal (kitty-graphics--frame-getenv "TERM_PROGRAM" frame)
                "herdr"))))

(defun suderman/kitty-graphics-herdr-placement ()
  "Use Unicode placeholders in Herdr, as in tmux, so images follow panes."
  (and (suderman/kitty-graphics-herdr-p) 'placeholder))

(defun suderman/kitty-graphics-skip-june (orig-fn &rest args)
  "Report no Kitty graphics protocol on June's embedded terminal."
  (unless (suderman/kitty-graphics-june-p (selected-frame))
    (apply orig-fn args)))

(defun suderman/image-mode-match-frame (frame)
  "Reopen FRAME's selected image buffer in the image mode its frame needs.
A GUI and a terminal frame on one daemon share the buffer, but native Image
mode and kitty-graphics' terminal mode cannot display each other's buffers.
The frame used last wins."
  (let ((window (frame-selected-window frame)))
    (with-current-buffer (window-buffer window)
      ;; Frame switches also run the hooks for the frame being left.
      (when (and (eq frame (selected-frame))
                 buffer-file-name
                 (if (display-graphic-p frame)
                     (eq major-mode 'kitty-graphics-image-mode)
                   (and kitty-graphics-mode (eq major-mode 'image-mode))))
        ;; Kitty drops stored image data while another frame owns the
        ;; buffer, so send it again instead of trusting the record.  Image
        ;; mode's animation timer would keep running on the hidden image.
        (unless (display-graphic-p frame)
          (set-terminal-parameter frame 'kitty-graphics-transmitted nil)
          (when-let* ((image (image-get-display-property))
                      (timer (image-animate-timer image)))
            (cancel-timer timer)))
        ;; `revert-buffer' would run Image mode's local hook in the new mode.
        (remove-hook 'after-revert-hook #'image-after-revert-hook t)
        (with-selected-window window
          (revert-buffer t t))))))

(defun suderman/kitty-graphics-skip-hidden-org-preview (orig-fn &rest args)
  "Skip Kitty graphics image transmission for hidden background Org buffers.
Org Agenda loads many background Org buffers; transmitting inline image
previews for undisplayed buffers floods the TTY with hundreds of MB."
  (if (or noninteractive
          (not (get-buffer-window (current-buffer) t)))
      nil
    (apply orig-fn args)))

(defun suderman/kitty-graphics-maybe-setup (&optional frame)
  "Initialize `kitty-graphics' once a real non-June terminal frame exists."
  (when (and (not noninteractive)
             (not (bound-and-true-p kitty-graphics-mode))
             (let ((f (or frame (selected-frame))))
               (and (eq (framep f) t)
                    (not (frame-initial-p f))
                    (not (suderman/kitty-graphics-june-p f)))))
    (require 'kitty-graphics nil t)
    (when (fboundp 'kitty-graphics-setup)
      (kitty-graphics-setup))))

(use-package kitty-graphics
  :ensure nil
  :commands kitty-graphics-setup
  :init
  ;; mpv 0.41's Kitty output leaves its final escape open, freezing the
  ;; terminal after playback, so show GIFs as still images.  Videos open
  ;; externally through `suderman/dired-open'.
  (setq kitty-graphics-enable-video t
        kitty-graphics-play-gifs-with-mpv nil
        kitty-graphics-dirvish-video-inline-preview t)
  (add-hook 'after-make-frame-functions #'suderman/kitty-graphics-maybe-setup)
  (suderman/kitty-graphics-maybe-setup)
  :config
  (advice-add 'kitty-graphics--query-text-sizing-support :around
              #'suderman/kitty-graphics-probe-with-redraw)
  (advice-add 'kitty-graphics--kitty-detect :around
              #'suderman/kitty-graphics-skip-june)
  (advice-add 'kitty-graphics--kitty-detect :after-until
              #'suderman/kitty-graphics-herdr-p)
  (advice-add 'kitty-graphics--effective-placement-mode :before-until
              #'suderman/kitty-graphics-herdr-placement)
  (advice-add 'kitty-graphics--org-link-preview-region-advice :around
              #'suderman/kitty-graphics-skip-hidden-org-preview)
  (advice-add 'kitty-graphics--org-link-preview-advice :around
              #'suderman/kitty-graphics-skip-hidden-org-preview)
  (add-hook 'window-buffer-change-functions #'suderman/image-mode-match-frame)
  (add-hook 'window-selection-change-functions #'suderman/image-mode-match-frame))

(provide 'suderman-files)
;;; suderman-files.el ends here
