# Help  ヘルプ
Spc ?              ヒント表示（j/k スクロール  ]] [[ 見出しへ移動  q 閉じる）

# Move  移動
h j k l            左 下 上 右（← ↓ ↑ →）
Ctrl-w h/j/k/l     ウィンドウ移動
gg / G             ファイルの先頭 / 末尾
0 / $              行頭 / 行末
w / b / e          次の単語の頭 / 前の単語の頭 / 単語の末尾
zt / zz / zb       画面表示: カーソル行を 上 / 中央 / 下

# Mode  モード
Esc / Ctrl-[ / jj  ノーマルに戻る（jj は Insert のみ）
i a o O            Insert に入る: 左 / 右 / 下に行 / 上に行
v / V / Ctrl-v     Visual: 文字 / 行 / 矩形

# Edit  編集
u                  undo
Ctrl-r             redo
v 選択 → gc        選択した行をコメント切替
## Copy / 編集 / カット
| | Vmode | 行全体 | 単語 | Cursorから終わりまで
| Copy | vy | yy | vwy | Y
| 編集 | vc | cc | vwc | C
| カット | vd | dd | vwd | D
## macOS
⌘Z                 Insert で undo（Insert を継続）
⌘⇧Z                Insert で redo（Insert を継続）
⌘V                 ターミナル標準の貼り付け
※ ⌘Z / ⌘⇧Z はターミナル側から Neovim へキーを送信する設定が必要

# Search  検索・置換
/ / ?              下 / 上に検索
*                  カーソル単語を検索
n / N              次 / 前の候補を選択
Spc h              検索ハイライト ON/OFF（`:noh` は一時解除）
Spc sR             作業ディレクトリ全体の検索・置換
※ Spc sR の Normal で Enter: 全アクション選択（下分割）
## Spc sr  バッファ内の置換ポップアップ
Spc sr             現在のバッファをポップアップで置換（検索語 → Tab → 置換語 → Enter）
j / k              プレビューの選択を移動
y / Enter          1件置換
n                  スキップ
a                  残り全部置換
l                  1件置換して終了
u                  直前の置換を戻す
s                  次の検索・置換を開始
e / E              既存の入力を編集
q                  閉じる
※ 閉じた後は通常モードの `u` でも直前の置換操作を戻せる

# Rename  リネーム提案
※ for・引数・local の名前を打ち直すと、同じスコープの残りも変えるか表示
Tab                選ぶ（下のキーで決定）
y                  全部変更
s                  ひとつずつ（置換ポップアップ）
n                  今回はしない
1 / 3 / t          1時間オフ / 3時間オフ / 今日はオフ
Esc                閉じる
:RenameHint on     再開（`:RenameHint status` で状態）

# Files  ファイル別
## Markdown
Spc mp             写真ペースト
Spc mi             環境で開く
Spc mb             ブラウザで開く
Spc mv             md 外部プレビュー
## TeX
Spc tf             PDF を開く
Spc tc             途中生成物を削除
Spc to             保存後 PDF 自動オープン ON/OFF（初期は OFF）
## drawio
nvim-tree Enter    nvim で編集
nvim-tree s        ブラウザかアプリで開く
Spc dr             開き先をブラウザ ⇄ アプリに切替（初期はブラウザ）
## CSV
Spc cv             表表示 ON/OFF（初期は OFF）
Tab / Shift-Tab / Enter  セル移動（表表示 ON 時）

# AI  Claude: Spc c_   Codex: Spc x_
Spc cc / xc        開閉
Spc cf / xf        移動
v → Spc cs / xs    選択範囲を送信
Spc ca / cd        差分を採用 / 却下（Claude のみ）
## 入力欄
Ctrl-V             画像貼り付け（⌘V ではない）
Ctrl-J             入力欄で改行
Enter              Claude: 1行なら送信 / 複数行なら改行
Shift-Enter        Claude: 1行なら改行 / 複数行なら送信
Esc                中断 / Vim モード時はノーマルへ
Esc Esc            Neovim のノーマルモードへ
## スラッシュコマンド
/model             モデル変更
/vim               Vim モード切替（Claude は `/config` → Editor mode）
/clear / /new      新規チャット（Claude / Codex）
/exit              終了
## Claude Vim モード
jj / Esc           チャットへ（Neovim のキーで操作）
j k v y /          チャットではそのまま使える
i / a              入力へ（チャット・入力欄どちらも）
Enter              チャットから入力欄へ（NORMAL のまま）
Ctrl-C             チャットで中断
Esc                入力欄 NORMAL からチャットへ
Spc cc             閉じる（Spc + 他のキーも Neovim のまま使える）
Ctrl-w h/j/k/l     移動
Ctrl-w L / J       右 / 下へ寄せる

# Git  Neogit
Spc gg             Neogit を開く（Unstaged changes の見出しにカーソル）
Spc gd             git diff
※ すぐ push: `s` ステージ → `c` `g` コミット → `:wq` → `P` `p`
## Status 画面
Tab                Diff
s                  Stage
u                  Unstage
c                  Commit
x                  Discard
p                  Pull
P                  Push
Z                  Stash
?                  Help
q                  Close
## メニュー
Enter / Spc        実行
?                  日本語で説明
q / Esc            閉じる
p → -r → p / u     Pull --rebase（-r を ON にして取得元を選ぶ）
## コミット（c）
c → c              自分で書く
c → g              Gen-Rule: ルールで自動生成（LLM なし）
c → G              Gen-Rule+LLM: g の内容に LLM の補足文を加える
※ g / G はステージ済みの変更だけが対象（-a などは無視）
## コンフリクト
Enter              ファイルを開くと一番上へ移動
↑                  Current を残す
↓                  Incoming を残す
Enter              決定（最後で保存して閉じる）
## コミット編集画面
:wq / Ctrl-c Ctrl-c  コミット
Ctrl-c Ctrl-k      中止
Spc gm             LLM の補足文をもう一度見る（G のとき、q/Esc で閉じる）
※ 件名の次の行に本文を書くと、保存時や `:q` 時に空行が入る

# Vim  コマンド
:q                 quit
:q!                force quit
:w                 save
:e                 open
