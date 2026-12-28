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
Spc sr             今開いているファイルの中を置換（ポップアップ内にキーの説明あり）
※ 閉じた後は通常モードの `u` でも直前の置換操作を戻せる
Spc sR             作業ディレクトリ全体を検索・置換（別画面）
※ Spc sR の画面で Normal の Enter: 操作の一覧（下に分割）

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
Spc to             保存後 PDF 自動オープン ON/OFF（初期は ON）
## drawio
nvim-tree Enter    nvim で編集
nvim-tree s        ブラウザかアプリで開く
Spc dr             開き先をブラウザ ⇄ アプリに切替（初期はブラウザ）
## CSV
Spc cv             表表示 ON/OFF（初期は OFF）
Tab / Shift-Tab / Enter  セル移動（表表示 ON 時）
Spc cm             ^M を取り除く（CSV 以外でも使える）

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
## Claude Vim モード（通常の Vim と違うところだけ）
※ チャット側は通常の Neovim のキー（j k v y / など）がそのまま使える
jj / Esc           入力欄 INSERT からチャットへ
i / a              チャットから入力欄へ（INSERT）
Enter              チャットから入力欄へ（NORMAL のまま）
Ctrl-C             チャットで中断
Esc                入力欄 NORMAL からチャットへ
※ 入力欄 NORMAL では Spc と Ctrl-w が Neovim のキー（Spc + 他のキーも使える）

# Git  Neogit
※ Neogit の画面内にキーの一覧が出るので、ここには画面に出ないものだけ書く
Spc gg             Neogit を開く（Unstaged changes の見出しにカーソル）
Spc gd             git diff
※ すぐ push: `s` ステージ → `c` `g` コミット → `:wq` → `P` `p`
※ `c` → `g` / `G` はステージ済みの変更だけが対象（-a などは無視）
## コミット編集画面
:wq / Ctrl-c Ctrl-c  コミット
Ctrl-c Ctrl-k      中止
Spc gm             LLM の補足文をもう一度見る（G のとき、q/Esc で閉じる）

# Vim  コマンド
:q                 quit
:q!                force quit
:w                 save
:e                 open
