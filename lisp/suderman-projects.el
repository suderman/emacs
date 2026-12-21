;;; suderman-projects.el --- Org projects in project.el -*- lexical-binding: t; -*-

;;; Commentary:
;; A directory below the Org projects root holding a same-named Org file
;; defines a project.  Its data directory joins by name, and the local
;; repositories its project file links before the first heading join as
;; source directories.

;;; Code:

(require 'cl-lib)
(require 'project)

(defvar suderman/project-org-root (expand-file-name "~/org/projects/")
  "Directory containing canonical Org projects.")
(defvar suderman/project-data-root (expand-file-name "~/data/projects/")
  "Directory containing optional project data directories.")
(defvar suderman/project-index-ttl 2.0
  "Seconds to trust the source index before rechecking project files.")

(cl-defstruct (suderman/project (:constructor suderman/project-create (name)))
  name)

(defun suderman/project--directory (base project)
  "Return PROJECT's directory below BASE."
  (file-name-as-directory
   (expand-file-name (suderman/project-name project) base)))

(defun suderman/project--file (name)
  "Return the canonical Org file of the project called NAME."
  (expand-file-name (concat name "/" name ".org") suderman/project-org-root))

(defun suderman/project--named (name)
  "Return the project called NAME when its Org file exists."
  (and name
       (not (equal name "archive"))
       (file-regular-p (suderman/project--file name))
       (suderman/project-create name)))

;; Source directories

(defvar suderman/project--sources-cache (make-hash-table :test #'equal)
  "Map project files to (MTIME . SOURCES), SOURCES being (PATH . TRUENAME).")

(defvar suderman/project--index nil
  "Cached (CHECKED . OWNERS) from `suderman/project--source-owners'.")

(defun suderman/project--read-sources (file)
  "Return (PATH . TRUENAME) for directories linked before FILE's first heading.
Only the first 64 KiB are read; repository links sit at the top."
  (let ((directory (file-name-directory file))
        sources)
    (with-temp-buffer
      (insert-file-contents file nil 0 65536)
      (let ((end (if (re-search-forward "^\\*+ " nil t)
                     (match-beginning 0)
                   (point-max))))
        (goto-char (point-min))
        (while (re-search-forward "\\[\\[file:\\([^]]+\\)\\]" end t)
          (let ((path (file-name-as-directory
                       (expand-file-name (match-string 1) directory))))
            (when (and (file-directory-p path)
                       (not (file-in-directory-p path suderman/project-org-root)))
              (push (cons path (file-name-as-directory (file-truename path)))
                    sources))))))
    (delete-dups (nreverse sources))))

(defun suderman/project--file-sources (file)
  "Return FILE's linked source directories, cached by modification time."
  (let ((mtime (file-attribute-modification-time (file-attributes file)))
        (cached (gethash file suderman/project--sources-cache)))
    (cond
     ((null mtime)
      (remhash file suderman/project--sources-cache)
      nil)
     ((equal (car cached) mtime) (cdr cached))
     (t (let ((sources (suderman/project--read-sources file)))
          (puthash file (cons mtime sources) suderman/project--sources-cache)
          sources)))))

(defun suderman/project-source-directories (project)
  "Return PROJECT's existing linked source directories."
  (cl-remove-if-not #'file-directory-p
                    (mapcar #'car (suderman/project--file-sources
                                   (suderman/project--file
                                    (suderman/project-name project))))))

(defun suderman/project--named-for-p (name path)
  "Return non-nil when PATH's last part, without a leading dot, is NAME."
  (equal name (string-remove-prefix
               "." (file-name-nondirectory (directory-file-name path)))))

(defun suderman/project--source-owners ()
  "Return (PREFIX . NAME) for linked source directories, longest first.
A directory linked by one project belongs to it.  A directory linked by
several belongs to the one named like the directory, ignoring a leading
dot, or to none."
  (if (and suderman/project--index
           (< (- (float-time) (car suderman/project--index))
              suderman/project-index-ttl))
      (cdr suderman/project--index)
    (let ((links (make-hash-table :test #'equal))
          owners)
      (when (file-directory-p suderman/project-org-root)
        (dolist (name (directory-files suderman/project-org-root nil "\\`[^.]"))
          (unless (equal name "archive")
            (dolist (source (suderman/project--file-sources
                             (suderman/project--file name)))
              (let ((entry (gethash (cdr source) links)))
                (puthash (cdr source)
                         (cons (cons name (car entry))
                               (cons (car source) (cdr entry)))
                         links))))))
      (maphash
       (lambda (truename entry)
         (let* ((names (sort (delete-dups (car entry)) #'string<))
                (paths (delete-dups (cons truename (cdr entry))))
                (owner (if (cdr names)
                           (cl-find-if (lambda (name)
                                         (cl-some (apply-partially
                                                   #'suderman/project--named-for-p name)
                                                  paths))
                                       names)
                         (car names))))
           (when owner
             (dolist (path paths)
               (push (cons path owner) owners)))))
       links)
      (setq owners (sort owners (lambda (a b) (> (length (car a)) (length (car b))))))
      (setq suderman/project--index (cons (float-time) owners))
      owners)))

(defun suderman/project--source-owner (directory)
  "Return the project owning the linked source directory holding DIRECTORY."
  (cl-loop for (prefix . name) in (suderman/project--source-owners)
           when (and (string-prefix-p prefix directory)
                     (file-directory-p prefix))
           return (suderman/project--named name)))

;; project.el

(defun suderman/project-try-work (directory)
  "Find an Org project containing DIRECTORY, or return nil."
  (let ((directory (file-name-as-directory (expand-file-name directory))))
    (cl-flet ((named-below (base)
                (let ((base (file-name-as-directory (expand-file-name base))))
                  (when (string-prefix-p base directory)
                    (let ((name (car (split-string (substring directory (length base))
                                                   "/" t))))
                      (and name
                           (file-directory-p (expand-file-name name base))
                           (suderman/project--named name)))))))
      (or (named-below suderman/project-org-root)
          (named-below suderman/project-data-root)
          (suderman/project--source-owner directory)))))

(cl-defmethod project-root ((project suderman/project))
  (suderman/project--directory suderman/project-org-root project))

(cl-defmethod project-name ((project suderman/project))
  (suderman/project-name project))

(cl-defmethod project-external-roots ((project suderman/project))
  (let ((data (suderman/project--directory suderman/project-data-root project)))
    (append (suderman/project-source-directories project)
            (and (file-directory-p data) (list data)))))

(cl-defmethod project-buffers ((project suderman/project))
  ;; Ask each buffer's directory, so linked repositories that another project
  ;; owns, and symlinked spellings, agree with `project-current'.
  (cl-remove-if-not
   (lambda (buffer)
     (let ((file (buffer-local-value 'buffer-file-name buffer)))
       (equal project
              (suderman/project-try-work
               (if file
                   (file-name-directory file)
                 (buffer-local-value 'default-directory buffer))))))
   (buffer-list)))

(cl-defmethod project-files ((project suderman/project) &optional dirs)
  ;; Normal file commands include Org and source, but never scan heavy data
  ;; unless the caller explicitly asks for that directory.
  (let* ((root (project-root project))
         (dirs (if (or (null dirs) (equal dirs (list root)))
                   (cons root (suderman/project-source-directories project))
                 dirs))
         (project-files-relative-names (and project-files-relative-names
                                            (= (length dirs) 1))))
    (cl-call-next-method project dirs)))

;; Commands

(defun suderman/project--source-directory ()
  "Return the current project's source directory, asking when it has several."
  (let* ((project (project-current t))
         (sources (and (suderman/project-p project)
                       (suderman/project-source-directories project))))
    (cond
     ((null sources)
      (user-error "No local source directory linked from %s" (project-root project)))
     ((cdr sources) (completing-read "Source directory: " sources nil t))
     (t (car sources)))))

(defun suderman/project--data-directory ()
  "Return the current project's data directory, or report its absence."
  (let* ((project (project-current t))
         (directory (and (suderman/project-p project)
                         (suderman/project--directory suderman/project-data-root project))))
    (unless (and directory (file-directory-p directory))
      (user-error "No local project directory under %s" suderman/project-data-root))
    directory))

(defun suderman/project-open-org ()
  "Open the current project's canonical Org control file."
  (interactive)
  (let* ((project (project-current t))
         (file (and (suderman/project-p project)
                    (suderman/project--file (suderman/project-name project)))))
    (unless (and file (file-exists-p file))
      (user-error "No project Org file for %s" (project-root project)))
    (find-file file)))

(defun suderman/project-source-dired ()
  "Open the current project's local source directory in Dired."
  (interactive)
  (dired (suderman/project--source-directory)))

(defun suderman/project-data-dired ()
  "Open the current project's local data directory in Dired."
  (interactive)
  (dired (suderman/project--data-directory)))

(defun suderman/project-source-shell ()
  "Open a shell in the current project's local source directory."
  (interactive)
  (let* ((project (project-current t))
         (default-directory (suderman/project--source-directory)))
    (shell (format "*%s-source-shell*" (project-name project)))))

(add-hook 'project-find-functions #'suderman/project-try-work)

(provide 'suderman-projects)
;;; suderman-projects.el ends here
