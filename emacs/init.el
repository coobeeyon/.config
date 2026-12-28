;;; init.el --- Mike's Emacs, terminal-first (runs inside zellij + ghostty)  -*- lexical-binding: t -*-

;; Emacs reads this file because ~/.emacs and ~/.emacs.d do not exist.
;; If either of those appears, Emacs reads it instead and ignores this one.

;;------------------------------------------------------------------------------
;; Packages
;; Package compiler chatter stays in the background instead of popping up.
(setq native-comp-async-report-warnings-errors (quote silent))
;; Never pop up the compile log; warnings window only for real errors.
(add-to-list 'display-buffer-alist
             '("\\*Compile-Log\\*" (display-buffer-no-window) (allow-no-window . t)))
(setq warning-minimum-level :error)
(require 'package)
(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
(package-initialize)
(unless (package-installed-p 'use-package)
  (package-refresh-contents)
  (package-install 'use-package))
(require 'use-package)
(setq use-package-always-ensure t)

;; Settings made through M-x customize go here, not into this file.
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(load custom-file 'noerror)

;;------------------------------------------------------------------------------
;; Look
(setq inhibit-startup-screen t
      initial-scratch-message ""
      visible-bell t)
(tool-bar-mode -1)
(menu-bar-mode -1)
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))
;; Solarized Dark, to match ghostty ("iTerm2 Solarized Dark") and zellij ("solarized-dark").
(use-package solarized-theme
  :config (load-theme 'solarized-dark t))
(column-number-mode 1)
(show-paren-mode 1)
(global-hl-line-mode 1)
(setq-default fill-column 100)
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'prog-mode-hook #'display-fill-column-indicator-mode)

;;------------------------------------------------------------------------------
;; Eye candy (icons come from ghostty's built-in Nerd Font symbols)
(use-package nerd-icons)

;; Status line at the bottom of each window: file icon, git branch, errors.
(use-package doom-modeline
  :init (setq doom-modeline-icon t      ; off by default in a terminal
              doom-modeline-buffer-file-name-style 'relative-from-project)
  :config (doom-modeline-mode 1))

;; Show a live word count in text buffers and modes derived from text-mode.
(add-hook 'text-mode-hook
          (lambda ()
            (setq-local doom-modeline-enable-word-count t
                        doom-modeline-continuous-word-count-modes (list major-mode))))

;; Start page: recent files and projects instead of an empty buffer.
(use-package dashboard
  :init (setq dashboard-startup-banner 'logo
              dashboard-center-content t
              dashboard-items '((recents . 8) (projects . 5))
              dashboard-projects-backend 'project-el
              dashboard-display-icons-p t
              dashboard-icon-type 'nerd-icons
              dashboard-set-heading-icons t
              dashboard-set-file-icons t)
  :config (dashboard-setup-startup-hook))

;; Icons in file listings (dired) and in the file/command picker.
(use-package nerd-icons-dired
  :hook (dired-mode . nerd-icons-dired-mode))
(use-package nerd-icons-completion
  :config (nerd-icons-completion-mode 1))

;; Matching brackets in different colors; TODO/FIXME highlighted.
(use-package rainbow-delimiters
  :hook (prog-mode . rainbow-delimiters-mode))
(use-package hl-todo
  :config (global-hl-todo-mode 1))

;; Marks in the left margin for lines changed since the last git commit.
(use-package diff-hl
  :demand t                             ; :hook alone would delay loading until magit runs
  :config
  (global-diff-hl-mode 1)
  (unless (display-graphic-p) (diff-hl-margin-mode 1))
  :hook (magit-post-refresh . diff-hl-magit-post-refresh))

;; Solid line between side-by-side windows instead of a column of |.
(unless standard-display-table
  (setq standard-display-table (make-display-table)))
(set-display-table-slot standard-display-table 'vertical-border ?│)

;;------------------------------------------------------------------------------
;; Editing
(setq-default indent-tabs-mode nil
              tab-width 4)
(setq sentence-end-double-space nil
      require-final-newline t)
(add-hook 'before-save-hook #'delete-trailing-whitespace)
(delete-selection-mode 1)               ; typing replaces the selected text
(global-auto-revert-mode 1)             ; pick up edits the AI makes on disk
(setq auto-revert-verbose nil)
(savehist-mode 1)                       ; remember minibuffer history
(save-place-mode 1)                     ; reopen files where you left off
(recentf-mode 1)

;; Backups and autosaves in one place, no lock files.
(let ((backups (expand-file-name "backups/" user-emacs-directory))
      (autosaves (expand-file-name "autosaves/" user-emacs-directory)))
  (make-directory backups t)
  (make-directory autosaves t)
  (setq backup-directory-alist `((".*" . ,backups))
        auto-save-file-name-transforms `((".*" ,autosaves t))
        create-lockfiles nil))

;;------------------------------------------------------------------------------
;; Terminal
(xterm-mouse-mode 1)                    ; click and scroll in the terminal
;; Copy (M-w, C-w) also goes to the desktop clipboard, through the terminal.
(setq xterm-extra-capabilities '(setSelection))
;; C-z suspends Emacs in a terminal, easy to hit by accident; make it undo.
(global-set-key (kbd "C-z") #'undo)

;;------------------------------------------------------------------------------
;; Finding things (built-in, works like ido)
(fido-vertical-mode 1)

;; Shows the keys that can follow a prefix like C-x, after a short pause.
(use-package which-key
  :config (which-key-mode 1))

;;------------------------------------------------------------------------------
;; MyBuddy chat: M-x mybuddy-chat, pick a peer, type at the prompt, RET sends.
;; Loads from the stable copy of MyBuddy's main branch, not the dev checkout.
(use-package circe :defer t)            ; provides lui, the chat buffer
(use-package websocket :defer t)        ; the live connection to the thread
(use-package mybuddy-chat
  :ensure nil
  :if (file-directory-p "/home/mdaum/.mybuddy/clients/mybuddy-main/clients/emacs")
  :load-path "/home/mdaum/.mybuddy/clients/mybuddy-main/clients/emacs"
  :commands mybuddy-chat)
;; Let the thread of an open chat buffer run lisp in this emacs.
;; C-c C-e in a chat buffer turns it off/on; every form is logged in
;; *mybuddy-eval-log* (M-x mybuddy-chat-eval-log).
(setq mybuddy-chat-allow-eval t)

;;------------------------------------------------------------------------------
;; Git
(use-package magit
  :bind ("C-x g" . magit-status))

;;------------------------------------------------------------------------------
;; File listings (dired) show just names; press ( to toggle the details.
(add-hook 'dired-mode-hook #'dired-hide-details-mode)

;;------------------------------------------------------------------------------
;; Projects: `e DIR' in the shell opens one emacs on DIR (see lisp/mybuddy-project.el)
(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))
(require 'mybuddy-project)

;; The folder's .envrc (direnv) applies inside emacs too.  Keep this last.
(use-package envrc
  :config (envrc-global-mode 1))

;;; init.el ends here
