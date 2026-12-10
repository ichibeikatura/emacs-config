;; -*- lexical-binding: t; -*-

;;; Native Compilation
;; Emacs 30+ では native-comp-async-jobs-number が comp-run.el 所属になり、
;; with-eval-after-load 'comp では効かない経路があるため直接 setq する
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
  ;; version-control / delete-old-versions は emacs ブロックの :custom で設定済み
  (setq kept-new-versions 5)
  (setq kept-old-versions 3)
  ;; custom-file を設定しないと Custom は init.el の末尾に書き込む
  ;; (load-theme の安全確認などで実際に起きた)。Custom は使わない方針なので
  ;; etc/custom.el に隔離し、読み込みもしない。
  (setq custom-file (no-littering-expand-etc-file-name "custom.el")))
(elpaca-wait)

;; set-local は Emacs 31 で追加された関数で、新しめの vertico や magit が使う。
;; compat は「31 未満」にしかバックポートしないため、関数追加前の 31.0.50
;; スナップショットでは本体にも compat にも存在せず void になる。
;; 本体に入ったビルドへ更新すれば fboundp 判定で自動的に無効化される。
(unless (fboundp 'set-local)
  (defun set-local (variable value)
    "Make VARIABLE buffer local and set it to VALUE."
    (set (make-local-variable variable) value)))

;; benchmark-init（elpaca 管理下で、なるべく早い段階に）
;(use-package benchmark-init
;  :ensure t
;  :config
;  (add-hook 'after-init-hook #'benchmark-init/deactivate))
;; 起動後 M-x benchmark-init/show-durations-tree で内訳を確認

;;; Emacs 基本設定 & グローバルキーバインド
(use-package emacs
  :custom
  (undo-limit 67108864)
  (undo-strong-limit 100663296)
  (undo-outer-limit 1006632960)
  ;; 置換後の文字列を入力している間、一致箇所を置換前後の並びで見せる (Emacs 32)
  (query-replace-show-preview #'replace-preview-both)
  (backup-by-copying t)
  (version-control t)
  (delete-old-versions t)
  :init
  ;; set-language-environment はコーディング優先度をリセットするため先に呼ぶ
  (set-language-environment 'Japanese)
  ;; Japanese 環境では曖昧幅の記号を幅2と数えるが、Mplus 1 code は … — ― を
  ;; 半角で描く。数えた幅と見た目が食い違うと、dirvish の右寄せの列などが
  ;; 行ごとにずれるので、この3文字だけ幅1と数えさせる。
  ;; set-language-environment が char-width-table を作り直すので、その後に置く。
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
  ;; cursor-intangible は cursor-intangible-mode が有効なバッファでのみ効く
  (add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)
  (setq split-width-threshold nil)
  (setq auto-window-vscroll nil)
  (setq fast-but-imprecise-scrolling t)
  ;; 字下げにタブ文字を使わない。text-mode 派生の TAB は indent-relative で、
  ;; 既定 (t) のままだとタブ文字が入る。以前は nhg-minor-mode がバッファごとに
  ;; nil にしていたが、0.2.0 でやめたのでここで既定にする。
  ;; Makefile など自前で t にするモードには影響しない。
  (setq-default indent-tabs-mode nil)
  ;; markdown-ts-mode-maybe はグラマ未導入なら text-mode に落ちる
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
  ;; バッファ巡回はどのモードでも効かせたい。:bind だと dired (C-t は
  ;; image-dired のプレフィックス) や org (C-M-t は org-transpose-element) の
  ;; モードマップに負けるので、override-global-map に置いて優先させる
  :bind*
   ("C-t" . switch-to-next-buffer)
   ("C-M-t" . switch-to-prev-buffer)
   )

;;; load-path
;; 個人用 Lisp は user-lisp/ に置く。Emacs 31 の User Lisp Directory 機能
;; (startup.el の prepare-user-lisp) が early-init.el と init.el の間で走り、
;; 再帰的に load-path 追加・バイトコンパイル・autoload 収集
;; (.user-lisp-autoloads.el を user-lisp/ 直下に生成) まで面倒を見る。
;; コンパイルとスクレイプはタイムスタンプ差分のときだけ。
;; 手動で載せ直したいときは M-x prepare-user-lisp（C-u 付きで全再生成）。

;;; macOS 固有設定
(when (eq system-type 'darwin)
  (setq ns-alternate-modifier 'super
        ns-command-modifier 'meta)
  (setq ns-use-proxy-icon nil)
  ;; PATH / exec-path は early-init.el に移設（native-comp が elpaca-wait 中に
  ;; 走るため、ここでは間に合わない）
  )

;; 起動時の "For information about GNU Emacs..." を出さない。startup.el は
;; user-init-file (= init.el) の中にこの setq がそのままの形で書かれているかを
;; 検索して判定するので、early-init.el や他の式の中に置いても効かない。
(setq inhibit-startup-echo-area-message "mck")

(with-eval-after-load 'warnings
  (add-to-list 'warning-suppress-log-types '(files missing-lexbind-cookie))
  (add-to-list 'warning-suppress-types '(files missing-lexbind-cookie)))

;;; 表示・UI
(blink-cursor-mode -1)
;; hl-line を出さないバッファ (Emacs 31 の global-hl-line-buffers)。
;; 既定値 (minibuffer / cursor-face-highlight-mode / 先頭が空白のバッファ) に
;; *Ilist* と dirvish の作業バッファを足す。dirvish のファイルプレビューは
;; 実ファイルを開いた普通のバッファなので、名前では除外できない。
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
  "STRING を NFC にし、元文字のテキストプロパティを引き継ぐ。
合成文字では基底文字の属性を優先し、結合文字だけの属性も引き継ぐ。"
  (let ((normalized (ucs-normalize-NFC-string (substring-no-properties string))))
    (if (equal string normalized)
        string
      ;; NFD に分解した文字を手掛かりに、並べ替え・合成後の属性を対応付ける。
      ;; 同じ文字が複数ある場合も元の出現順に取り出す。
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
  "BEG から END を、位置と文字属性を保ちながら NFC 正規化する。
読み取り専用のバッファ・文字とユニバイトのバッファは変更しない。"
  (when (and (not buffer-read-only) enable-multibyte-characters)
    (require 'ucs-normalize)
    (let ((deactivate-mark deactivate-mark)
          (case-fold-search nil))
      (save-match-data
        (save-excursion
          (save-restriction
            (narrow-to-region beg end)
            (goto-char (point-min))
            ;; Emacs 本体と同じ候補範囲だけを処理し、通常の本文は触らない。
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
                      ;; 差分置換で point・mark・その他のマーカーを追従させる。
                      (replace-region-contents from to normalized))
                    (goto-char (+ from (length normalized)))))))))))))

(defun my/normalize-nfc-string (string)
  "STRING を文字属性を保ちながら NFC 正規化する。"
  (with-temp-buffer
    (insert string)
    (my/normalize-nfc-region (point-min) (point-max))
    (buffer-string)))

(defun my/normalize-nfc-buffer ()
  "バッファ全体を NFC 正規化し、カーソルと選択範囲を保つ。
内容が変わった場合は未保存の変更として扱う。"
  (interactive)
  (save-restriction
    (widen)
    (my/normalize-nfc-region (point-min) (point-max))))
(add-hook 'find-file-hook #'my/normalize-nfc-buffer)
(add-hook 'before-save-hook #'my/normalize-nfc-buffer)

;; yank系の集約: insert-for-yank は yank / yank-pop / マウス貼り付けが全て通る
;; 漏斗。挿入直後の領域を、位置とテキストプロパティを保って正規化する。
(define-advice insert-for-yank (:around (orig string) nfc-normalize)
  (let ((beg (point)))
    (funcall orig string)
    (my/normalize-nfc-region beg (point))))

;; クリップボードも属性を保持したまま、kill-ring へ入る時点で NFC にする。
(define-advice gui-get-selection (:filter-return (s) nfc-normalize)
  (if (stringp s) (my/normalize-nfc-string s) s))

;; 保存中のバッファ書き換えでリージョンが消えるのを防ぐ。
;; text-mode 派生（markdown-ts-mode 等）は mode-require-final-newline 経由で
;; require-final-newline が t になるため、末尾が改行でないバッファを保存すると
;; basic-save-buffer が before-save-hook の後に \n を挿入し、そこで
;; deactivate-mark が t になる。フックの中で退避しても後の書き換えは防げない。
;; super-save が1秒アイドルで保存するので、末尾に書き足している最中に選択すると
;; 1秒後にリージョンが消えていた。
;; deactivate-mark を自分自身で let 束縛すると、中で setq されても抜けた時点で
;; 元の値に戻る（エラーで抜けても同じ）。
(defun my/save-buffer-keep-mark (fn &rest args)
  "FN の実行中に立った `deactivate-mark' を捨てる。"
  (let ((deactivate-mark deactivate-mark))
    (apply fn args)))
(advice-add 'basic-save-buffer :around #'my/save-buffer-keep-mark)

;;;フォント設定
;; SHG30 は 1998 年の「ＳＨ Ｇ30-M」(~/Library/Fonts/SH G30.ttc)。名前表が Shift_JIS のため macOS では化けた名前で見える
(defvar my-font-alist '(("Mplus" . "Mplus 1 code") ("PlemolJP" . "PlemolJP Console NF") ("SHG30" . "ÇrÇg Çf30-M")))
(defvar my-current-font-name "Mplus 1 code")
(defvar my-current-font-size 14)

(defun my--apply-font-to-new-frame (f)
  "新規グラフィカルフレーム F に現在のフォント設定を適用。"
  (when (display-graphic-p f)
    (set-face-attribute 'default f
                        :font (format "%s-%d" my-current-font-name my-current-font-size))))

(defun my-apply-font-config ()
  ;; 名前付き関数なので add-hook が重複登録を防ぐ（多重呼び出ししても安全）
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
     ["zellij-send"
      ("z" "zellij-send"        zellij-send)
      ("D" "ダッシュボード"     zellij-send-dashboard)]
     ]))

(use-package tab-bar
  :ensure nil
  :custom
  (tab-bar-new-tab-choice "*scratch*")
  (tab-bar-new-tab-to 'rightmost)
  ;; tab-bar 既定のキーを作らせない (Emacs 31)。対象は C-TAB / C-S-TAB と
  ;; tab-bar-select-tab-modifiers 由来の数字キーだけで、C-x t 系の prefix は
  ;; グローバルマップ側なので残る。タブ移動は M-{ / M-} と C-TAB / C-S-TAB を
  ;; グローバルに自前で当てている。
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
  ;; 並び順は vertico-prescient-mode が vertico-sort-function を
  ;; prescient-completion-sort に差し替えて決める（ここで設定しても効かない）
  :init
  (vertico-mode 1)
  :config
  (require 'vertico-directory)
  (setq completion-category-overrides
	'((file (styles basic partial-completion orderless))))
  (keymap-set vertico-map "RET" #'vertico-directory-enter)
  (keymap-set vertico-map "DEL" #'vertico-directory-delete-char)
  ;; C-' (consult-buffer) をもう一度押したら閉じる。グローバルのままだと
  ;; enable-recursive-minibuffers t により consult-buffer が入れ子で開く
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
   ("M-g M-g" . consult-goto-line)
   ("C-c C-s" . consult-ripgrep)
   ("C-x C-y" . consult-recent-file))
  :custom
  (consult-async-refresh-delay 0.1)
  (consult-narrow-key "?")
  ;; 末尾 / (ディレクトリ) をプレビュー対象外に。recentf-ext が recentf に
  ;; 記録したディレクトリをプレビューすると dirvish が起動し、既存の
  ;; dired バッファを kill して候補が dead buffer になるため
  (consult-preview-excluded-files '("\\`/[^/|:]+:" "\\.gpg\\'" "/\\'")))

(use-package nerd-icons-completion
  :ensure t
  :after marginalia
  :hook
  (marginalia-mode . nerd-icons-completion-marginalia-setup)
  :init
  (nerd-icons-completion-mode 1))

;;; テーマ
;; ef-themes を使う（既定のテーマは下の au-themes で当てる）。
;; ef-themes 2.0 以降は modus-themes の派生テーマで、見出しなどの設定は
;; modus-themes-* のユーザーオプションで行う。
;; ef-themes は (require 'modus-themes) するが、Emacs 同梱の modus-themes は
;; etc/themes にあって load-path に無く、package--builtin-versions にも載らない。
;; そのため elpaca が依存として GNU ELPA の modus-themes も入れる。
(use-package ef-themes
  :ensure t
  :demand t
  :bind
  ;; テーマを選ぶのは C-c C-t の `my/theme-select'（au-themes の後に定義）。
  ("C-c C-r" . ef-themes-toggle)
  :custom
  ;; C-c C-r で往復する2つ。
  (modus-themes-to-toggle '(ef-kassio ef-owl))
  ;; 見出しのサイズ差。modus-themes-heading-N フェイスに効き、markdown-ts-mode の
  ;; markdown-ts-heading-N はこれを :inherit しているので Markdown にもそのまま乗る。
  ;; （org は未使用なので実質 Markdown 専用の設定になっている）
  ;; 見出しの色は ef の既定（テーマごとの rainbow-N）に任せる。
  (modus-themes-headings
   '((1 . (1.5))
     (2 . (1.3))
     (3 . (1.15))
     (4 . (1.05))
     (t . (1.0)))))

;; au-themes: 低グレアの配色集（au-<系統>-<day|night>）。MELPA に無いので GitHub から。
;; ef と同じく modus-themes の派生で、autoload が custom-theme-load-path への追加と
;; modus-themes への登録をするので、require しなくても `my/theme-select' の候補に出て、
;; modus-themes-to-toggle にも書ける。見出しも modus-themes-headings がそのまま効く。
(use-package au-themes
  :ensure (au-themes
           :url "https://github.com/szymonwilczek/au-themes")
  :demand t
  :config
  ;; 既定のテーマ。au の autoload（テーマの在り処の登録）が読まれた後でないと
  ;; 見つからないので、ef-themes ではなくここで当てる。
  ;; 第2引数 t (NO-CONFIRM) が無いと起動のたびに確認され、答えは custom-file に
  ;; 書かれる。custom.el は読み込まない方針なので毎回聞かれることになる。
  (load-theme 'au-whispergrove-day t))

;; modus・ef・au のテーマをまとめて選ぶ。ef-themes-select などの *-select は
;; 自分の系統しか出さずプレビューも無い。consult-theme はプレビューできるが
;; 明暗で分けない。ここでは modus に登録済みのテーマ全部を Light / Dark に分けて
;; 並べ、候補を移動するたびに当てて、C-g で元に戻す（当て外しは consult-theme 任せ）。
;; 説明は marginalia が theme カテゴリに付ける。
(defun my/theme-select ()
  "modus・ef・au のテーマを明暗で分けた一覧から、プレビューしながら選ぶ。"
  (interactive)
  (require 'consult)
  (let* ((saved (car custom-enabled-themes))
         (background (lambda (name)
                       (plist-get (get (intern name) 'theme-properties)
                                  :background-mode)))
         ;; 名前順に並べてから明るいものを前へ（sort は安定なので名前順は保たれる）。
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
     ;; consult-theme の :state と同じ。return は確定と C-g の両方で呼ばれ、
     ;; C-g のときは theme が nil なので元のテーマに戻す。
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
;; 保存先 uptimes-database は no-littering が var/ へ設定する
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

;; *Ilist* の見出し用フェイス。modus-themes-heading-N を :inherit すると
;; :height（1.5 等）まで引き継いでサイドバーの行が巨大になるため、色だけを
;; my/imenu-list-sync-heading-colors で取り込む。
(dotimes (i 6)
  (custom-declare-face (intern (format "my/imenu-list-heading-%d" (1+ i)))
                       '((t :inherit imenu-list-entry-face))
                       (format "*Ilist* の見出しレベル %d 用フェイス。" (1+ i))))

(defun my/imenu-list-sync-heading-colors (&rest _)
  "*Ilist* の見出しフェイスの色を、本文の見出し色に合わせる。
`enable-theme-functions' から呼ぶのでライト/ダークの切り替えにも追従する。
引数はフックから渡されるテーマ名で、参照しない。"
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
`imenu-list-insert-entries' の :after アドバイスとして、挿入直後の
*Ilist* バッファ上で走る。# 記号は削除せず `display' プロパティで
伸縮空白を被せて隠す（文字数を変えないので、行番号とエントリの対応を持つ
`imenu-list--line-entries' がずれない）。字下げ幅は
`my/imenu-list-heading-indent' を参照。"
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
            ;; エントリ名は markdown-ts--imenu-heading-name-function が
            ;; `treesit-node-text' で取った本文バッファの文字列そのもので、
            ;; markdown-ts-heading-N（:height 1.5 等）や hide-markup の
            ;; invisible といったテキストプロパティを引きずっている。放置すると
            ;; サイドバーの行まで拡大されるので、見た目に関わる分を先に落とす。
            (remove-list-of-text-properties bol eol '(face display invisible))
            ;; display は元の文字数と幅を揃える必要がないので、# と直後の空白を
            ;; まとめて伸縮空白 1個に置き換える。(space :width N) の N は文字幅の
            ;; 倍数で小数も取れるため、1桁未満の細かい字下げにできる。
            (put-text-property beg end 'display
                               `(space :width ,(* level my/imenu-list-heading-indent)))
            (put-text-property bol eol 'face face)
            ;; テキストプロパティだけでは色が付かない。imenu-list は
            ;; `insert-button'（＝`make-button'）を使っており、これはテキスト
            ;; プロパティではなくオーバーレイのボタンを作る。オーバーレイの
            ;; face はテキストプロパティの face より優先されるため、
            ;; ボタン側も同じフェイスに差し替える必要がある。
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
  ;; imenu-list は *Ilist* のモードラインを素の形式で上書きするため、
  ;; doom-modeline のバー（高さ確保用）が無くなり他の窓と高さがずれる。
  ;; 上書きフックを外し、幅 40 桁向けの最小 doom-modeline を割り当てる。
  (remove-hook 'imenu-list-major-mode-hook #'imenu-list--set-mode-line)
  (defun my/imenu-list-modeline ()
    "*Ilist* に最小構成の doom-modeline を設定する。
`doom-modeline-set-modeline' の第2引数は「デフォルト値に設定」フラグなので、
渡してはいけない（渡すと全バッファのモードラインが *Ilist* 用になる）。"
    (doom-modeline-set-modeline 'my-ilist))
  (add-hook 'imenu-list-major-mode-hook #'my/imenu-list-modeline)

  ;; *Ilist* の Markdown 見出しを本文と同じレベル別の色で出す。
  ;; markdown-ts-mode の imenu は "Headings"/"Code Blocks" の2カテゴリだけの
  ;; フラット構造で、H1〜H6 は全て同じ深さ（depth 1）に並ぶ。よって
  ;; imenu-list の深さベースの色分け（imenu-list-entry-face-N）ではレベルを
  ;; 区別できない。一方 markdown-ts--imenu-heading-name-function は
  ;; atx_heading の行をそのまま返すのでエントリ名に # が残っており、
  ;; これを数えればレベルが分かる。
  (my/imenu-list-sync-heading-colors)
  (add-hook 'enable-theme-functions #'my/imenu-list-sync-heading-colors)
  (advice-add 'imenu-list-insert-entries :after
              #'my/imenu-list-fontify-markdown-headings))

;;; Tree-sitter
;; treesit.el は本体にプリロード済みなので :custom の :set がそのまま効く。
(use-package treesit
  :ensure nil
  :custom
  ;; markdown-ts-mode-maybe は「グラマが両方揃っている」か「treesit-enabled-modes
  ;; に markdown-ts-mode が入っている」ときだけ markdown-ts-mode にし、
  ;; それ以外は黙って text-mode に落ちる。ここに書いておくと、グラマ未導入の
  ;; 環境でも text-mode に落ちずに導入を尋ねてくれる。
  ;; t（全 ts-mode を有効）にはしない。使っていない言語まで major-mode-remap-alist
  ;; に載り、開くたびにグラマ導入を聞かれるため。
  (treesit-enabled-modes '(markdown-ts-mode))
  ;; グラマ未導入時は確認してから導入する（既定値だが明示）。
  ;; インストール先は ~/.emacs.d/tree-sitter/。always にすると無確認で
  ;; git clone とコンパイルが走る。
  (treesit-auto-install-grammar 'ask))

;;; Markdown
;; Emacs 32 同梱の markdown-ts-mode を使う。.md/.markdown/.mdx の
;; auto-mode-alist 登録は markdown-ts-mode 側の autoload で済んでいる。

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
    ;; 同秒の貼り付けや別 Emacs からの保存とも衝突しないよう、先に確保する。
    (let* ((img-path (make-temp-file
                      (expand-file-name (format-time-string "%Y%m%d_%H%M%S-") img-dir)
                      nil ".png"))
           (rel-path (file-relative-name img-path default-directory))
           inserted)
      (unwind-protect
          (if (zerop (call-process "pngpaste" nil nil nil img-path))
              (progn
                ;; 装飾を隠していても画像リンクが見えるよう、alt は空にしない。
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
  ;; markdown-ts-view-mode が立てた read-only を明示的に降ろす
  (setq buffer-read-only nil))

;; 同梱の markdown-ts-mode 側でこれらのコマンドは autoload されていないため、
;; transient メニュー（my/outline-menu）から参照できるよう宣言しておく。
(autoload 'markdown-ts-toggle-hide-markup "markdown-ts-mode" nil t)
(autoload 'markdown-ts-toggle-inline-images "markdown-ts-mode" nil t)

(defun my/markdown-readable-spacing ()
  "Markdown バッファの行間を広げ、段落の切れ目を見やすくする。
見出しは色とサイズで区別する方針（`modus-themes-headings' 参照）なので、
段落そのものの分離はここで行間を足して稼ぐ。バッファローカルなので
他のモードの表示には影響しない。

Emacs 31 から line-spacing が (ABOVE . BELOW) の cons を取れるので、
同じ 0.25 を上下に振り分けて文字を行の中央に置く。下だけに付けると
行の高さが増えた分だけ文字が上に寄り、見出しの上下の余白がずれる。"
  (setq-local line-spacing '(0.125 . 0.125)))

(use-package markdown-ts-mode
  :defer t
  :custom
  ;; 開いた時点で装飾を隠し画像を出す（view-mode と同じ見え方で編集できる）
  (markdown-ts-hide-markup t)
  (markdown-ts-inline-images t)
  ;; 旧 create-image advice（:scale 0.4）の代わり。ウィンドウ幅で頭打ちにする
  (markdown-ts-image-max-width 'window)
  (markdown-ts-fontify-code-blocks-natively t)
  ;; markdown-ts-convert / -convert-file の書き出し設定。markdown-ts-mode-x.el
  ;; 側は autoload 済みなので require は不要（Emacs 32 の loaddefs.el に入っている）。
  ;; nil のままだと形式とコンバータの両方を聞かれるので pandoc に固定する。
  (markdown-ts-default-converter '(html . pandoc))
  ;; C-u M-x markdown-ts-convert で生成物を表示するときの開き方。
  ;; 既定の eww ではなく OS 既定ブラウザ（このマシンでは Safari）に投げる。
  (markdown-ts-convert-display-function #'browse-url-of-file)
  :hook ((markdown-ts-mode markdown-ts-view-mode) . my/markdown-readable-spacing)
  :config
  ;; 表示用に使うのでデフォルトのキーバインドは空にする。
  ;; setq で別マップに差し替えると派生モードが捕まえた旧参照に効かず、
  ;; :bind だとクリアとの順序が保証されないため、setcdr で空にしてから束縛する。
  (setcdr markdown-ts-mode-map nil)
  (keymap-set markdown-ts-mode-map "C-c I" #'my/markdown-paste-image-macos)
  (keymap-set markdown-ts-mode-map "C-c C-i" #'markdown-ts-toggle-inline-images)
  (keymap-set markdown-ts-mode-map "C-c v" #'my/markdown-view)
  ;; view 側は special-mode-map 由来の単キー（n/p/f/b/q）をそのまま使う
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

;; *scratch* を remember-notes のファイル (no-littering で var/remember/data)
;; に置き換えて、中身をセッションをまたいで残す。保存は super-save 任せ。
(defun my/remember-notes-home-directory ()
  "ノートバッファの作業ディレクトリをホームにする。
ファイルを開いたバッファなので既定では var/remember/ になり、起動直後の
C-x C-f などがそこから始まってしまう。保存先は `buffer-file-name' の
絶対パスで決まるので、ここを変えても影響しない。"
  (setq default-directory (expand-file-name "~/")))

(use-package remember
  :ensure nil
  :custom
  (remember-notes-buffer-name "*scratch*")
  (initial-buffer-choice #'remember-notes)
  :hook (remember-notes-mode . my/remember-notes-home-directory))

;;; So Long
;(use-package so-long
;  :init
;  (global-so-long-mode 1))

(use-package savehist
  :custom
  (savehist-additional-variables '(kill-ring))
  :hook (after-init . savehist-mode))

(use-package saveplace
  :custom
  ;; 5分ごとに places を書き出す (Emacs 31)。既定の nil はモード終了時のみで、
  ;; クラッシュや強制終了で位置を丸ごと失う。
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
  ;; recentf が一覧を書き出すのは Emacs の終了時だけ。何日も起動したままだと
  ;; クラッシュや強制終了でその間の履歴を丸ごと失うので、掃除のついでに保存する。
  ;; recentf-show-messages を nil にして、保存のたびの "Wrote ..." を出さない
  ;; （掃除の "Cleaning up..." は無条件に出るのでそのまま）。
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
  ;; :ensure t のパッケージは after-init-hook 実行後に有効化されるため
  ;; after-init に掛けると発火しない。elpaca 側のフックを使う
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
;; セッションを跨いだ永続化はしない (bm-buffer-persistence はデフォルトの nil のまま)。
;; リポジトリ関連のフックが無いので :defer が実際に効き、初回キー押下までロードされない。
(use-package bm
  :ensure t
  :defer t
  :custom-face
  ;; 既定の前景色 White/Black は淡い地だと読めないので、文字色は通常のままにする。
  ;; 背景色は下の my/bm-sync-face-color がテーマに合わせて付ける。
  (bm-face ((t (:extend t))))
  :bind
  (("C-M-m" . bm-toggle)
   ("C-M-p" . bm-previous)
   ("C-M-n" . bm-next)
   ("C-M-a" . bm-show))
  :config
  (defun my/bm-sync-face-color (&rest _)
    "`bm-face' の背景を今のテーマの淡いピンクにする。
ef・au など modus 派生のテーマならその配色の bg-magenta-subtle を使い、
ダークテーマでも文字が読めるようにする。それ以外のテーマでは背景の明暗で
固定色を選ぶ。
`enable-theme-functions' から呼ぶ。引数はフックから渡されるテーマ名で、参照しない。"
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
  ;; git-commit-fill-column は magit 4.x で廃止。fill-column を直接設定する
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

;; skk がロード時に require するので起動時には読み込まない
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
  ;; パッケージ名は ddskk、skk-mode の autoload が読む機能名は skk。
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
  ;; インジケータ設定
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
          ;; 送り位置の補正辞書。AkaruI のように最後の仮名で Shift を押しても
          ;; 本則の送り仮名 (明るい) が先に出るよう、サーバより前で引く。
          (skk-search-jisyo-file
           (expand-file-name "SKK-JISYO.okuri-hosei" skk-user-directory) 0 t)
          (skk-search-kakutei-jisyo-file skk-kakutei-jisyo 10000 t)
          (skk-search-jisyo-file skk-initial-search-jisyo 10000 t)
          (skk-search-server skk-aux-large-jisyo 10000)
          (skk-search-jisyo-file (expand-file-name "SKK-JISYO.neko" skk-user-directory) 10000) ; 『猫』の人名
	  (skk-lookup-search)
          ))

  ;; 類語: 通常の候補が尽きたあとに、岩波日本語表現辞典の類語グループの語を
  ;; 続けて出す (skk-search-prog-list の最後に足す。学習はしない)。
  ;; ~/Documents/github/skk-ruigo で make install すると、辞書が
  ;; ~/.skk.d/SKK-JISYO.ruigo に、skk-ruigo.el が user-lisp/ に入る。
  (when (require 'skk-ruigo nil t)
    (skk-ruigo-setup))

  ;; 送りすぎの補正。OkoNau と打つと「おこn /行/」が当たって「行なう」に
  ;; なる。漢字の読みに含まれる仮名まで送ってしまった形は辞書では直せない
  ;; ので、確定のときに余分な送り仮名を落として本則の「行う」にする。
  ;; 各要素は (見出し 落とす送り仮名 漢字)。常用漢字表の訓と SKK-JISYO.L の
  ;; 見出しを突き合わせて拾った。送り仮名が違えば触らない (ふk+け の
  ;; 「深ける」など)。「侘び寂び」と書けるよう さb/寂 は入れていない。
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
;; DDSKK はミニバッファに入っても自動では ON にならない。skk-setup-minibuffer は
;; skk-minibuffer-origin-mode を見るだけだが、DDSKK 17.2 ではこの変数を
;; セットするコードが存在しないため、素で hook に足しても何も起きない。
;; そこで呼び出し元バッファの入力モードを自前で判定して引き継ぐ。
(defvar my/skk-minibuffer-commands
  '(consult-line consult-ripgrep consult-outline consult-buffer consult-fd)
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
        ;; skk-insert 後のかな整理用。抜けるときは DDSKK 側の
        ;; minibuffer-exit-hook が外してくれる (skk.el:5072)。
        (skk-add-skk-pre-command)))))

(add-hook 'minibuffer-setup-hook #'my/skk-minibuffer-inherit-mode)

;; Emacs 32 の文字幅測定は work-buffer に文字列・プロパティを入れ、最後に
;; erase-buffer する。この内部編集が deactivate-mark を立て、doom-modeline の
;; 幅測定を伴う C-n/C-p で、未編集バッファの選択まで解除されることがある。
;; work-buffer--release の kill-all-local-variables 'reset の不具合を回避する。
;; 測定は本文編集ではないので、測定中だけ変更フック（選択解除を含む）を抑止。
;; deactivate-mark は buffer-local のため、呼び出し元での let 束縛だけでは防げない。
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
  ;; テーマによっては mode-line に :box が付いて高さがズレるので毎回落とす。
  ;; :custom-face だとテーマ読み込み後に上書きされるため hook で対応。
  (defun my/kill-mode-line-box (&rest _)
    (dolist (f '(mode-line mode-line-active mode-line-inactive))
      (set-face-attribute f nil :box nil)))
  (add-hook 'enable-theme-functions #'my/kill-mode-line-box)
  (my/kill-mode-line-box)
  ;; def-modeline には文字列とセグメント名しか書けないので、アイコンは
  ;; セグメント側で付ける。doom-modeline-icon なら端末では ✎/➡ に落ちる。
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
  ;; *Ilist*（幅 40 桁のサイドウィンドウ）用の最小構成
  (doom-modeline-def-modeline 'my-ilist
    '(bar buffer-info)
    '(" "))
  (doom-modeline-mode 1))

;;; 便利ツール & 自作関数

(use-package dmacro
  :ensure t
  :bind ("C-M-'" . dmacro-exec))

(use-package nhg-minor-mode
  :ensure (nhg-minor-mode
           :url "https://github.com/ichibeikatura/nhg-minor-mode")
  :defer t
  ;; markdown-ts-mode は text-mode 派生なので text-mode-hook で拾える。
  ;; markdown-ts-view-mode は親が nil で text-mode-hook が走らないため個別に指定する。
  :hook ((text-mode markdown-ts-view-mode) . nhg-minor-mode))

(use-package proofreader
  :ensure (proofreader
           :url "https://github.com/ichibeikatura/proofreader.el")
  :defer t
  :custom
  ;; proofreader-select-model が選んだモデルを保存するファイル。既定は
  ;; ~/.emacs.d 直下なので var/ へ。proofreader-model はここで設定しない
  ;; （設定すると保存した選択より優先されてしまう）。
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
  ;; 既定は ~/.emacs.d 直下。no-littering は対応していないので自分で var/ へ寄せる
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

;; Emacs のサーバ。zellij-send の Claude Code フック（Stop・状態フック）は
;; emacsclient で Emacs に知らせるので、起動時に立てておく（立っていなければ
;; フックが届かず、ダッシュボードの状態が画面だけからの推測になる）。
(use-package server
  :ensure nil
  :config
  (unless (server-running-p)
    (server-start)))

(use-package zellij-send
  :ensure (zellij-send
           :url "https://github.com/ichibeikatura/zellij-send.el")
  :defer t
  :commands (zellij-send)
  :custom
  ;; 新規の Claude Code セッションを Remote Control 付きで起動（スマホから操作）
  (zellij-send-remote-control t)
  ;; スラッシュコマンド一覧のキャッシュ。既定は ~/.emacs.d/zellij-send/ なので var/ へ
  (zellij-send-slash-cache-directory
   (no-littering-expand-var-file-name "zellij-send/slash-commands/"))
  ;; 新規セッションを 500 行にする。会話全体が黒板に映り、過去の発言を
  ;; ターミナルの文字を縮めずに読める（80 行と比べて重さはほぼ同じ。実測済み）
  (zellij-send-session-size '(320 . 500)))

;; セッション一覧ダッシュボード。zellij-send.el と同じリポジトリに同梱されて
;; いるので :ensure nil（elpaca がリポジトリごと load-path に入れている）。
;; C-c t → D、または zellij-send バッファで C-c C-a → d でも開く。
(use-package zellij-send-dashboard
  :ensure nil
  :defer t
  :commands (zellij-send-dashboard)
  :custom
  ;; 下部に内容ぴったりの高さで開く（セッションは数個なので画面を占有しない）
  (zellij-send-dashboard-max-height 16)
  (zellij-send-dashboard-tail-width 40)
  ;; 使用状況（/usage 相当）: statusLine フックが書くキャッシュを読む
  (zellij-send-dashboard-show-usage t)
  (zellij-send-dashboard-usage-timezone "Asia/Tokyo"))

(use-package post-hatena
  :ensure (post-hatena
           :url "https://github.com/ichibeikatura/post-hatena.el")
  :defer t
  :commands (post-hatena post-hatena-draft)
  :custom
  (post-hatena-hatena-id "cocolog-nifty")
  (post-hatena-blog-id "cocolog-nifty.hatenablog.com"))

;; 本を書く作業台 shosei の Emacs 側のおまけ。M-x shosei-init で本のフォルダを
;; 作って dired で開く。本体の Python スクリプト shosei は ~/.bin に置いてある
;; （PATH 上にあることが前提）。
(use-package shosei
  :ensure (shosei
           :url "https://github.com/ichibeikatura/shosei")
  :defer t
  :commands (shosei-init)
  :custom
  ;; 本のフォルダを聞くときの起点
  (shosei-default-directory "~/Documents/"))

(elpaca (ndl-search
         :url "https://github.com/ichibeikatura/ndl-search")
  (autoload 'ndl-search "ndl-search" nil t))

(defun my/epub-convert ()
  (interactive)
  (when (buffer-modified-p) (save-buffer))
  (let ((script-path (expand-file-name "~/Documents/github/convert_epub/convert_epub.py")))
    (message "Generating EPUB...")
    ;; 出力 (stderr 込み) は *Shell Command Output* に出る。失敗時に
    ;; 成功メッセージで上書きしないよう終了コードを見る。
    (let ((status (shell-command-on-region
                   (point-min) (point-max)
                   (concat "python3 " (shell-quote-argument script-path)))))
      (unless (eql status 0)
        (message "EPUB generation failed (exit %s)" status)))))

;; 和暦の日付を西暦に直す（C-c d の日付入力用）。
;; 明治5年までは旧暦なので、月日はそのまま西暦の月日として扱われる点に注意。
(defconst my/date-ja-eras
  ;; (元号 略号 元年の西暦 始まりの日 終わりの日)。日は (年 月 日)、nil は制限なし。
  ;; 明治の始まりは旧暦の日付を弾かないよう nil にしてある。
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
  "INPUT を (年 月 日) の西暦にする。月日が無ければ (年 nil nil)。
読めなければ nil、存在しない日付なら user-error。
例: 19240503 / 1924年5月3日 / 大正130503 / 大正13年5月3日 / T13.5.3 /
大正十三年五月三日 / 大正13（月日なし）。全角の数字や記号も可。"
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
     ;; 年と月日がひと続き: 19240503 / 大正130503 / 大正1 0503
     ((string-match (concat "\\`" (if era "\\([0-9]\\{1,2\\}\\)" year-re)
                            "\\s-*年?\\s-*\\([0-9]\\{2\\}\\)\\([0-9]\\{2\\}\\)\\'")
                    s)
      (setq y (match-string 1 s) m (match-string 2 s) d (match-string 3 s)))
     ;; 区切りあり: 1924年5月3日 / 大正13年5月3日 / T13.5.3 / 1924 5 3
     ((string-match (concat "\\`" year-re sep1 num sep2 num "\\s-*日?\\'") s)
      (setq y (match-string 1 s) m (match-string 2 s) d (match-string 3 s)))
     ;; 年だけ: 大正13 / 大正13年 / 1924年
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
  "PROMPT で日付を読み、西暦の (年 月 日) を返す。
年だけ入れたときは月日を続けて聞く。"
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

;; 対象は user-lisp/ のみ。バイトコンパイルは prepare-user-lisp が見るが、
;; ネイティブコンパイルまではしないのでここで明示的に走らせる。
;; init.el は起動時にソースが読まれるため .eln は
;; 使われない上、コンパイル用サブプロセスでは elpaca-use-package-mode が
;; 無効なので use-package の :ensure が compile 時に素の package.el で実行され
;; elpa/ が生成される副作用がある。elpaca/builds/ は elpaca がコンパイル済み。
(defun my/native-comp-packages ()
  (interactive)
  (let ((dir (locate-user-emacs-file "user-lisp/")))
    (when (file-directory-p dir)
      (native-compile-async dir t))))

;; init.el ends here
