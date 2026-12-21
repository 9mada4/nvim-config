[Help]   Spc + ?  ヒント表示（j/kでスクロール、qで閉じる）
[Move]    h j k l     Ctrl + w : move window
          ← ↓ ↑ →
     gg       next   ↱w  → w → w     画面表示
     ↑               ■jump word■    top    zt
 0 ← ■ → $   before   b ←  b ← ↲   center  zz
     ↓         end   ↳ → e  →  e   bottom  zb
     G                                       
[Mode]   Esc   ==   Ctrl + [   ==   jj (Insertのみ)
   Insert             Visual
 i  a  o  O        v   V    Ctrl+v
 左 右 下 上           行    矩形
[Edit]  Spc + mp  写真ペースト       u    undo
            + mi  環境で開く      Ctrl+r  redo
            + mb  ブラウザで開く    v選択→gc  ｺﾒﾝﾄ
            + mv  md外部プレビュー
       macOS Insert: ⌘Z undo / ⌘⇧Z redo（Insertを継続）
       macOS ⌘V: ターミナル標準の貼り付け
       ※ ⌘Z/⌘⇧Zはターミナル側からNeovimへキーを送信する設定が必要
       TeX   Spc + tf  PDFを開く
             Spc + tc  途中生成物を削除
             Spc + to  保存後PDF自動オープン ON/OFF（初期はOFF）
       drawio  nvim-tree: Enter nvimで編集 / s ブラウザかアプリで開く
             Spc + dr  開き先をブラウザ ⇄ アプリに切替（初期はブラウザ）
       CSV   Spc + cv  表表示ON/OFF（初期はOFF）
             Tab/Shift-Tab/Enter  セル移動（表表示ON時）

[AI]   Claude: Spc + c_   Codex: Spc + x_
       Spc + cc / xc  開閉
           + cf / xf  移動
       v選択 + cs / xs  選択範囲送信
           + ca / cd  差分を採用 / 却下（Claudeのみ）
       Ctrl-V      画像貼り付け（⌘Vではない）
       Ctrl-J      入力欄で改行
       Enter       Claude: 1行なら送信 / 複数行なら改行
       Shift-Enter Claude: 1行なら改行 / 複数行なら送信
       Esc         中断 / Vimモード時はノーマルへ
       Esc Esc     Neovimのノーマルモードへ
       /model      モデル変更
       /vim        Vimモード切替（Claudeは /config → Editor mode）
       Claude Vimモード:  jj / Esc でチャットへ（Neovimのキーで操作）
         チャット    j/k・v・y・/ そのまま   i / a 入力へ
                     Enter 入力欄へ（NORMALのまま）   Ctrl-C 中断
         入力欄NORMAL  Esc チャットへ   i / a 入力へ
         Spc cc 閉じる（Spc + 他のキーもNeovimのまま使える）
         Ctrl-w h/j/k/l 移動   Ctrl-w L / J 右 / 下へ寄せる
       /clear /new 新規チャット（Claude / Codex）
       /exit       終了

       Vmode 行全体 単語 Cursorから終わりまで   
 Copy   vy     yy   vwy    Y       
 編集   vc     cc   vwc    C       
 カット vd     dd   vwd    D       
[Search]           ? 上に検索   * カーソル単語検索
Spc sr  現在のバッファをポップアップで置換（検索語→Tab→置換語→Enter）
        プレビュー: j/k 選択  y/Enter 1件置換  n スキップ  a 残り全部置換
                    l 1件置換して終了  u 直前の置換を戻す  q 閉じる
                    s 次の検索・置換を開始  e/E 既存の入力を編集
        閉じた後は通常モードの u でも直前の置換操作を戻せる
[Rename] for・引数・local の名前を打ち直すと、同じスコープの残りも変えるか表示
        Tab 選ぶ: y 全部変更  s ひとつずつ（置換ポップアップ）  n 今回はしない
                  1 1時間オフ  3 3時間オフ  t 今日はオフ
        Esc 閉じる   :RenameHint on 再開 / status 状態
        / 下に検索   N ←→ n 選択
Spc sR  作業ディレクトリ全体の検索・置換
         Normal Enter  全アクション選択（下分割）
Spc h   検索Highlight ON/OFF   :noh 一時解除
[Git] Spc gg  Open Neogit（Unstaged changes の見出しにカーソル）   Spc gd  git diff
      すぐ push: s ステージ → c g コミット → :wq → P p
      Status: Tab Diff | s Stage | u Unstage | c Commit | x Discard
              p Pull  | P Push  | Z Stash   | ? Help   | q Close
      メニュー: Enter/Spc 実行   ? 日本語で説明   q/Esc 閉じる
      p → -r → p/u  Pull --rebase（-rをONにして取得元を選ぶ）
      c → c  自分で書く
      c → g  Gen-Rule: ルールで自動生成（LLMなし）
      c → G  Gen-Rule+LLM: gの内容にLLMの補足文を加える
              g/Gはステージ済みの変更だけが対象（-aなどは無視）
      コンフリクト: Enterでファイルを開くと一番上へ移動
                    ↑ Current  ↓ Incoming  Enter 決定（最後で保存して閉じる）
      編集画面: :wq / Ctrl-c Ctrl-c  コミット   Ctrl-c Ctrl-k  中止
                Spc gm  LLMの補足文をもう一度見る（Gのとき、q/Escで閉じる）
                件名の次の行に本文を書くと、保存時や:q時に空行が入る
[VimCmd]    :q  quit    :q!  force
            :w  save    :e   open
