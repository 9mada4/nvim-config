# TeX (LaTeX)

この設定で `.tex` を書くときの動き方のまとめ。プラグイン (vimtex など) は使わず、自前の Lua で組んでいる。

| 役割 | ファイル |
| --- | --- |
| ビルド、PDF を開く、クリーン、保存時の処理 | `lua/config/latex.lua` |
| 補完 (コマンド、環境、ラベル、文献、ファイルパス) | `lua/config/cmp_tex_commands.lua` |
| 補完メニューの設定 ([補完メニュー](completion.md)) | `lua/plugins/coding/cmp.lua` |
| `{` の自動ペア | `lua/plugins/editor/autopairs.lua` |
| ℃ の書き方のヒント | `lua/config/tex_celsius_hint.lua` |
| キーマップ | `lua/config/keymaps.lua` |

## 必要なもの

ビルドには次のコマンドが PATH 上に必要。足りないと `Missing TeX command(s) on PATH: ...` と出てビルドしない。

- `latexmk`
- `uplatex`
- `upbibtex`
- `dvipdfmx`

macOS は `brew install --cask mactex-no-gui` で全部入る (README の Install 手順に記載済み)。
Windows は TeX Live を公式のインストーラーで入れる (README の Install 手順に記載済み)。

`biber` と `upmendex` も latexmk の設定には入っているが、起動時のチェック対象ではない。biblatex や索引を使う文書でだけ必要になる。

## ルートファイルの決め方

ビルドするのは「ルートファイル」(`\documentclass` がある本体) で、今開いているファイルではない。次の順で探す。

1. ファイル先頭 20 行の中のマジックコメント

   ```tex
   % !TEX root = ../honshi.tex
   ```

   相対パスは今のファイルがあるフォルダからの位置。`!TeX` のように大文字小文字が違っても読む。

2. 今のフォルダから上へたどって最初に見つかった `honshi.tex`

どちらも見つからないと、保存しても何も起きず、`:TexBuild` などは `TeX root file was not found` と出る。
`honshi.tex` 以外の名前の本体を使うときは、分割したファイルにも本体にもマジックコメントを書いておく。

## ビルドと PDF

### 保存すると自動でビルドする

`.tex` を保存すると、ルートファイルを latexmk でビルドする。

- 保存時のビルドのあと PDF を開くかは `Spc to` で切り替える。初期は開く (下記)。
- PDF はルートファイルと同じフォルダに `ルート名.pdf` で出る。
- 成功すると `updated ○○.pdf` と通知が出る。
- ビルド中にもう一度保存したら、今のビルドが終わったあとにもう 1 回だけビルドする。

### コマンドとキー

| コマンド | キー | 動き |
| --- | --- | --- |
| `:TexBuild` | なし | ビルドして、成功したら PDF を開く |
| `:TexBuildNoOpen` | なし | ビルドだけして PDF は開かない (AI エージェントにビルドさせるときはこちら) |
| `:TexOpenPdf` | `Spc tf` | ビルドせずに今ある PDF を開く。PDF がなければ `PDF not found` |
| `:TexClean` | `Spc tc` | 中間ファイルを消す (下記) |
| `:TexAutoOpenToggle` | `Spc to` | 保存時のビルドのあと PDF を開くかを切り替える (下記) |

PDF は OS の既定アプリで開く (`vim.ui.open`。macOS は `open`、Windows は `start`)。Skim や SumatraPDF を既定にしておけば、PDF を開いたまま再ビルドしても表示が更新される。

### PDF を自動で開くかの切り替え

`Spc to` (`:TexAutoOpenToggle`) で、保存時のビルドが成功したあと PDF を開くかを切り替える。押すたびに `auto open PDF after build: ON` / `OFF` と通知が出る。

- 初期は ON。設定は保存しないので、Neovim を起動し直すと ON に戻る。
- 切り替わるのは保存時のビルドだけ。`:TexBuild` は常に開き、`:TexBuildNoOpen` は常に開かない。

### ビルドの中身

latexmk に `-norc` を付けて、`~/.latexmkrc` やプロジェクトの `latexmkrc` は読まない。設定はすべて `latex.lua` の中にある。

| 段階 | コマンド |
| --- | --- |
| LaTeX | `uplatex -kanji=utf8 -no-guess-input-enc -synctex=1 -interaction=nonstopmode -file-line-error` |
| BibTeX | `upbibtex` |
| biber | `biber --bblencoding=utf8 -u -U --output_safechars` |
| 索引 | `upmendex` |
| DVI → PDF | `dvipdfmx` (`-pdfdvi`) |

`.synctex.gz` は作っているが、Neovim と PDF ビューアの間でジャンプする設定 (forward / inverse search) はしていない。

## エラーが出たとき

ビルドが失敗すると `build failed: ○○.tex` と通知が出て、latexmk の出力が quickfix に入り、quickfix ウィンドウが開く。

- `-file-line-error` を付けているので、`ファイル:行: エラー` の行で Enter を押すとその場所へ飛ぶ。
- `:cnext` / `:cprev` で次と前のエラーへ移動する。
- 次に成功すると quickfix は空になる。

### 中間ファイルのせいでビルドが通らないとき

前回の失敗で壊れた `.aux` などが残っていると、直したあとも失敗し続けることがある。`Spc tc` (`:TexClean`) で消してから保存し直す。

消すのはルートファイルと同じ名前の次の拡張子と、同じフォルダの bibunits / minted の生成物。`.tex` と `.pdf` は消さない。

- `aux bbl blg idx ind lof lot out toc acn acr alg glg glo gls ist fls log fdb_latexmk synctex.gz nav snm vrb dvi`
- `bu*.aux` `bu*.bbl` `bu*.blg` `_minted*`

保存時のビルドでは自動では消さない (2026-11 に自動クリーンをやめた)。

## 編集まわりの設定

### バッファの設定 (filetype が `tex` / `plaintex` / `latex`)

- 自動インデントは前の行に合わせるだけ。`smartindent`、`cindent`、`indentexpr` は切ってある。
- `textwidth = 0` で自動改行しない。長い行は画面上で折り返す (`wrap`、`linebreak`、`breakindent`)。
- コメント行で改行しても `%` を自動で付けない。

### 改行コードは LF に揃える

`.tex` `.bib` `.sty` `.cls` を保存すると、改行コードを LF にして行末の `\r` を消す。Windows で作ったファイルでも保存すれば LF になる。

### `{` の自動ペア

TeX では `{` を打つと、後ろに文字があっても必ず `}` を入れる。`\{` (エスケープした括弧) のときは入れない。

### 色分け

Tree-sitter の `latex` パーサーは入れているが、`.tex` では起動していない。色分けは Neovim 標準の syntax。

## 補完

TeX のバッファでは補完の候補元が `tex_commands` (自前)、`buffer_words` (自前)、`path`、`lsp` の順になる。TeX 用の LSP (texlab など) は入れていない。

| 書いているところ | 出る候補 |
| --- | --- |
| `\` のあと | よく使うコマンドのスニペット (`\section`、`\frac`、`\includegraphics`、ギリシャ文字など) |
| `\begin{` / `\end{` のあと | 環境名 (`figure`、`table`、`tabular`、`itemize`、`enumerate`、`equation`、`align`、`bibunit`) |
| `\ref{` `\eqref{` `\cref{` など | プロジェクト内の `\label` |
| `\cite{` `\citep{` `\parencite{` など | `\bibliography{}` や `\addbibresource{}` で指定した `.bib` の文献キー。`,` で区切った 2 つ目以降も出る |
| `\includegraphics{` | 画像ファイル (`png jpg jpeg pdf eps svg`) |
| `\input{` `\include{` `\subfile{` | `.tex` ファイル |
| `\bibliography{` `\addbibresource{` など | `.bib` ファイル |
| 数式を始める `$` のあと | `$\mathrm{}$` |

- `\begin` の候補には、図 (`\begin figure textwidth`) と booktabs の表 (`\begin table booktabs`) のひな形もある。
- `{` を打って `}` が自動で入った直後に、ラベル、文献、ファイルの候補が自動で出る。
- ラベルと文献キーは、ルートファイルから `\input` / `\include` をたどってプロジェクト全体から集める。ルートが見つからないときは今のファイルだけを見る。
- ラベルや文献を補完している間は、`buffer_words` (開いているファイルの単語) の候補は出さない。

## ℃ の書き方のヒント

`℃` や `°C` を直接書くと、`siunitx なら \SI{550}{\celsius} にすると表記が揃います` というヒントが出る。LSP の警告と同じ診断 (HINT) なので、行末の文字・左端の印・下線で見える。本文は自動では書き換えない。ヒントのある行でノーマルモードの `Enter` を押すと、勧める書き方に置き換わる。

- 対象: `℃`、`\textcelsius`、`°C` (`˚C` `ºC` も)、`^\circ C` `^{\circ}\mathrm{C}`、`\degree C`、`\textdegree C`。数値の直後の `\celsius` も対象。
- 直前の数値 (`-20`、`25.5`、`550 \pm 5` など) は `\SI{…}` の中に入れて勧める。数値がない所 (`温度 [℃]` など) では `\si{\celsius}` を勧める。
- `\SI{550}{℃}` のように単位の引数へ直接書くと `\celsius` を勧める。
- `Enter` で直すとき、行にヒントが 1 つだけならそのまま置き換わる。複数あるときは、まず一覧のダイアログ (番号、元の書き方 → 勧める書き方) が出る。そこで `Enter` を押すと番号の入力ダイアログになり、数字キー (1〜9) でその番号だけ、`a` ですべてを置き換える。一覧の段階で数字や `a` を直接押してもよい。`q` か `Esc` で何も変えずに閉じる。直したあとに残りが 2 つ以上あれば、次の `Enter` でまた一覧が出る。
- ヒントがない行では普通の `Enter`。
- `%` 以降のコメントは見ない。表示の更新は、開いたときと挿入モードを抜けたとき。
- `\SI` を使うにはプリアンブルに `\usepackage{siunitx}` が必要。siunitx v3 では `\qty{550}{\celsius}` とも書ける。

確認は次のテストで行う。

```
nvim --clean --headless -i NONE -l tests/tex-celsius-hint.lua
```

## よくあるトラブル

| 症状 | 原因と対処 |
| --- | --- |
| 保存してもビルドされない | ルートファイルが見つかっていない。マジックコメントを書くか、本体を `honshi.tex` にする |
| `Missing TeX command(s) on PATH` | TeX が入っていないか、Neovim から PATH が見えていない。ターミナルで `which latexmk` を確認する |
| 直したのにエラーが消えない | 中間ファイルが壊れている。`Spc tc` で消してから保存 |
| 保存しても PDF が開かない | `Spc to` で自動で開くのを OFF にしている (初期値は ON)。もう一度 `Spc to` を押すか、`Spc tf` で開く |
| `PDF not found` | まだ一度もビルドが成功していない。quickfix のエラーを確認する |
| 文献が `?` になる | `\bibliography{}` のパスや `.bib` のキーを確認する。BibTeX は自動で回るので、保存し直すだけでよい |
