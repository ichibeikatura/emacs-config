;; -*- lexical-binding: t; -*-

;;; Native Compilation
;; comp-run.el 所属なので after-load 'comp ではなく直接 setq する
(setq native-comp-async-jobs-number 12)
(setq byte-compile-warnings '(not obsolete))

;;; Elpaca ブートストラップ
(defvar elpaca-installer-version 0.12)
(defvar elpaca-directory (expand-file-name "elpaca/" user-emacs-directory))
(defvar elpaca-builds-directory (expand-file-name "builds/" elpaca-directory))
(defvar elpaca-sources-directory (expand-file-name "sources/" elpaca-directory))
(defvar elpaca-order '(elpaca :repo "https://github.com/progfolio/elpaca.git"
                              :ref nil :depth 1 :inherit ignore
                              :files (:defaults "elpaca-test.el" (:exclude "extensions"))
                              :build (:not elpaca-activate)))
(let* ((repo  (expand-file-name "elpaca/" elpaca-sources-directory))
       (build (expand-file-name "elpaca/" elpaca-builds-directory))
       (order (cdr elpaca-order))
       (default-directory repo))
  (add-to-list 'load-path (if (file-exists-p build) build repo))
  (unless (file-exists-p repo)
    (make-directory repo t)
    (when (<= emacs-major-version 28) (require 'subr-x))
    (condition-case-unless-debug err
        (if-let* ((buffer (pop-to-buffer-same-window "*elpaca-bootstrap*"))
                  ((zerop (apply #'call-process `("git" nil ,buffer t "clone"
                                                  ,@(when-let* ((depth (plist-get order :depth)))
                                                      (list (format "--depth=%d" depth) "--no-single-branch"))
                                                  ,(plist-get order :repo) ,repo))))
                  ((zerop (call-process "git" nil buffer t "checkout"
                                        (or (plist-get order :ref) "--"))))
                  (emacs (concat invocation-directory invocation-name))
                  ((zerop (call-process emacs nil buffer nil "-Q" "-L" "." "--batch"
                                        "--eval" "(byte-recompile-directory \".\" 0 'force)")))
                  ((require 'elpaca))
                  ((elpaca-generate-autoloads "elpaca" repo)))
            (progn (message "%s" (buffer-string)) (kill-buffer buffer))
          (error "%s" (with-current-buffer buffer (buffer-string))))
      ((error) (warn "%s" err) (delete-directory repo 'recursive))))
  (unless (require 'elpaca-autoloads nil t)
    (require 'elpaca)
    (elpaca-generate-autoloads "elpaca" repo)
    (let ((load-source-file-function nil)) (load "./elpaca-autoloads"))))
(add-hook 'after-init-hook #'elpaca-process-queues)
(elpaca `(,@elpaca-order))

(elpaca elpaca-use-package
  (elpaca-use-package-mode))
;; ここで待たないと以降の use-package の :ensure が package.el に落ちる
(elpaca-wait)

;; パス系の設定を他の全パッケージより先に確定させるため同期ロードする
(use-package no-littering
  :ensure t
  :demand t
  :config
  (setq auto-save-file-name-transforms
        `((".*" ,(no-littering-expand-var-file-name "auto-save/") t)))
  (setq backup-directory-alist
        `((".*" . ,(no-littering-expand-var-file-name "backup/"))))
  ;; version-control 等は emacs ブロックの :custom で設定
  (setq kept-new-versions 5)
  (setq kept-old-versions 3)
  ;; init.el に書き込ませないため。読み込みはしない
  (setq custom-file (no-littering-expand-etc-file-name "custom.el")))
(elpaca-wait)

;; set-local (Emacs 31) が無い 31.0.50 スナップショット向け。vertico や magit が使う
(unless (fboundp 'set-local)
  (defun set-local (variable value)
    "Make VARIABLE buffer local and set it to VALUE."
    (set (make-local-variable variable) value)))

;;; Emacs 基本設定 & グローバルキーバインド
(use-package emacs
  :custom
  (undo-limit 67108864)
  (undo-strong-limit 100663296)
  (undo-outer-limit 1006632960)
  ;; 置換後の文字列を入力中にプレビューする (Emacs 32)
  (query-replace-show-preview #'replace-preview-both)
  (backup-by-copying t)
  (version-control t)
  (delete-old-versions t)
  :init
  ;; コーディング優先度をリセットするので先に呼ぶ
  (set-language-environment 'Japanese)
  ;; Mplus 1 code が半角で描く … — ― を幅1にする（dirvish の列ずれ対策）。言語環境の設定より後に置く
  (dolist (c '(?… ?— ?―))
    (set-char-table-range char-width-table c 1))
  (prefer-coding-system 'utf-8)
  (set-file-name-coding-system 'utf-8)
  (setenv "LANG" "ja_JP.UTF-8")
  (setq use-short-answers t
        create-lockfiles nil
        enable-recursive-minibuffers t
        read-extended-command-predicate #'command-completion-default-include-p
        kill-ring-max 200)
  (setq auth-sources `(,(expand-file-name "~/.authinfo.gpg")))
  (setq minibuffer-prompt-properties
        '(read-only t cursor-intangible t face minibuffer-prompt))
  ;; cursor-intangible はこのモードが無いと効かない
  (add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)
  (setq split-width-threshold nil)
  (setq auto-window-vscroll nil)
  (setq fast-but-imprecise-scrolling t)
  ;; 字下げにタブ文字を使わない
  (setq-default indent-tabs-mode nil)
  (add-to-list 'auto-mode-alist '("\\.txt\\'" . markdown-ts-mode-maybe))
  (setq ffap-machine-p-known 'reject)
  :bind
   ("M-{" . tab-previous)
   ("M-}" . tab-next)
   ("C-<tab>" . tab-next)
   ("C-S-<tab>" . tab-previous)
   ("C-x C-b" . bs-show)
   ("C-c C-b" . ibuffer)
   ("C-c C-o" . revert-buffer-quick)
   ([remap find-file] . find-file-at-point)
   ("C-M-s" . isearch-forward)
   ("M-=" . count-words-region)
   ("C-h" . backward-delete-char)
   ("C-c o" . browse-url-at-point)
   ("C-c C-f" . consult-fd)
   ("C-c C-j" . open-junk-file)
   ("C-]" . hippie-expand)
   ("C-\\" . dabbrev-expand)
   ("C-q" . my/epub-convert)
   ("C-c d" . my/insert-diary-entry)
  ;; dired や org のモードマップに勝つよう :bind* にする
  :bind*
   ("C-t" . switch-to-next-buffer)
   ("C-M-t" . switch-to-prev-buffer)
   )

;;; load-path
;; 個人用 Lisp は user-lisp/ に置く。読み込みとコンパイルは Emacs 31 の prepare-user-lisp 任せ

;;; macOS 固有設定
(when (eq system-type 'darwin)
  (setq ns-alternate-modifier 'super
        ns-command-modifier 'meta)
  (setq ns-use-proxy-icon nil)
  ;; PATH は early-init.el で設定
  )

;; startup.el が init.el をこの文字列で検索するので、この形のまま動かさない
(setq inhibit-startup-echo-area-message "mck")

(with-eval-after-load 'warnings
  (add-to-list 'warning-suppress-log-types '(files missing-lexbind-cookie))
  (add-to-list 'warning-suppress-types '(files missing-lexbind-cookie)))

;;; 表示・UI
(blink-cursor-mode -1)
(setq-default cursor-type 'bar)
;; hl-line を出さないバッファ。既定値に *Ilist* と dirvish を足す
(setq global-hl-line-buffers
      '(not (or (lambda (b) (buffer-local-value 'cursor-face-highlight-mode b))
                (lambda (b) (string-match-p "\\` " (buffer-name b)))
                minibufferp
                "\\`\\*Ilist\\*\\'"
                "\\`\\*dirvish-")))
(global-hl-line-mode 1)
(fringe-mode 0)
(set-display-table-slot standard-display-table 'wrap ?\ )
(setq truncate-partial-width-windows nil
      show-paren-delay 0)

;;; 配列 (Dvorak)
(setq skk-henkan-show-candidates-keys
      '(?a ?o ?e ?u ?i ?d ?h ?t ?n ?s ?-))

(defconst my-dvorak-translation-table
  "\C-@\C-a\C-b\C-c\C-d\C-e\C-f\C-g\C-h\011\012\C-k\C-l\C-m\C-n\C-o\C-p\C-q\C-r\C-s\C-t\C-u\C-v\C-w\C-x\C-y\C-z\C-[\C-\\\C-]\C-^\C-_\040!_#$%&-()*+w\\vz0123456789SsW=VZ@AXJE>UIDCHTNMBRL\"POYGK<QF:[/]^|`axje.uidchtnmbrl'poygk,qf;{?}~\C-?"
  "Pre-calculated Dvorak translation table.")

(defun dvorak ()
  "Switch to Dvorak layout instantly."
  (interactive)
  (setq keyboard-translate-table my-dvorak-translation-table))


(defun qwerty ()
  "Switch to Qwerty layout instantly."
  (interactive)
  (setq keyboard-translate-table nil)
  (message "Input: Qwerty"))

(dvorak)

;;; 文字コード・濁点分離対策

(defun my/nfc-compose-string (string)
  "STRING を NFC にし、元の文字のテキストプロパティを引き継ぐ。"
  (let ((normalized (ucs-normalize-NFC-string (substring-no-properties string))))
    (if (equal string normalized)
        string
      ;; NFD に分解した文字ごとに、元の出現順で属性を対応付ける
      (let ((properties (make-hash-table :test #'eql)))
        (dotimes (i (length string))
          (dolist (char (string-to-list
                        (ucs-normalize-NFD-string (char-to-string (aref string i)))))
            (push (text-properties-at i string) (gethash char properties))))
        (maphash (lambda (char values)
                   (puthash char (nreverse values) properties))
                 properties)
        (dotimes (i (length normalized))
          (let (props)
            (dolist (char (string-to-list
                          (ucs-normalize-NFD-string (char-to-string (aref normalized i)))))
              (let ((source-props (pop (gethash char properties))))
                (while source-props
                  (let ((key (pop source-props))
                        (value (pop source-props)))
                    (unless (plist-member props key)
                      (setq props (plist-put props key value)))))))
            (set-text-properties i (1+ i) props normalized))))
      normalized)))

(defun my/normalize-nfc-region (beg end)
  "BEG から END を、位置と文字属性を保ちながら NFC 正規化する。"
  (when (and (not buffer-read-only) enable-multibyte-characters)
    (require 'ucs-normalize)
    (let ((deactivate-mark deactivate-mark)
          (case-fold-search nil))
      (save-match-data
        (save-excursion
          (save-restriction
            (narrow-to-region beg end)
            (goto-char (point-min))
            ;; 合成の候補になる箇所だけを処理する
            (while (re-search-forward ucs-normalize-nfc-quick-check-regexp nil t)
              (let* ((starter (char-after (match-beginning 0)))
                     (start (match-beginning 0))
                     (from (if (or (= start (point-min))
                                   (and (= 0 (ucs-normalize-ccc starter))
                                        (not (memq starter ucs-normalize-combining-chars))))
                               start
                             (1- start)))
                     (to (if (looking-at ucs-normalize-combining-chars-regexp)
                             (match-end 0)
                           (1+ start))))
                (if (text-property-not-all from to 'read-only nil)
                    (goto-char to)
                  (let* ((source (buffer-substring from to))
                         (normalized (my/nfc-compose-string source)))
                    (unless (equal source normalized)
                      ;; 差分置換なので point や mark がずれない
                      (replace-region-contents from to normalized))
                    (goto-char (+ from (length normalized)))))))))))))

(defun my/normalize-nfc-string (string)
  "STRING を文字属性を保ちながら NFC 正規化する。"
  (with-temp-buffer
    (insert string)
    (my/normalize-nfc-region (point-min) (point-max))
    (buffer-string)))

(defun my/normalize-nfc-buffer ()
  "バッファ全体を NFC 正規化する。"
  (interactive)
  (save-restriction
    (widen)
    (my/normalize-nfc-region (point-min) (point-max))))
(add-hook 'find-file-hook #'my/normalize-nfc-buffer)
(add-hook 'before-save-hook #'my/normalize-nfc-buffer)

;; 貼り付けはどれも insert-for-yank を通る
(define-advice insert-for-yank (:around (orig string) nfc-normalize)
  (let ((beg (point)))
    (funcall orig string)
    (my/normalize-nfc-region beg (point))))

;; クリップボードは kill-ring に入る時点で NFC にする
(define-advice gui-get-selection (:filter-return (s) nfc-normalize)
  (if (stringp s) (my/normalize-nfc-string s) s))

;; 保存時の書き換え（末尾の改行など）でリージョンが消えるのを防ぐ
(defun my/save-buffer-keep-mark (fn &rest args)
  "FN の実行中に立った `deactivate-mark' を捨てる。"
  (let ((deactivate-mark deactivate-mark))
    (apply fn args)))
(advice-add 'basic-save-buffer :around #'my/save-buffer-keep-mark)

;;;フォント設定
;; SHG30 は「ＳＨ Ｇ30-M」。名前表が Shift_JIS なので macOS では化けた名前で見える
(defvar my-font-alist '(("Mplus" . "Mplus 1 code") ("PlemolJP" . "PlemolJP Console NF") ("SHG30" . "ÇrÇg Çf30-M")))
(defvar my-current-font-name "Mplus 1 code")
(defvar my-current-font-size 14)

(defun my--apply-font-to-new-frame (f)
  "新規グラフィカルフレーム F に現在のフォント設定を適用。"
  (when (display-graphic-p f)
    (set-face-attribute 'default f
                        :font (format "%s-%d" my-current-font-name my-current-font-size))))

(defun my-apply-font-config ()
  (add-hook 'after-make-frame-functions #'my--apply-font-to-new-frame))

(defun my--apply-font-now ()
  "現在のフレームにフォントを適用"
  (when (display-graphic-p)
    (set-face-attribute 'default nil
                        :font (format "%s-%d" my-current-font-name my-current-font-size))))

(defun my/change-font ()
  "対話的にフォントを変更"
  (interactive)
  (let* ((choice (completing-read "Font: " my-font-alist nil t nil nil
                                  (or (car (rassoc my-current-font-name my-font-alist))
                                      (caar my-font-alist))))
         (font (or (cdr (assoc choice my-font-alist))
                   (user-error "登録済みのフォントを選択してください")))
         (size (read-number "Size: " my-current-font-size)))
    (setq my-current-font-name font
          my-current-font-size size)
    (my-apply-font-config)
    (my--apply-font-now)))

(my-apply-font-config)
(my--apply-font-now)

(use-package transient
  :ensure t
  :bind
  ("C-c t" . my/outline-menu)
  :config
  (require 'outline)
  (setq transient-align-variable-pitch t)
  (transient-define-prefix my/outline-menu ()
    "Custom Menu"
    [["表示"
      ("h" "見出表示"    outline-hide-body)
      ("a" "全て表示"     outline-show-all)
      ("m" "装飾切替"      markdown-ts-toggle-hide-markup)]
     ["タブ"
      ("d" "Close"                   tab-bar-close-tab)
      ("n" "Newtab"                     tab-bar-new-tab)]
     ["校正"
      ("b" "バッファを校正"          proofreader-send-buffer)
      ("r" "選択部分を校正"          proofreader-send-region)
      ("i" "対話的に置き換え"        proofreader-apply-interactive)
      ("A" "一括置き換え"            proofreader-apply)
      ("o" "校正ファイルを開く"      proofreader-open-json)]
     ["AI"
      ("z" "zellij-send"        zellij-send)
      ("k" "agent-desk"         agent-desk)]
     ]))

(use-package tab-bar
  :ensure nil
  :custom
  (tab-bar-new-tab-choice "*scratch*")
  (tab-bar-new-tab-to 'rightmost)
  ;; 隠れたタブに出ていたバッファが kill されても、戻ったときに
  ;; "This window displayed the buffer ..." の案内を出さず別のバッファを出す
  (tab-bar-select-restore-windows nil)
  ;; tab-bar 既定のキーを作らせない (Emacs 31)
  (tab-bar-define-keys nil))

(use-package vim-tab-bar
  :ensure t
  :config
  (vim-tab-bar-mode 1))

;;; Nerd Icons
(use-package nerd-icons
  :ensure t
  :defer t
  )

;;; 補完エコシステム
(use-package vertico
  :ensure t
  :custom
  (vertico-count 18)
  (vertico-resize nil)
  (vertico-cycle t)
  ;; 並び順は vertico-prescient-mode が決める（vertico-sort-function は効かない）
  :init
  (vertico-mode 1)
  :config
  (require 'vertico-directory)
  (setq completion-category-overrides
        '((file (styles basic partial-completion orderless))))
  (keymap-set vertico-map "RET" #'vertico-directory-enter)
  (keymap-set vertico-map "DEL" #'vertico-directory-delete-char)
  ;; C-' をもう一度押したら閉じる（そのままだと入れ子で開く）
  (keymap-set vertico-map "C-'" #'abort-minibuffers))

(use-package orderless
  :ensure t
  :custom
  (completion-styles '(orderless basic)))

(use-package marginalia
  :ensure t
  :custom
  (marginalia-align 'right)
  (marginalia-align-offset -2)
  :init
  (marginalia-mode 1))

(use-package consult
  :ensure t
  :bind
  (("C-s" . consult-line)
   ("C-M-l" . consult-outline)
   ("C-;" . consult-history)
   ("C-M-y" . consult-yank-pop)
   ("C-'" . consult-buffer)
   ;; プロジェクトのバッファと、履歴にあるプロジェクトのファイル
   ("M-\"" . consult-project-buffer)
   ("M-g M-g" . consult-goto-line)
   ("C-c C-s" . consult-ripgrep)
   ("C-x C-y" . consult-recent-file))
  :custom
  (consult-async-refresh-delay 0.1)
  (consult-narrow-key "?")
  ;; ディレクトリはプレビューしない（dirvish が候補のバッファを kill する）
  (consult-preview-excluded-files '("\\`/[^/|:]+:" "\\.gpg\\'" "/\\'")))

(use-package nerd-icons-completion
  :ensure t
  :after marginalia
  :hook
  (marginalia-mode . nerd-icons-completion-marginalia-setup)
  :init
  (nerd-icons-completion-mode 1))

;;; テーマ
;; modus-themes の派生なので、設定は modus-themes-* で行う
(use-package ef-themes
  :ensure t
  :demand t
  :bind
  ;; テーマの選択は C-c C-t (`my/theme-select')
  ("C-c C-r" . ef-themes-toggle)
  :custom
  (modus-themes-to-toggle '(ef-kassio ef-owl))
  ;; Markdown の見出しにも効く
  (modus-themes-headings
   '((1 . (1.5))
     (2 . (1.3))
     (3 . (1.15))
     (4 . (1.05))
     (t . (1.0)))))

;; 低グレアの配色集。MELPA に無い
(use-package au-themes
  :ensure (au-themes
           :url "https://github.com/szymonwilczek/au-themes")
  :demand t
  :config
  ;; au の autoload の後でないと見つからないので、既定のテーマはここで当てる
  (load-theme 'au-whispergrove-day t))

(defun my/theme-select ()
  "modus・ef・au のテーマを明暗で分けた一覧から、プレビューしながら選ぶ。"
  (interactive)
  (require 'consult)
  (let* ((saved (car custom-enabled-themes))
         (background (lambda (name)
                       (plist-get (get (intern name) 'theme-properties)
                                  :background-mode)))
         ;; 名前順のまま明るいものを前へ
         (themes (mapcar #'symbol-name
                         (sort (copy-sequence (modus-themes-get-all-known-themes))
                               #'string<)))
         (themes (append (seq-filter (lambda (n) (eq (funcall background n) 'light)) themes)
                         (seq-remove (lambda (n) (eq (funcall background n) 'light)) themes))))
    (consult--read
     themes
     :prompt "Theme: "
     :require-match t
     :category 'theme
     :sort nil
     :history 'consult--theme-history
     :default (and saved (symbol-name saved))
     :group (lambda (cand transform)
              (if transform
                  cand
                (capitalize (format "%s" (funcall background cand)))))
     :lookup (lambda (selected &rest _)
               (or (and selected (intern-soft (car (member selected themes))))
                   saved))
     ;; C-g のときは theme が nil なので元のテーマに戻る
     :state (lambda (action theme)
              (with-selected-window (or (active-minibuffer-window)
                                        (selected-window))
                (pcase action
                  ('return (consult-theme (or theme saved)))
                  ((and 'preview (guard theme)) (consult-theme theme))))))))

(keymap-global-set "C-c C-t" #'my/theme-select)


;;; Which Key (Emacs 30+ built-in)
(use-package which-key
  :ensure nil
  :custom
  (which-key-max-description-length 40)
  (which-key-use-C-h-commands t)
  :init
  (which-key-mode 1))

;;; Midnight
(use-package midnight
  :init
  (midnight-mode 1))

;;; ユーティリティ
(use-package uptimes
  :ensure t)

(use-package kreplace
  :ensure (kreplace
           :url "https://github.com/ichibeikatura/kreplace")
  :defer t
  :bind ("C-c C-y" . kreplace))

(use-package kanahen
  :ensure nil
  :no-require t
  :bind ("C-c y" . kanahen)
  :init
  (defun kanahen (beg end)
    "リージョンのカタカナをひらがなに変換する。リージョン未選択時はエラー。"
    (interactive
     (if (use-region-p)
         (list (region-beginning) (region-end))
       (user-error "リージョンを選択してください")))
    (japanese-hiragana-region beg end)))

;; *Ilist* の見出し用フェイス。継承すると :height まで付くので色だけ取り込む
(dotimes (i 6)
  (custom-declare-face (intern (format "my/imenu-list-heading-%d" (1+ i)))
                       '((t :inherit imenu-list-entry-face))
                       (format "*Ilist* の見出しレベル %d 用フェイス。" (1+ i))))

(defun my/imenu-list-sync-heading-colors (&rest _)
  "*Ilist* の見出しフェイスの色を、本文の見出し色に合わせる。"
  (dotimes (i 6)
    (let ((src (intern (format "modus-themes-heading-%d" (1+ i))))
          (dst (intern (format "my/imenu-list-heading-%d" (1+ i)))))
      (when (facep src)
        (set-face-attribute dst nil
                            :foreground (face-attribute src :foreground nil t))))))

(defvar imenu-list--displayed-buffer)

(defvar my/imenu-list-heading-indent 0.7
  "*Ilist* の見出し1レベルあたりの字下げ幅。単位は文字幅で、小数可。")

(defun my/imenu-list-fontify-markdown-headings ()
  "*Ilist* の Markdown 見出しをレベル別の色と字下げにする。
# は消さずに隠す（消すと `imenu-list--line-entries' がずれる）。"
  (when (and (boundp 'imenu-list--displayed-buffer)
             (buffer-live-p imenu-list--displayed-buffer)
             (memq (buffer-local-value 'major-mode imenu-list--displayed-buffer)
                   '(markdown-ts-mode markdown-ts-view-mode)))
    (let ((inhibit-read-only t))
      (save-excursion
        (goto-char (point-min))
        (while (re-search-forward "^ *\\(#+ \\)" nil t)
          (let* ((beg (match-beginning 1))
                 (end (match-end 1))
                 (bol (line-beginning-position))
                 (eol (line-end-position))
                 (level (min 6 (- (- end beg) 1)))
                 (face (intern (format "my/imenu-list-heading-%d" level))))
            ;; 本文から引きずった face や invisible を落とす
            (remove-list-of-text-properties bol eol '(face display invisible))
            (put-text-property beg end 'display
                               `(space :width ,(* level my/imenu-list-heading-indent)))
            (put-text-property bol eol 'face face)
            ;; ボタンの face が優先されるので、そちらも替える
            (when-let* ((button (button-at beg)))
              (button-put button 'face face))))))))

(use-package imenu-list
  :ensure t
  :bind ("C-c n" . imenu-list-smart-toggle)
  :custom
  (imenu-list-position 'left)
  (imenu-list-size 40)
  (imenu-list-auto-resize nil)
  :config
  ;; 素のモードラインだと他の窓と高さがずれる
  (remove-hook 'imenu-list-major-mode-hook #'imenu-list--set-mode-line)
  (defun my/imenu-list-modeline ()
    "*Ilist* に最小構成の doom-modeline を設定する。
第2引数を渡すと全バッファのモードラインが変わるので渡さない。"
    (doom-modeline-set-modeline 'my-ilist))
  (add-hook 'imenu-list-major-mode-hook #'my/imenu-list-modeline)

  ;; 見出しのレベルは imenu の深さではなく # の数で判定する
  (my/imenu-list-sync-heading-colors)
  (add-hook 'enable-theme-functions #'my/imenu-list-sync-heading-colors)
  (advice-add 'imenu-list-insert-entries :after
              #'my/imenu-list-fontify-markdown-headings))

;;; Tree-sitter
(use-package treesit
  :ensure nil
  :custom
  ;; グラマ未導入でも text-mode に落ちず導入を尋ねる。t だと全言語で聞かれる
  (treesit-enabled-modes '(markdown-ts-mode))
  (treesit-auto-install-grammar 'ask))

;;; Markdown
;; Emacs 32 同梱の markdown-ts-mode

(defun my/markdown-paste-image-macos ()
  "クリップボードの画像を一意なファイル名で保存し、リンクを挿入する。"
  (interactive)
  (barf-if-buffer-read-only)
  (unless (eq system-type 'darwin)
    (user-error "This function is for macOS only"))
  (unless (executable-find "pngpaste")
    (user-error "pngpaste is not installed"))

  (let ((img-dir (expand-file-name "images/" default-directory)))
    (make-directory img-dir t)
    ;; 名前の衝突を避けるため先にファイルを確保する
    (let* ((img-path (make-temp-file
                      (expand-file-name (format-time-string "%Y%m%d_%H%M%S-") img-dir)
                      nil ".png"))
           (rel-path (file-relative-name img-path default-directory))
           inserted)
      (unwind-protect
          (if (zerop (call-process "pngpaste" nil nil nil img-path))
              (progn
                ;; 装飾を隠してもリンクが見えるよう alt を入れる
                (insert (format "![%s](%s)" (file-name-base img-path) rel-path))
                (setq inserted t)
                (message "Saved: %s" rel-path))
            (user-error "pngpaste failed; ensure an image is in the clipboard"))
        (unless inserted
          (delete-file img-path))))))

(defun my/markdown-view ()
  "現在のバッファを読み取り専用の Markdown ビューにする。"
  (interactive)
  (markdown-ts-view-mode))

(defun my/markdown-edit ()
  "Markdown ビューから編集モードに戻る。"
  (interactive)
  (markdown-ts-mode)
  ;; view-mode の read-only を降ろす
  (setq buffer-read-only nil))

;; 同梱版では autoload されていない
(autoload 'markdown-ts-toggle-hide-markup "markdown-ts-mode" nil t)
(autoload 'markdown-ts-toggle-inline-images "markdown-ts-mode" nil t)

(defun my/markdown-readable-spacing ()
  "Markdown バッファの行間を上下均等に広げる (Emacs 31)。"
  (setq-local line-spacing '(0.125 . 0.125)))

(use-package markdown-ts-mode
  :defer t
  :custom
  ;; 装飾を隠し画像を出したまま編集する
  (markdown-ts-hide-markup t)
  (markdown-ts-inline-images t)
  (markdown-ts-image-max-width 'window)
  (markdown-ts-fontify-code-blocks-natively t)
  ;; nil だと変換のたびに聞かれる
  (markdown-ts-default-converter '(html . pandoc))
  ;; eww ではなく OS のブラウザで開く
  (markdown-ts-convert-display-function #'browse-url-of-file)
  :hook ((markdown-ts-mode markdown-ts-view-mode) . my/markdown-readable-spacing)
  :config
  ;; 既定のキーを消す。派生モードも同じマップを参照するので setq ではなく setcdr
  (setcdr markdown-ts-mode-map nil)
  (keymap-set markdown-ts-mode-map "C-c I" #'my/markdown-paste-image-macos)
  (keymap-set markdown-ts-mode-map "C-c C-i" #'markdown-ts-toggle-inline-images)
  (keymap-set markdown-ts-mode-map "C-c v" #'my/markdown-view)
  ;; view 側の n/p/f/b/q は special-mode-map のまま
  (keymap-set markdown-ts-view-mode-map "e" #'my/markdown-edit))

(use-package uniquify
  :custom
  (uniquify-ignore-buffers-re "^\\*"))

(use-package super-save
  :ensure t
  :custom
  (super-save-auto-save-when-idle t)
  (super-save-idle-duration 1)
  (save-silently t)
  :config
  (super-save-mode 1))

;; *scratch* を remember-notes にして中身を残す
(defun my/remember-notes-home-directory ()
  "ノートバッファの作業ディレクトリをホームにする（既定は var/remember/）。"
  (setq default-directory (expand-file-name "~/")))

(use-package remember
  :ensure nil
  :custom
  (remember-notes-buffer-name "*scratch*")
  (initial-buffer-choice #'remember-notes)
  :hook (remember-notes-mode . my/remember-notes-home-directory))

(use-package savehist
  :custom
  (savehist-additional-variables '(kill-ring))
  :hook (after-init . savehist-mode))

(use-package saveplace
  :custom
  ;; 終了時だけでなく5分ごとに書き出す (Emacs 31)
  (save-place-autosave-interval 300)
  :hook (after-init . save-place-mode))

;;; Auto Revert
(use-package autorevert
  :defer t
  :custom
  (auto-revert-interval 1)
  :init
  (run-with-idle-timer 1.0 nil #'global-auto-revert-mode))

;;; 検索ツール
(use-package deadgrep
  :ensure t
  :defer t
  :bind ("C-c S" . deadgrep)
  :custom
  (deadgrep-extra-arguments '("--no-ignore-vcs")))

;;; Disable Mouse
(use-package disable-mouse
  :ensure t
  :init
  (global-disable-mouse-mode 1))

;;; Recentf
(use-package recentf
  :defer t
  :custom
  (recentf-max-saved-items 2000)
  (recentf-auto-cleanup 'never)
  (recentf-exclude '("^/tmp/"
                     "/\\.git/"))
  :init
  (run-with-idle-timer 1 nil #'recentf-mode)
  :config
  ;; 終了時だけでなく、掃除のついでに黙って保存する
  (defun my/recentf-cleanup-and-save ()
    "recentf の一覧を掃除して、ファイルに書き出す。"
    (let ((recentf-show-messages nil))
      (recentf-cleanup)
      (recentf-save-list)))
  (run-with-idle-timer 600 t #'my/recentf-cleanup-and-save))

(use-package recentf-ext
  :ensure t
  :after recentf)

;;; Lookup
(use-package lookup
  :defer t
  :commands (lookup lookup-region lookup-pattern lookup-word lookup-select-search-pattern)
  :bind
  (("C-x l" . lookup)
   ("C-x '" . lookup-word)
   ("C-x L" . lookup-select-search-pattern))
  :custom
  (lookup-enable-splash nil)
  (lookup-max-hits 0)
  (lookup-max-text 0)
  (lookup-window-height 0.16)
  (lookup-search-agents
   '((ndebs "/usr/local/share/dict/hyogen/")
     (ndebs "/usr/local/share/dict/saiji/")
     (ndebs "/usr/local/share/dict/KENCHU/")
     (ndebs "/usr/local/share/dict/KOJIEN5/")
     (ndebs "/usr/local/share/dict/syogakkan/")
     (ndebs "/usr/local/share/dict/heibon/")
     (ndebs "/usr/local/share/dict/wordnet-jp/")
     (ndebs "/usr/local/share/dict/ldae/")
     (ndebs "/usr/local/share/dict/nihonshi/")
     (ndebs "/usr/local/share/dict/skp/")
     (ndebs "/usr/local/share/dict/chimei/")
     (ndebs "/usr/local/share/dict/mypedia/")
     (ndebs "/usr/local/share/dict/jinmei/")))
  :config
  (setq lookup-open-function 'lookup-full-screen))

(use-package prescient
  :ensure t
  :custom
  (prescient-aggressive-file-save t)
  ;; :ensure t では after-init が発火しないので elpaca 側のフックを使う
  :hook (elpaca-after-init . prescient-persist-mode))

(use-package vertico-prescient
  :ensure t
  :after vertico
  :custom
  (vertico-prescient-enable-filtering nil)
  :init
  (vertico-prescient-mode 1))

(use-package dirvish
  :ensure t
  :defer t
  :init
  (with-eval-after-load 'dired
    (dirvish-override-dired-mode))
  :custom
  (dirvish-default-layout '(0 0.4 0.6))
  (dirvish-use-header-line 'global)
  (dirvish-use-mode-line 'global)
  (dirvish-mode-line-format
   '(:left (sort symlink) :right (omit yank index)))
  (dirvish-attributes
   '(nerd-icons subtree-state vc-state file-size file-time file-modes git-msg collapse))
  (dirvish-subtree-state-style 'nerd)
  (dirvish-path-separators '("  ~" "  " "/"))
  (insert-directory-program "gls")
  (dired-listing-switches
   "-l --almost-all --human-readable --group-directories-first --no-group")
  (delete-by-moving-to-trash t)
  (dirvish-preview-disabled-exts '("iso" "bin" "exe" "gpg" "mp4" "mkv" "avi"))
  :config
  (setq dirvish-quick-access-entries
        `(("h" ,(expand-file-name "~/")           "/")
          ("d" ,(expand-file-name "~/Downloads/") "Downloads")
          ("t" ,(expand-file-name "~/.Trash/")    "Trash")
          ("c" ,(expand-file-name "~/.emacs.d/")   ".emacs.d")
          ("g" ,(expand-file-name "~/Documents/github/")   "Github")
          ))
  :bind
  (:map dirvish-mode-map
        ("a" . dirvish-quick-access)
        ("f" . dirvish-file-info-menu)
        ("y" . dirvish-yank-menu)
        ("s" . dirvish-quicksort)
        ("TAB" . dirvish-subtree-toggle)
        ("<backspace>" . dired-up-directory)))

;;; BM
(use-package bm
  :ensure t
  :defer t
  :custom-face
  ;; 既定の文字色は淡い地で読めないので外す。背景色は下で付ける
  (bm-face ((t (:extend t))))
  :bind
  (("C-M-m" . bm-toggle)
   ("C-M-p" . bm-previous)
   ("C-M-n" . bm-next)
   ("C-M-a" . bm-show))
  :config
  (defun my/bm-sync-face-color (&rest _)
    "`bm-face' の背景を今のテーマの淡いピンクにする。"
    (let ((rgb (color-name-to-rgb (face-background 'default nil t))))
      (set-face-attribute
       'bm-face nil
       :background (cond ((and custom-enabled-themes
                               (eq (car custom-enabled-themes)
                                   (modus-themes-get-current-theme)))
                          (modus-themes-get-color-value 'bg-magenta-subtle))
                         ((and rgb (color-dark-p rgb)) "#5a2e44")
                         (t "#fdcbe2")))))
  (my/bm-sync-face-color)
  (add-hook 'enable-theme-functions #'my/bm-sync-face-color))

;;; Magit
(use-package magit
  :ensure t
  :defer t
  :bind
  ("C-x g" . magit-status)
  :custom
  (magit-display-buffer-function #'magit-display-buffer-fullframe-status-v1)
  (magit-diff-paint-whitespace nil)
  (magit-diff-refine-hunk t))

(use-package git-commit
  :after magit
  :defer t
  :custom
  (git-commit-summary-max-length 999)
  (git-commit-style-convention-checks nil)
  :config
  ;; git-commit-fill-column は magit 4.x で廃止
  (add-hook 'git-commit-setup-hook (lambda () (setq fill-column 999))))

(use-package magit-delta
  :ensure t
  :defer t
  :hook (magit-mode . magit-delta-mode))

;;; 日本語入力 & 変換 (DDSKK / Dabbrev)
(defun my/dabbrev-japanese-regexp ()
  "カーソル直前の文字種に応じたdabbrev用正規表現を返す。"
  (when (not (bobp))
    (let ((c (char-category-set (char-before))))
      (cond
       ((aref c ?a) "[-_A-Za-z0-9]")
       ((aref c ?K) "\\cK")
       ((aref c ?A) "\\cA")
       ((aref c ?H) "\\cH")
       ((aref c ?C) "\\cC")
       ((aref c ?j) "\\cj")
       ((aref c ?k) "\\ck")
       ((aref c ?r) "\\cr")
       (t nil)))))

(with-eval-after-load 'dabbrev
  (defvar dabbrev-abbrev-char-regexp)
  (define-advice dabbrev-expand (:around (orig-fn &rest args) japanese-support)
    (let ((dabbrev-abbrev-char-regexp
           (or (my/dabbrev-japanese-regexp)
               dabbrev-abbrev-char-regexp)))
      (apply orig-fn args))))
(setq hippie-expand-try-functions-list
      '(try-expand-dabbrev
        try-expand-dabbrev-all-buffers
        try-complete-file-name-partially
        try-complete-file-name))

;; skk が require するので起動時には読まない
(use-package ccc
  :ensure (:version (lambda (_) "1.43"))
  :defer t)

(use-package skk-lookup
  :ensure nil
  :defer t
  :config
  (setq skk-lookup-search-agents
        (cl-remove-if (lambda (x) (memq (car x) '(ndkks ndcookie ndnmz)))
                     lookup-search-agents))
  (let ((add-opt (lambda (dic-name regexp split)
                   (add-to-list 'skk-lookup-option-alist
                                (list dic-name 'exact 'exact 'exact t regexp split nil)))))
    (dolist (dic-name '("kojien" "jirin21" "hot01" "skpkogo2" "skpkoku2" "skpkoji2" "hyogen"))
      (funcall add-opt dic-name '("【\\([^】]+\\)】" . 1) "・"))
    (funcall add-opt "skpknw2" '("^【\\([^】]+\\)】" . 1) nil)
    (funcall add-opt "mypaedia" '("（\\([^）]+\\)）" . 1) "／")
    (funcall add-opt "chujiten" '("\\s-+\\(.+\\)$" . 1) nil)
    (funcall add-opt "nihonshi" '("^\\([^【]+\\)【" . 1) nil)
    (dolist (dic-name '("ssn" "ency" "chimei" "jinmei"))
      (funcall add-opt dic-name nil nil))))

;;; DDSKK
(use-package skk
  :ensure (ddskk :version (lambda (_) "17.2"))
  :init
  (setq skk-user-directory (expand-file-name "~/.skk.d"))
  :bind
  ("M-o" . skk-mode)
  :preface
  (defun skk-open-server-decoding-utf-8 ()
    (unless (skk-server-live-p)
      (setq skkserv-process (skk-open-server-1))
      (when (skk-server-live-p)
        (let ((code (cdr (assoc "euc" skk-coding-system-alist))))
          (set-process-coding-system skkserv-process 'utf-8 code))))
    skkserv-process)
  (advice-add 'skk-open-server :override 'skk-open-server-decoding-utf-8)
  :custom
  (skk-jisyo-code 'utf-8)
  (skk-server-host "localhost")
  (skk-server-portnum 1178)
  (skk-server-prog "yaskk.sh")
  (skk-server-report-response t)
  (skk-share-private-jisyo t)
  (skk-delete-implies-kakutei nil)
  (skk-henkan-number-to-display-candidates 10)
  (skk-henkan-strict-okuri-precedence t)
  (skk-check-okurigana-on-touroku t)
  (skk-use-numeric-conversion t)
  (skk-dcomp-activate t)
  (skk-use-look t)
  (skk-auto-insert-paren t)
  (skk-use-color-cursor t)
  (skk-indicator-use-cursor-color t)
  (skk-inhibit-ja-dic-search t)
  (skk-latin-mode-string "[_A]")
  (skk-hiragana-mode-string "[あ]")
  (skk-katakana-mode-string "[ア]")
  (skk-jisx0208-latin-mode-string "[Ａ]")
  (skk-jisx0201-mode-string "[_ｱ]")
  (skk-abbrev-mode-string "[aA]")
  (skk-status-indicator 'left)
  (skk-rom-kana-rule-list
   '((";" nil nil)
     (":" nil nil)
     ("?" nil nil)
     ("!" nil nil)))
  :config
  (define-advice skk-make-indicator-alist (:filter-return (alist) my-indicator)
    (dolist (elem '((abbrev " [aA]" . "--[aA]:")
                    (latin " [_A]" . "--[_A]:")
                    (default " [--]" . "--[--]:")))
      (setq alist (cons elem (assq-delete-all (car elem) alist))))
    alist)
;;lookup
  (require 'lookup)
  (unless (fboundp 'lookup-foreach)
    (defalias 'lookup-foreach #'mapc))
  (require 'skk-bayesian)
  (require 'skk-lookup)
  (setq skk-search-prog-list
        '((skk-search-jisyo-file skk-jisyo 0 t)
          ;; 送り位置の補正（AkaruI でも「明るい」）。サーバより前で引く
          (skk-search-jisyo-file
           (expand-file-name "SKK-JISYO.okuri-hosei" skk-user-directory) 0 t)
          (skk-search-kakutei-jisyo-file skk-kakutei-jisyo 10000 t)
          (skk-search-jisyo-file skk-initial-search-jisyo 10000 t)
          (skk-search-server skk-aux-large-jisyo 10000)
          (skk-search-jisyo-file (expand-file-name "SKK-JISYO.neko" skk-user-directory) 10000) ; 『猫』の人名
          (skk-lookup-search)
          ))

  ;; 候補が尽きたら類語を出す。~/Documents/github/skk-ruigo の make install で入る
  (when (require 'skk-ruigo nil t)
    (skk-ruigo-setup))

  ;; 送りすぎの補正（行なう → 行う）。「侘び寂び」のため さb/寂 は入れない
  (defvar my/skk-okuri-sugi-alist
    '(("おこn" "な" "行") ("あらw" "わ" "表") ("あらw" "わ" "現")
      ("ことw" "わ" "断") ("みじk" "か" "短") ("うしn" "な" "失")
      ("おとz" "ず" "訪") ("ののs" "し" "罵") ("のg" "が" "逃")
      ("よそo" "お" "装") ("ほm" "ま" "誉") ("ふk" "か" "深")
      ("はy" "や" "早") ("ともn" "な" "伴") ("つつs" "し" "慎")
      ("つつs" "し" "謹") ("たまw" "わ" "賜") ("きたn" "な" "汚")
      ("かたm" "む" "傾") ("かm" "も" "醸") ("おちi" "い" "陥")
      ("おさn" "な" "幼") ("えr" "ら" "選") ("あつk" "か" "扱")
      ("あたr" "ら" "新") ("あw" "わ" "併"))
    "送りすぎの形を本則に直すための (見出し 送り仮名 漢字) のリスト。")

  (define-advice skk-kakutei (:around (fn &rest args) my-okuri-sugi)
    (let* ((okuri (and (eq skk-henkan-mode 'active) skk-henkan-okurigana))
           (word (and okuri (skk-get-current-candidate)))
           (hit (and word
                     (member (list skk-henkan-key okuri
                                   (car (split-string word ";")))
                             my/skk-okuri-sugi-alist))))
      (prog1 (apply fn args)
        (when (and hit
                   (>= (- (point) (length okuri)) (point-min))
                   (string= okuri (buffer-substring-no-properties
                                   (- (point) (length okuri)) (point))))
          (delete-char (- (length okuri))))))))

(use-package ddskk-posframe
  :ensure t
  :after skk
  :config
  (ddskk-posframe-mode 1))

;;; consult 系ミニバッファでの SKK
;; DDSKK 17.2 はミニバッファで自動 ON にならないので、検索では呼び出し元のモードを引き継ぐ
(defvar my/skk-minibuffer-commands
  '(consult-line consult-ripgrep consult-outline consult-fd)
  "ミニバッファで SKK の入力モードを引き継ぐコマンドのリスト。")

(defun my/skk-minibuffer-inherit-mode ()
  "呼び出し元バッファの SKK 入力モードをミニバッファに引き継ぐ。"
  (when (memq this-command my/skk-minibuffer-commands)
    (let* ((win (minibuffer-selected-window))
           (buf (and win (window-buffer win)))
           (mode (and (buffer-live-p buf)
                      (with-current-buffer buf
                        (when (bound-and-true-p skk-mode)
                          (cond (skk-abbrev-mode 'abbrev)
                                (skk-jisx0208-latin-mode 'jisx0208-latin)
                                (skk-latin-mode 'latin)
                                (skk-j-mode (if skk-katakana 'katakana 'hiragana))))))))
      (pcase mode
        ('hiragana (skk-j-mode-on))
        ('katakana (skk-j-mode-on t))
        ('abbrev (skk-abbrev-mode-on))
        ('latin (skk-latin-mode-on))
        ('jisx0208-latin (skk-jisx0208-latin-mode-on)))
      (when mode
        ;; 抜けるときは DDSKK が外す
        (skk-add-skk-pre-command)))))

(add-hook 'minibuffer-setup-hook #'my/skk-minibuffer-inherit-mode)

;; Emacs 32 の文字幅測定が deactivate-mark を立て、C-n/C-p で選択が外れるのを防ぐ
(defun my/pixel-measurement-keep-mark (fn &rest args)
  "FN による文字幅測定の内部編集で、操作中の選択を解除させない。"
  (let ((inhibit-modification-hooks t))
    (apply fn args)))

(with-eval-after-load 'subr-x
  (when (fboundp 'work-buffer--prepare-pixelwise)
    (dolist (fn '(string-pixel-width truncate-string-pixelwise))
      (advice-add fn :around #'my/pixel-measurement-keep-mark))))

;; Doom Modeline
(use-package doom-modeline
  :ensure t
  :custom
  (doom-modeline-buffer-file-name-style 'truncate-with-project)
  (doom-modeline-support-imenu t)
  (doom-modeline-height 25)
  (doom-modeline-major-mode-color-icon nil)
  (doom-modeline-bar-width 3)
  (doom-modeline-vcs-max-length 12)
  :config
  ;; テーマが付ける :box で高さがずれるので、テーマを当てるたびに落とす
  (defun my/kill-mode-line-box (&rest _)
    (dolist (f '(mode-line mode-line-active mode-line-inactive))
      (set-face-attribute f nil :box nil)))
  (add-hook 'enable-theme-functions #'my/kill-mode-line-box)
  (my/kill-mode-line-box)
  ;; def-modeline にはアイコンを書けないのでセグメントで付ける
  (doom-modeline-def-segment my-buffer-size
    "Display current buffer size"
    (concat (doom-modeline-icon 'mdicon "nf-md-pencil_circle_outline" "✎" "")
            " " (format "%s" (buffer-size))))
  (doom-modeline-def-segment my-line-position
    "現在行/全行"
    (concat " " (doom-modeline-icon 'mdicon "nf-md-arrow_right_bold" "➡" "")
            " " (format "%d/%d" (line-number-at-pos) (line-number-at-pos (point-max)))))
  (doom-modeline-def-modeline 'main
    '(buffer-encoding bar workspace-name buffer-info " ¦¦" vcs)
    '(misc-info " ¦" my-buffer-size my-line-position "  |  "  major-mode))
  ;; *Ilist* 用の最小構成
  (doom-modeline-def-modeline 'my-ilist
    '(bar buffer-info)
    '(" "))
  ;; SKK の [あ] は初回起動時に一度だけ mode-line-format へ足されるので、init.el の再読み込みなどで
  ;; doom-modeline が書式を作り直すと消える。作り直すたびに足し直す
  (define-advice doom-modeline-set-modeline (:after (_key &optional default) my-keep-skk)
    (let ((fmt (if default (default-value 'mode-line-format) mode-line-format)))
      (when (and (consp fmt) (not (memq 'skk-modeline-input-mode fmt)))
        (setf (if default (default-value 'mode-line-format) mode-line-format)
              (append '("" skk-modeline-input-mode) fmt)))))
  (doom-modeline-mode 1))

;;; 便利ツール & 自作関数

(use-package dmacro
  :ensure t
  :bind ("C-M-'" . dmacro-exec))

(use-package nhg-minor-mode
  :ensure (nhg-minor-mode
           :url "https://github.com/ichibeikatura/nhg-minor-mode")
  :defer t
  ;; markdown-ts-view-mode は text-mode 派生ではないので別に指定する
  :hook ((text-mode markdown-ts-view-mode) . nhg-minor-mode))

(use-package proofreader
  :ensure (proofreader
           :url "https://github.com/ichibeikatura/proofreader.el")
  :defer t
  :custom
  ;; proofreader-model は設定しない（保存した選択に勝ってしまう）
  (proofreader-state-file
   (no-littering-expand-var-file-name "proofreader/state.eld"))
  :commands (proofreader-send-buffer
             proofreader-send-region
             proofreader-apply-interactive
             proofreader-apply
             proofreader-open-json))

(use-package nanishiteta
  :ensure (nanishiteta
           :url "https://github.com/ichibeikatura/nanishiteta.el")
  :demand t
  :commands nanishiteta
  :custom
  ;; no-littering が対応していないので自分で var/ へ
  (nanishiteta-log-file
   (no-littering-expand-var-file-name "nanishiteta/nanishiteta.log"))
  (nanishiteta-exclude-file
   (no-littering-expand-var-file-name "nanishiteta/exclude"))
  :config
  (nanishiteta-mode 1))

(use-package ndl-note-tag
  :ensure (ndl-note-tag
           :url "https://github.com/ichibeikatura/ndl-note-tag")
  :defer t
  :bind ("C-M-]" . ndl-note-tag-insert)
  :init
  (add-to-list 'display-buffer-alist
               '("\\`\\*ndl-tags\\*\\'"
                 (display-buffer-in-side-window)
                 (side . left)
                 (slot . 0)
                 (window-width . 40)
                 (preserve-size . (t . nil))
                 (window-parameters . ((no-delete-other-windows . t)))))
  :custom
  (ndl-note-tag-list-select-window nil))

(use-package year-convert
  :ensure (year-convert
           :url "https://github.com/ichibeikatura/year-convert")
  :defer t
  :bind ("C-M-=" . year-convert-at-point))

;; zellij-send のフックが emacsclient で知らせてくる
(use-package server
  :ensure nil
  :config
  (unless (server-running-p)
    (server-start)))

;; バッファを触っていて AI を使いたくなったときの入口。AI に集中するときは agent-desk
(use-package zellij-send
  :ensure (zellij-send
           :url "https://github.com/ichibeikatura/zellij-send.el")
  :defer t
  :commands (zellij-send)
  ;; 起動中のエージェントを順に切り替える
  :bind ("C-M-\\" . zellij-send-next-agent)
  :custom
  ;; スマホから操作できるようにする
  (zellij-send-remote-control t)
  (zellij-send-slash-cache-directory
   (no-littering-expand-var-file-name "zellij-send/slash-commands/"))
  ;; 会話全体を文字を縮めずに読む（80 行と重さは同じ）
  (zellij-send-session-size '(320 . 500)))

;; 画面だけをここで入れる。サーバーは ~/.bin/desk から起動する
(use-package agent-desk
  :ensure (agent-desk
           :url "https://github.com/ichibeikatura/agent-desk"
           :files ("emacs/agent-desk.el"))
  :defer t
  :commands (agent-desk)
  ;; agent-desk の中では、同じキーで agent-desk の次のエージェントへ
  :bind (:map agent-desk-common-map
         ("C-M-\\" . agent-desk-next-agent)
         :map agent-desk-reply-mode-map
         ("C-M-\\" . agent-desk-next-agent)
         :map agent-desk-diff-mode-map
         ("C-M-\\" . agent-desk-next-agent)
         :map agent-desk-text-mode-map
         ("C-M-\\" . agent-desk-next-agent))
  :custom
  (agent-desk-state-file
   (no-littering-expand-var-file-name "agent-desk/state.eld")))

(use-package post-hatena
  :ensure (post-hatena
           :url "https://github.com/ichibeikatura/post-hatena.el")
  :defer t
  :commands (post-hatena post-hatena-draft)
  :custom
  (post-hatena-hatena-id "cocolog-nifty")
  (post-hatena-blog-id "cocolog-nifty.hatenablog.com"))

;; 本体のスクリプトは ~/.bin（PATH 上が前提）
(use-package shosei
  :ensure (shosei
           :url "https://github.com/ichibeikatura/shosei")
  :defer t
  :commands (shosei-init)
  :custom
  (shosei-default-directory "~/Documents/"))

(elpaca (ndl-search
         :url "https://github.com/ichibeikatura/ndl-search")
  (autoload 'ndl-search "ndl-search" nil t))

(defun my/epub-convert ()
  (interactive)
  (when (buffer-modified-p) (save-buffer))
  (let ((script-path (expand-file-name "~/Documents/github/convert_epub/convert_epub.py")))
    (message "Generating EPUB...")
    ;; 失敗したら知らせる（出力は *Shell Command Output*）
    (let ((status (shell-command-on-region
                   (point-min) (point-max)
                   (concat "python3 " (shell-quote-argument script-path)))))
      (unless (eql status 0)
        (message "EPUB generation failed (exit %s)" status)))))

;; 和暦を西暦に直す（C-c d 用）。明治5年までの旧暦の月日はそのまま扱う
(defconst my/date-ja-eras
  ;; (元号 略号 元年の西暦 始まり 終わり)。nil は制限なし（明治の始まりは旧暦のため）
  '(("明治" "M" 1868 nil         (1912 7 30))
    ("大正" "T" 1912 (1912 7 30) (1926 12 25))
    ("昭和" "S" 1926 (1926 12 25) (1989 1 7))
    ("平成" "H" 1989 (1989 1 8)  (2019 4 30))
    ("令和" "R" 2019 (2019 5 1)  nil)))

(defun my/date-ja--number (s)
  "算用数字・漢数字・「元」の S を数にする。読めなければ nil。"
  (let ((digit (lambda (c) (string-search (string c) "〇一二三四五六七八九"))))
    (cond
     ((string= s "元") 1)
     ((string-match-p "\\`[0-9]+\\'" s) (string-to-number s))
     ((string-search "十" s)
      (let* ((i (string-search "十" s))
             (tens (substring s 0 i))
             (ones (substring s (1+ i))))
        (when (and (<= (length tens) 1) (<= (length ones) 1)
                   (not (string-search "十" ones)))
          (+ (* 10 (if (string-empty-p tens) 1 (funcall digit (aref tens 0))))
             (if (string-empty-p ones) 0 (funcall digit (aref ones 0)))))))
     (t (let ((n 0))
          (dolist (c (string-to-list s) n)
            (setq n (+ (* n 10) (funcall digit c)))))))))

(defun my/date-ja--in-era-p (era date)
  "DATE (年 月 日) が ERA の期間に入るか。"
  (let ((abs (lambda (d) (calendar-absolute-from-gregorian
                          (list (nth 1 d) (nth 2 d) (nth 0 d)))))
        (start (nth 3 era))
        (end (nth 4 era)))
    (and (or (null start) (<= (funcall abs start) (funcall abs date)))
         (or (null end) (<= (funcall abs date) (funcall abs end))))))

(defun my/parse-date-ja (input)
  "INPUT を西暦の (年 月 日) にする。月日が無ければ (年 nil nil)。
読めなければ nil、存在しない日付なら user-error。"
  (require 'calendar)
  (let* ((case-fold-search nil)
         (s (string-trim (ucs-normalize-NFKC-string input)))
         (num "\\([0-9]+\\|[〇一二三四五六七八九十]+\\)")
         (sep1 "\\(?:\\s-*[年/.-]\\s-*\\|\\s-+\\)")
         (sep2 "\\(?:\\s-*[月/.-]\\s-*\\|\\s-+\\)")
         era year-re y m d)
    (when (string-match "\\`\\(明治\\|大正\\|昭和\\|平成\\|令和\\|[MTSHRmtshr]\\)\\.?\\s-*" s)
      (let ((name (upcase (match-string 1 s))))
        (setq era (seq-find (lambda (e) (member name (list (nth 0 e) (nth 1 e))))
                            my/date-ja-eras)
              s (substring s (match-end 0)))))
    (setq year-re (if era
                      "\\(元\\|[0-9]\\{1,2\\}\\|[〇一二三四五六七八九十]+\\)"
                    "\\([0-9]\\{4\\}\\)"))
    (cond
     ;; 19240503 / 大正130503
     ((string-match (concat "\\`" (if era "\\([0-9]\\{1,2\\}\\)" year-re)
                            "\\s-*年?\\s-*\\([0-9]\\{2\\}\\)\\([0-9]\\{2\\}\\)\\'")
                    s)
      (setq y (match-string 1 s) m (match-string 2 s) d (match-string 3 s)))
     ;; 大正13年5月3日 / T13.5.3
     ((string-match (concat "\\`" year-re sep1 num sep2 num "\\s-*日?\\'") s)
      (setq y (match-string 1 s) m (match-string 2 s) d (match-string 3 s)))
     ;; 大正13 / 1924年
     ((string-match (concat "\\`" year-re "\\s-*年?\\'") s)
      (setq y (match-string 1 s))))
    (when y
      (let ((yn (my/date-ja--number y))
            (mn (and m (my/date-ja--number m)))
            (dn (and d (my/date-ja--number d))))
        (when (and yn (or (null m) (and mn dn)))
          (let ((wy (if era (+ (nth 2 era) yn -1) yn))
                (label (if era (format "%s%d年" (car era) yn) (format "%d年" yn))))
            (when (and era (or (< yn 1)
                               (and (nth 4 era) (> wy (car (nth 4 era))))))
              (user-error "%sはありません" label))
            (when mn
              (unless (calendar-date-is-valid-p (list mn dn wy))
                (user-error "%s%d月%d日はありません" label mn dn))
              (when (and era (not (my/date-ja--in-era-p era (list wy mn dn))))
                (user-error "%s%d月%d日は%sの期間外です" label mn dn (car era))))
            (list wy mn dn)))))))

(defun my/read-date-ja (prompt)
  "PROMPT で日付を読み、西暦の (年 月 日) を返す。年だけなら月日も聞く。"
  (let* ((input (read-string prompt))
         (date (my/parse-date-ja input)))
    (unless date
      (user-error "日付として読めません: %s" input))
    (unless (nth 1 date)
      (let ((md (read-string (format "%d年の月日 (MMDD / 5月3日): " (car date)))))
        (setq date (my/parse-date-ja (concat input " " md)))
        (unless (and date (nth 1 date))
          (user-error "月日として読めません: %s" md))))
    date))

(defun my/insert-diary-entry ()
  (interactive)
  (let ((ymd (my/read-date-ja "日付 (19240503 / 大正13年5月3日 / 大正13 など): ")))
    (let* ((date (apply #'format "%04d年%02d月%02d日" ymd))
           (source (read-string "出典: "))
           (author (if (string-match "^\\([^ 　]+\\)" source)
                       (match-string 1 source)
                     "")))
      (insert (format "%s | %s\n" date author))
      (let ((body-pos (point)))
        (insert (format "\n出典:%s\n\n----\n" source))
        (goto-char body-pos)))))

(defvar my/junk-file-directory (expand-file-name "~/My Drive/memo/")
  "Junkファイルの保存ディレクトリ")
(defun open-junk-file ()
  (interactive)
  (let ((file (expand-file-name
               (format-time-string "%Y_%m_%d_%H_%M_%S.txt" (current-time))
               my/junk-file-directory)))
    (find-file file)
    (insert (format-time-string "%Y-%m-%d %H:%M\n" (current-time)))
    (insert "#title: ")))

;; init.el は入れない（コンパイル時に :ensure が package.el で走り elpa/ ができる）
(defun my/native-comp-packages ()
  (interactive)
  (let ((dir (locate-user-emacs-file "user-lisp/")))
    (when (file-directory-p dir)
      (native-compile-async dir t))))

;; init.el ends here
