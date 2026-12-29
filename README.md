# Neovim setup
## 目次
- [todo](#todo)
- [1. Install Neovim (include `Font`)](#install-neovim)
- [2. Set Font](#set-font)
- [3. Clone config](#clone-config)
- [4. Open Neovim](#open-neovim)
- [5. IME setting (optional)](#ime-setting)
- [6. Neogit](#neogit)
- [7. AI (Claude Code / Codex)](#ai)
- [8. First setup checklist](#first-setup-checklist)
- [How to update](#how-to-update)
- [If you require SSH](#if-you-require-ssh)
- [Folder structure](#folder-structure)
- [Uninstall (macOS / Homebrew)](#uninstall-brew)
- [Archive](#archive)

## todo

- [ ] `<` / `>` のタブ移動で，コメントアウトした行が移動しない
- [ ] Claude の入力欄で `y` や `d` をしても，クリップボードに届いていない
- [ ] Claude のチャット欄でコードをコピーすると，CLI では左の2スペースのインデントを除いてコピーされるが，Neovim 上ではそのインデントも含めてコピーされる
- [ ] Claude のチャット欄のコードを一括でコピーするボタンを追加する
- [ ] 自動インデント（reindent）が Tab 文字を入れるが，Tab キーの入力は `expandtab` で空白4つになるため，Python で TabError が出る（`expandtab` のときは空白で書くようにする）
- [ ] Claude の入力欄で複数行を送信できないことがある。複数行の判定に使っている `ctrl+g to edit in …` の表示が数秒で消えるため，判定が外れているらしい。判定を直し，通常のターミナルでも使える「常に送信」のキー（`Ctrl+Enter` か `Cmd+Enter`）を追加する
- [ ] Windows では，日本語入力中の `jj` で Normal モードに戻れない（設定スクリプト `tools/macos/google-japanese-input/jj-esc.py` が Mac 専用のため）

インストール時にやること(かっこ内は必要な場合のみ):

1. (Homebrew をセットアップ: https://brew.sh ) ※macOS。Windows は winget を使う
2. brew コマンドで必要ソフトをインストール → [1](#install-neovim)
3. Font を設定 → [2](#set-font)
4. 設定をクローン → [3](#clone-config)
5. Neovim を開き、`:Lazy` → `S` でプラグインを読み込む → [4](#open-neovim)
6. (IME を設定) → [5](#ime-setting)
7. チェックリストで確認 → [8](#first-setup-checklist)

<h2 id="install-neovim"></h2>

## 1. Install Neovim (include `Font`)

### Windows
Windows 11(PowerShell)での初回導入を想定した前提ツール(詳細インストール手順は省略):


```powershell
winget install -e --id Neovim.Neovim
winget install -e --id Git.Git
winget install -e --id DEVCOM.JetBrainsMonoNerdFont
winget install BurntSushi.ripgrep.MSVC
winget install -e --id charmbracelet.glow    # markdownプレビュー用
winget install -e --id GitHub.cli    # octo.nvim用
winget install -e --id OpenJS.NodeJS.LTS
winget install --source winget --exact --id tree-sitter.tree-sitter-cli
winget install -e --id Anthropic.ClaudeCode    # Claude Code CLI
winget install -e --id JohnMacFarlane.Pandoc    # Markdown から PDF への変換(md-pdf.nvim)用
npm install -g @openai/codex    # Codex CLI（Node.js を入れたあとで実行）
```
- Nodejsは管理者必要かも
- TeX Live は winget に無いので、[公式のインストーラー](https://tug.org/texlive/windows.html)で入れる。LaTeX のビルド(latexmk、uplatex)と Markdown の PDF 化(lualatex)用

### macOS

```zsh
brew install nvim
brew install --cask font-fira-code-nerd-font
brew install --cask font-udev-gothic-nf
brew install gh
brew install pngpaste
brew install glow
brew install ripgrep
brew install --cask claude-code
brew install codex
brew install daipeihust/tap/im-select
brew install tree-sitter-cli
brew install node
brew install pandoc
brew install --cask mactex-no-gui
```
- claude-code, codex: Neovim 内で使う AI の CLI
- pngpaste: 画像コピペ用, gh: github, glow: md preview用, ripgrep: テキスト検索用
- im-select: Neovim 起動時・フォーカス復帰時・挿入モード終了時の英数切り替え用
- tree-sitter-cli: nvim-treesitter(コードを構文解析して色分け・インデントに使うプラグイン)のパーサーのビルド用
- node: Mason での LSP(pyright、ts_ls、html)導入と markdown-preview.nvim のビルド用
- pandoc: Markdown から PDF への変換(md-pdf.nvim)用
- mactex-no-gui: LaTeX のビルド(latexmk、uplatex)と Markdown の PDF 化(lualatex)用

<h2 id="set-font"></h2>

## 2. Set Font
- macOS (Terminal.app)
  - Nerd Fontをいれる (参考: `https://formulae.brew.sh/cask/font-fira-code-nerd-font`)
  - UDEV Gothic NFLG をいれる (参考: `https://formulae.brew.sh/cask/font-udev-gothic-nf`) 
  - `設定 > プロファイル > フォント > 変更` → 左上で `等幅` へ変更し
  - `FiraCode Nerd Font Mono` や `UDEV Gothic NFLG` へ変更

- Windows (Windows Terminal)

  1. https://github.com/yuru7/udev-gothic/releases/ で`Nerd Fonts 合成版`のzipファイルをダウンロード
  2. 設定 > フォント > `UDEV Gothic NFLG Regular`をインストール
  3. Windows Terminal を開く
  2. `設定` (`Ctrl + ,`) を開く
  3. 対象プロファイル(例: PowerShell)を選択
  4. `外観` > `フォント フェイス` を `UDEV Gothic NFLG Regular`に変更
  5. `保存` を押して新しいタブを開き直す

<h2 id="clone-config"></h2>

## 3. Clone config
`macOS`:
```
NVIM_CONFIG_DIR="$(nvim --headless --clean +'lua io.write(vim.fn.stdpath("config"))' +qa)"

mkdir -p "$NVIM_CONFIG_DIR"

if [ ! -d "$NVIM_CONFIG_DIR/.git" ]; then
  git clone https://github.com/9mada4/nvim-config.git "$NVIM_CONFIG_DIR"
else
  git -C "$NVIM_CONFIG_DIR" pull
fi
```

`Windows 11 (PowerShell)`:
- 設定ディレクトリの設定->確認
```powershell
# 1. 設定ディレクトリのパスを設定(環境変数を使うのが一番確実！)
$NVIM_CONFIG_DIR = "$env:LOCALAPPDATA\nvim"
Write-Host "Config Directory: $NVIM_CONFIG_DIR"

# 2. フォルダの作成(すでにあってもエラーになりません)
New-Item -ItemType Directory -Force -Path $NVIM_CONFIG_DIR | Out-Null

# 3. クローンまたは更新の判定
if (-not (Test-Path (Join-Path $NVIM_CONFIG_DIR ".git"))) {
    # 注意: フォルダ内に .git はないが他のファイルがある場合、下の clone は失敗します。
    # その場合は、あらかじめ手動で nvim フォルダを削除するか中身を空にしてください。
    git clone https://github.com/9mada4/nvim-config.git $NVIM_CONFIG_DIR
} else {
    git -C $NVIM_CONFIG_DIR pull
}

# 4. 完了確認
Get-ChildItem -Force $NVIM_CONFIG_DIR
```

<h2 id="open-neovim"></h2>

## 4. Open Neovim
- macOS
```zsh
cd ~/.config/nvim
nvim
```
- Windows

```powershell
cd ~\AppData\Local\nvim
nvim
```
`:Lazy`->`shift+s`(S)で読み込み

Markdown のブラウザプレビューで `mermaid version 10.2.3` のエラーが出る場合は、`:Lazy build markdown-preview.nvim` で Mermaid 11 を導入し、Neovim を再起動してください。プラグイン本体に更新がない場合、`Sync` だけでは再ビルドされません。

<h2 id="ime-setting"></h2>

## 5. IME setting
(optional)

### macOS

`im-select` をインストールすると、`lua/config/ime.lua` が次のタイミングで入力ソースを ABC（英数）へ切り替えます。

- Neovim 起動時（`VimEnter`）
- Neovim にフォーカスが戻ったとき（`FocusGained`、挿入モード中も対象）
- 挿入モード終了時（`InsertLeave`）

切り替え時だけコマンドを実行するため、常駐プロセスやキー入力の監視は不要です。日本語は手動で切り替えて入力でき、挿入モードに入る際の日本語入力の自動復元は行いません。

前提と対象範囲:

- macOS の入力ソースに「ABC」を登録してください。
- ターミナルがフォーカス通知を Neovim に送る必要があります。標準ターミナル.appとChatGPT.app内のCodexでは確認済みです。
- `im-select` が未インストールなら何もしません。PATH にない場合は Homebrew の標準パスも検索します。

手動確認:

```zsh
im-select com.apple.keylayout.ABC
```

Neovim を再起動し、日本語入力に切り替えてから別アプリへ移動し、戻ったときに英数になることを確認してください。

#### Google日本語入力中の `jj` で Normal モードへ戻る

日本語入力中は `j` がIMEの未確定文字になり、Neovim の `jj` マッピングに届きません。そこで Google日本語入力のローマ字テーブルで `jj` を ESC 文字（U+001B）に変換し、`DirectInput` 属性で即確定させます。Neovim は ESC を受け取って Normal モードへ戻り、上記の `InsertLeave` で英数に切り替わります。キー監視の常駐プロセスは不要です。

設定（自動バックアップ）:

```zsh
python3 ~/.config/nvim/tools/macos/google-japanese-input/jj-esc.py
```

確認:

```zsh
python3 ~/.config/nvim/tools/macos/google-japanese-input/jj-esc.py --status
```

- 設定ファイル `~/Library/Application Support/Google/JapaneseInput/config1.db` を書き換え、変換エンジンを再起動します。バックアップは同じ場所に `config1.db.bak-日時` で作られます。
- 未確定文字がない状態の `jj` は即座に Esc になります。`かjj` のように未確定文字がある場合は Enter で確定すると、「か」が入力されてから Normal に戻ります。
- Google日本語入力全体の設定なので、他のアプリで `jj` を打つと制御文字が入ります。`っj` が必要な語（例: バッジ）は `xtu` などで入力してください。
- 設定画面でローマ字テーブルを編集・保存すると `DirectInput` 属性が消えるため、その後はスクリプトを再実行してください。
- macOS のターミナル上の Neovim で動作を確認済みです。
- 同梱の `romanji-hiragana.tsv` は Mozc の標準ローマ字テーブルです（`LICENSE.mozc`）。

元に戻す（元の「っ」+ j に戻す）:

```zsh
python3 ~/.config/nvim/tools/macos/google-japanese-input/jj-esc.py --remove
```

### Windows

macOS と同じ 3 つのタイミング（`VimEnter` / `FocusGained` / `InsertLeave`）で、`lua/config/ime.lua` が IME をオフにします。

- Windows の API で、手前のウィンドウの IME に「オフ」を直接伝えます。追加のソフトも、「無変換」キーの割り当ても不要です。
- 手動確認: 日本語入力をオンにして挿入モードで入力し、`Esc` を押すと「A」（英数）に戻ることを確認してください。
- 既存の Hammerspoon 方式(legacy)はこちらを参照してください: [docs/hammerspoon-ime-terminal.md](docs/hammerspoon-ime-terminal.md)

<h2 id="neogit"></h2>

## 6. Neogit

Neovim で `<Space>gg` を押すと Neogit のステータス画面が開きます。

### 基本操作

ステータス画面でよく使うキーです。画面の上2行にも主なキーが表示されます。

| キー | 操作 |
| --- | --- |
| `Tab` | 差分の開閉 |
| `s` / `u` | ステージ / ステージ解除 |
| `x` | 変更を破棄 |
| `c` | Commit メニュー |
| `p` / `P` / `Z` | Pull / Push / Stash メニュー |
| `?` | ヘルプ |
| `q` | 閉じる |

`git pull --rebase` をしたいときは、`p` → `-r` でスイッチをオンにし、取得元(`p` や `u`)を選びます。

### コンフリクトの解消

コンフリクトしたファイルを `Enter` で開くと、カーソルが一番上のコンフリクトに移り、残す側を選ぶモードになります。

| キー | 操作 |
| --- | --- |
| `↑` / `↓` | Current（`<<<<<<<` 側）/ Incoming（`>>>>>>>` 側）を選ぶ |
| `Enter` | 決定して次のコンフリクトへ。最後まで終わると保存して閉じ、Neogit に戻る |

ほかのキーは普段どおりです。詳しくは [wiki](docs/wiki/git-conflict.md) を見てください。

### メニューの操作

メニューでは、キーを直接押すほかに、カーソルで項目を選んで実行することもできます。

| キー | 操作 |
| --- | --- |
| `Enter` / `Space` | 選択中の項目を実行 |
| `?` | 選択中の項目の説明を日本語で表示 |
| `q` / `Esc` | 説明を閉じる。説明が出ていなければメニューを閉じる |

説明文は `lua/config/neogit_help_ja.lua` で追加・編集できます。まだ説明がない項目には、英語の説明と「説明未登録」が表示されます。

### コミット

`s` で変更をステージしてから `c` を押し、次のどれかを選びます。

| キー | メッセージの作り方 |
| --- | --- |
| `c` | 自分で書く |
| `g` (Gen-Rule) | ルールに沿って自動生成する(LLM は使わない) |
| `G` (Gen-Rule+LLM) | `g` の内容に、LLM が書いた補足文を加える |

どれを選んでもコミットメッセージの編集画面が開きます。内容を確認・修正してから、コミットするか中止するかを選びます。

| キー | 操作 |
| --- | --- |
| `:wq` / `Ctrl-c Ctrl-c` | コミットする |
| `Ctrl-c Ctrl-k` | 中止する |
| `<Space>gm` | LLM の補足文をもう一度見る(`G` で補足文を生成できたときのみ) |

`g` と `G` を使うときの注意点です。

- 対象はステージ済みの変更だけです。Commit メニューの `-a` などのスイッチは無視されます。
- 生成中も Neovim を操作できます。生成が終わると編集画面が開きます。
- LLM の生成に失敗した場合は、ルールで作ったメッセージだけが入ります。
- 生成中にステージの内容を変えると中断されるので、もう一度生成してください。
- LLM の文には誤りが混ざることがあります。特に変更内容や数値の単位は必ず確認してください。

### LLM について

モデルと実行ファイルはリポジトリに同梱しているので、Ollama や Python は不要です。

- 対応環境: macOS 14 以降の Apple Silicon、または Windows x64(Visual C++ ランタイムが必要)
- 容量: クローンに約 650 MB、初回利用時に作られるキャッシュに約 580 MB
- ライセンス、入手元、チェックサム: 同梱のライセンスファイルとマニフェストを参照

補足文は、変更箇所ごとに1文ずつ生成し、ファイル名を付けて並べたものです。変更箇所が多いほど時間がかかります。次のどれかに当てはまる変更箇所があると、そのファイルの補足文は省かれます。

- 生成された文が160字を超えた
- 文が途中で切れた
- プロンプトが8,192バイトを超えた

LLM には差分のほかに、変更箇所を含む関数や見出しなどの前後の内容も、参考として渡します(変更前・変更後それぞれ最大2,048バイト)。範囲は Tree-sitter で決め、パーサーがない場合やブロックが大きすぎる場合は周辺の行を使います。指示文を変えたいときは、`scripts/commit-msg-llm.lua` の `system_prompt` を編集してください。

### 開発メモ

- Neogit 本体は変更していません。Commit メニューの `g` / `G` は[公式の Popup Builder](https://github.com/NeogitOrg/neogit/blob/master/doc/neogit.txt#L2230) で追加しています。
- ステータス画面の上2行は、Neogit 標準のヒントを `disable_hint` で消し、代わりに仮想行で表示しています。キーは Neogit の設定に合わせて変わります。ウィンドウが狭いと右端が切れます。
- 環境変数 `NVIM_GENERATE_COMMIT_MSG=1` を付けて Neovim を Git のエディタとして起動すると、Neogit の外でも LLM の補足文を使えます。`<Space>gm` で開き、Enter でカーソル位置に挿入します。ステージ済みの変更がなければ、未ステージの変更が対象になります。

テストは次のコマンドで実行します。

```zsh
nvim --clean --headless -i NONE -l tests/neogit.lua
nvim --clean --headless -i NONE -l tests/neogit-popup.lua
nvim --clean --headless -i NONE -l tests/conflict-pick.lua
nvim --clean --headless -l tests/commit-msg.lua
```

Neogit は別タブで開くため、そこでコミットやプッシュをするとファイルツリー（nvim-tree）の git 記号（`✗` など）が描き直されずに残ることがあります。タブを戻ったときと Neogit の操作が終わったときにツリーを読み直すようにしています（`lua/config/nvim_tree_git_sync.lua`）。nvim-tree を更新したあとは次のテストで確かめます。

```zsh
nvim --clean --headless -i NONE -l tests/nvim-tree-git-sync.lua
```

引用符で包む入力（`"` `` ` `` `「` `『`）と引数なし関数の `()` は nvim-autopairs に、補完メニュー（[wiki](docs/wiki/completion.md)）は blink.cmp に合わせて動かしています。`:Lazy update` のあとは次のテストで壊れていないか確かめます。

```zsh
nvim --clean --headless -i NONE -l tests/editing-pairs.lua
nvim --clean --headless -i NONE -l tests/string-words.lua
nvim --clean --headless -i NONE -l tests/completion.lua
```

`>>` `<<` と Visual の `<` `>` は `#` で始まるコメント行もずらせます（`smartindent` を OFF にしているため）。インデント設定を変えたあとは次のテストで確かめます。

```zsh
nvim --clean --headless -i NONE -l tests/indent-shift.lua
```

for のループ変数や関数の引数・`local` 変数の名前を打ち直すと、同じスコープに残っている古い名前もまとめて変えるか小さなポップアップで聞きます（`Tab` で選ぶ、`Esc` で閉じる）。メニューの `s` を選ぶと、`<Space>sr` と同じ置換ポップアップがその変数の位置だけを候補にして開き、ひとつずつ選んで変えられます。スコープは Tree-sitter の locals クエリ（nvim-treesitter 同梱）で調べるので、パーサーが入っている言語（Lua / Python / JavaScript / TypeScript など）だけが対象です。`1時間` `3時間` `今日は` オフにでき、`:RenameHint on` で再開します。nvim-treesitter を更新したあとは次のテストで確かめます。

```zsh
nvim --clean --headless -i NONE -l tests/scope-rename-hint.lua
```

`*.drawio` / `*.dio` は、nvim-tree で Enter なら nvim で編集、`s` ならブラウザの draw.io か OS の既定アプリで開きます。`Space d r` で開き先を切り替えます（詳しくは [wiki](docs/wiki/drawio.md)）。変更したあとは次のテストで確かめます（ブラウザやアプリは起動しません）。

```zsh
nvim --clean --headless -i NONE -l tests/drawio.lua
```

`Spc ?` のヒントは `docs/shortcuts.md` を読み込み、見出しごとに色を分けてキーの列を揃えて表示します（`lua/config/shortcuts_memo.lua`）。`]]` / `[[` で見出しへ移動できます。`docs/shortcuts.md` の書き方は `shortcuts_memo.lua` の冒頭に書いてあります。変更したあとは次のテストで確かめます。

```zsh
nvim --clean --headless -i NONE -l tests/shortcuts-memo.lua
```

<h2 id="ai"></h2>

## 7. AI (Claude Code / Codex)

Neovim の中で Claude Code と Codex を開けます。どちらも画面の下半分に開きます。

1. ターミナルで `claude` と `codex` を一度起動し、ログインしておく
2. Neovim で次のキーを押す
   - Claude Code: `Spc cc`
   - Codex: `Spc xc`

そのほかのキーは `Spc ?` のヒントの「AI」の区分を見てください。

Neovim から開いた Claude には、このリポジトリの `claude/settings.json` を `--settings` で渡しています。入力欄は Vim モードです。`jj` か `Esc` でノーマルに戻ると、そのまま Neovim のノーマルモードに移り、チャットを `j`/`k`・`v`・`y` などで操作できます。`i` / `a` で入力欄に戻ります。描画は `"tui": "default"`（全画面オフ）にしています。fullscreen は代替画面に描くので、Neovim にスクロールバックが残らず、チャットをさかのぼれないためです。`~/.claude/settings.json` を変えなくても、クローンやプルだけで反映されます。

入力欄（INSERT）の `Enter` は、入力が1行なら送信、複数行なら改行です。`Shift+Enter` はその逆で、1行なら改行して複数行にし、複数行なら送信します。複数行かどうかは、入力欄の下の `ctrl+g to edit in …` の表示と各行の長さで判定しています。Claude のキー設定（`keybindings.json`）では Enter の動きを入力の行数で変えられないので、Neovim 側で振り分けています。ターミナルで直接 `claude` を起動したときは Claude の既定どおり（`Enter` で送信、`Shift+Enter` で改行）です。

<h2 id="first-setup-checklist"></h2>

## 8. First setup checklist
- `nvim --version` / `git --version` が通る
- Step 3 実行後に `nvim` で起動できる
- 初回起動で lazy.nvim / plugins の自動セットアップが完了する
- `:checkhealth` を実行し，致命的エラーがない
- (任意)`rg --version`, `glow --version` が必要に応じて通る

## How to update
Finder > `⌘ + Shift + .` > drag `$NVIM_CONFIG_DIR/lua` to upload file this repo

### `:Lazy` に `Breaking Changes` と表示された場合

`Sync` 後の更新履歴に出るオレンジ色の `Breaking Changes` はエラーではなく、
プラグイン側が破壊的変更として印を付けたコミットです。青色の
`updated from ... to ...` が表示されていれば、そのプラグインの更新自体は完了しています。
たとえば nvim-lspconfig の `` drop `lsp/rls.lua` `` は、廃止済みの Rust Language
Server (RLS) 用設定が削除されたという更新履歴です。この設定では RLS を使用して
いないため、追加の変更は不要です。

実際の起動エラーがないことは、Lazy の画面を閉じてから次のコマンドで確認できます。

```zsh
nvim --headless "+checkhealth vim.lsp" +qa
```

失敗する場合は、`nvim --version` で Neovim 0.11.3 以降を使用していることを確認した後、
`:Lazy sync` を再実行してください。エラーメッセージが表示されていない場合、
`Breaking Changes` の表示だけを理由にプラグインをダウングレードする必要はありません。

## If you require SSH
1. make `~/.ssh/config`
``` zsh
nvim ~/.ssh/config
```
2. paste this
You should change YOURKEY_ID
```text
Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/YOURKEY_ID
  IdentitiesOnly yes
  AddKeysToAgent yes
  UseKeychain yes
```
3. set YOURKEY_ID to Keychain
``` zsh
ssh-add --apple-use-keychain ~/.ssh/YOURKEY_ID
```
4. check
``` zsh
ssh-add -l
ssh -T git@github.com
```
## Folder structure

Run this:

``` zsh
nvim --clean --headless +"lua dofile(vim.fn.stdpath('config') .. '/scripts/save-tree.lua')" +qa
```

Output: `docs/STRUCTURE.txt`

<h2 id="uninstall-brew"></h2>

## Uninstall (macOS / Homebrew)

「1. Install Neovim」で入れたものをまとめて削除するコマンド。

> [!WARNING]
> この設定のために入れたものに限らず、以前から入っていたものや、他のアプリ・ツールが使っているものも削除される(`node`、`gh`、`ripgrep`、`mactex-no-gui` など)。残したいものはその行を除いて実行する。

```zsh
brew uninstall nvim
brew uninstall --cask font-fira-code-nerd-font
brew uninstall --cask font-udev-gothic-nf
brew uninstall gh
brew uninstall pngpaste
brew uninstall glow
brew uninstall ripgrep
brew uninstall --cask claude-code
brew uninstall codex
brew uninstall daipeihust/tap/im-select
brew uninstall tree-sitter-cli
brew uninstall node
brew uninstall pandoc
brew uninstall --cask mactex-no-gui
brew untap daipeihust/tap
```
- `brew untap daipeihust/tap`: `im-select` の導入時に自動で登録されたtap(公式以外のリポジトリ)を登録解除する。`im-select` を消してもtapは残り、`brew update` の確認対象になる。害はないので省略可。同じtapから他のものを入れている場合は実行しない。

<h2 id="archive"></h2>

## Archive

### Codex image shortcut（廃止）

Shortcuts.app でクリップボードの画像を `$CHAPPY_SCREENSHOT_PATH`（既定は `~/Pictures/Screenshot/screenshotToText.png`）に保存し、`Spc ci` でそのパスを Codex に送る機能でした。Claude Code も Codex も入力欄で `Ctrl-V` を押せば画像を直接貼れるので、廃止しました。コードはコミット `e761236` の `lua/plugins/editor/codex.lua` に残っています。`~/.zshrc` の `CHAPPY_SCREENSHOT_PATH` は不要になったので消してかまいません。
