;;; mybuddy-project.el --- One emacs per folder, opened with `e .`  -*- lexical-binding: t -*-

;; `e DIR' (a fish function) starts emacs on DIR as its project:
;;   1. emacs works in that folder,
;;   2. the buffers and window layout from last time come back,
;;   3. the folder's .envrc applies (envrc, set up in init.el),
;;   4. the folder's MyBuddy thread opens in a narrow right sidebar.
;;
;; A folder names its threads in .dir-locals.el, which also covers every
;; folder below it, for example:
;;   ((nil . ((mybuddy-project-threads . ("mybuddy:rezio")))))
;; Folders that name none get `mybuddy-project-default-threads' (Text Editors).
;; On a machine without the MyBuddy chat client there is no sidebar.
;;
;; Saved layouts live in ~/.config/emacs/desktops/, one folder per project,
;; so nothing is written into the project itself.

(require 'desktop)
(require 'seq)

(defvar mybuddy-project-root nil
  "Folder this emacs was opened on with `e', or nil.")

(defvar mybuddy-project-threads nil
  "MyBuddy thread ids for a folder, first one shown in the sidebar.
Set it in the folder's .dir-locals.el.")

(defvar mybuddy-project-default-threads '("mybuddy:text-editors")
  "Threads for a folder whose .dir-locals.el names none.")

(defun mybuddy-project--chat-available-p ()
  "Non-nil when the MyBuddy chat client is installed on this machine."
  (require 'mybuddy-chat nil t))
(put 'mybuddy-project-threads 'safe-local-variable
     (lambda (value) (and (listp value) (seq-every-p #'stringp value))))

(defvar mybuddy-project-sidebar-width 0.33
  "Width of the thread sidebar, as a share of the frame.")

(defun mybuddy-project--desktop-dir (root)
  "Where the saved buffers and layout for ROOT are kept."
  (expand-file-name (concat "desktops/" (md5 (directory-file-name root)) "/")
                    user-emacs-directory))

(defun mybuddy-project--threads (root)
  "The threads ROOT names in its .dir-locals.el (or a parent's)."
  (with-temp-buffer
    (setq default-directory root)
    (let ((enable-local-variables :safe))
      (hack-dir-local-variables-non-file-buffer))
    (or mybuddy-project-threads mybuddy-project-default-threads)))

;;; Chat buffers survive a restart: the saved session records each chat's
;;; thread id, and reopening the session reconnects the chat in its pane.

(defvar mybuddy-project--targets-cache nil
  "Thread list fetched once while a saved session is being restored.")

(defun mybuddy-project--target (peer-id)
  "MyBuddy's description of PEER-ID (name, can-send), or nil."
  (unless mybuddy-project--targets-cache
    (setq mybuddy-project--targets-cache
          (or (ignore-errors
                (mybuddy-chat--targets (mybuddy-chat--fetch-snapshot-sync)))
              'none)))
  (when (listp mybuddy-project--targets-cache)
    (seq-find (lambda (x) (equal (plist-get x :peer-id) peer-id))
              mybuddy-project--targets-cache)))

(defun mybuddy-project--chat-desktop-misc (_dirname)
  "What the saved session keeps for a chat buffer: its thread id."
  mybuddy-chat--peer-id)

(defun mybuddy-project--restore-chat (_file-name buffer-name misc)
  "Reopen the chat for thread MISC as BUFFER-NAME when a session loads."
  (when (and (stringp misc) (mybuddy-project--chat-available-p))
    (let ((buffer (mybuddy-chat--open misc (mybuddy-project--target misc))))
      (with-current-buffer buffer
        (unless (equal (buffer-name) buffer-name)
          (rename-buffer buffer-name t)))
      buffer)))

(add-hook 'mybuddy-chat-mode-hook
          (lambda () (setq-local desktop-save-buffer
                                 #'mybuddy-project--chat-desktop-misc)))
(add-to-list 'desktop-buffer-mode-handlers
             '(mybuddy-chat-mode . mybuddy-project--restore-chat))

;;; Window layout survives a restart.  desktop.el only restores layouts on
;;; graphical displays, so in the terminal we save and put back the layout
;;; ourselves, as part of the same saved session.

(defvar mybuddy-project--saved-layout nil
  "Window layout of the selected frame, saved with the session.")
(add-to-list 'desktop-globals-to-save 'mybuddy-project--saved-layout)

;; Keep which windows are sidebars, so they come back as sidebars.
(dolist (param '((window-side . writable) (window-slot . writable)))
  (add-to-list 'window-persistent-parameters param))

(defun mybuddy-project--remember-layout ()
  "Record the current window layout just before the session is saved."
  (when mybuddy-project-root
    (setq mybuddy-project--saved-layout
          (window-state-get (frame-root-window) t))))
(add-hook 'desktop-save-hook #'mybuddy-project--remember-layout)

(defun mybuddy-project--restore-layout ()
  "Put back the saved layout when desktop.el did not (terminal emacs)."
  (when (and mybuddy-project--saved-layout (not (display-graphic-p)))
    (condition-case nil
        (window-state-put mybuddy-project--saved-layout (frame-root-window) 'safe)
      (error nil))))

(defun mybuddy-project-open-sidebar (&optional peer-id)
  "Show PEER-ID's chat (default: the project's first thread) on the right."
  (interactive)
  (let ((peer-id (or peer-id (car (mybuddy-project--threads
                                   (or mybuddy-project-root default-directory))))))
    (when (and peer-id (mybuddy-project--chat-available-p))
      (let* ((target (mybuddy-project--target peer-id))
             (buffer (mybuddy-chat--open peer-id target))
             (window (display-buffer-in-side-window
                      buffer `((side . right) (slot . 0)
                               (window-width . ,mybuddy-project-sidebar-width)
                               (preserve-size . (t . nil))))))
        (with-current-buffer buffer
          (when mybuddy-project-root
            (setq default-directory mybuddy-project-root))
          (when mybuddy-chat--stopped (mybuddy-chat-reconnect)))
        (when (window-live-p window)
          (set-window-point window (with-current-buffer buffer (point-max))))
        window))))

(defun mybuddy-project-open (dir)
  "Make this emacs the project for DIR: restore its layout, open its thread."
  (interactive "DProject folder: ")
  (let* ((root (file-name-as-directory (expand-file-name dir)))
         (saved (mybuddy-project--desktop-dir root)))
    (setq mybuddy-project-root root
          default-directory root)
    (cd root)
    (make-directory saved t)
    (mybuddy-project--chat-available-p)  ; so saved chat panes can reopen
    (setq mybuddy-project--targets-cache nil)
    (setq desktop-dirname saved
          desktop-path (list saved)
          desktop-save t                        ; save without asking
          desktop-load-locked-desktop 'check-pid
          desktop-restore-eager t)              ; all buffers exist before the layout returns
    (setq mybuddy-project--saved-layout nil)
    (if (desktop-read saved)
        (mybuddy-project--restore-layout)
      (dired root))
    (desktop-save-mode 1)
    (mybuddy-project-open-sidebar)
    (setq mybuddy-project--targets-cache nil)
    ;; Typing happens in the main pane, not the sidebar.
    (let ((main (seq-find (lambda (w) (not (window-parameter w 'window-side)))
                          (window-list nil 'no-minibuf))))
      (when main (select-window main)))
    (message "Project: %s" (abbreviate-file-name root))))

(defun mybuddy-project-start (dir)
  "Used by the `e' shell command: open DIR once emacs has finished starting."
  (add-hook 'window-setup-hook (lambda () (mybuddy-project-open dir)) 90))

(provide 'mybuddy-project)
;;; mybuddy-project.el ends here
