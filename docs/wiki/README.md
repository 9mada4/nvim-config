# Wiki

この設定の機能ごとの使い方メモ。ページを足したらここに 1 行追加する。

| ページ | 内容 |
| --- | --- |
| [コンフリクトの解消](git-conflict.md) | コンフリクトした箇所ごとに残す側を ↑↓ と Enter で選ぶ（VS Code 風） |
| [Neogit](neogit.md) | 開いた直後は Unstaged changes にカーソル。`s` → `c g` → `:wq` → `P p` ですぐ push |
| [補完メニュー](completion.md) | 入力中に出る候補の操作、ファイルの種類ごとに何が出るか、直すときの場所 |
| [TeX](tex.md) | LaTeX のビルド、PDF の開き方、補完、トラブル対応 |
| [draw.io](drawio.md) | Enter は nvim で編集、nvim-tree の `s` はブラウザかアプリで開く（`Spc d r` で切り替え） |
| [行末コメントを揃える](align-comment.md) | Visual で選んだ行の行末コメントを、上にある行末コメントの列に揃える（`Space ;`） |
| [^M を取り除く](remove-cr.md) | Excel で保存した CSV などに出る `^M` を、ファイル全体から消す（`Space c m`） |
| [swap ファイルが見つかったとき](swap-file.md) | 英語の E325 画面の代わりに、日本語の警告を出し、そのあとに標準と同じ英語の入力欄を出す（緑のキーを押せばおすすめ） |
| [プラグインの更新手順](plugin-update.md) | 月 1 回 `:Lazy update` して `lazy-lock.json` を commit、ほかの PC は `:Lazy restore` |

関連ドキュメント:

- [shortcuts.md](../shortcuts.md): `Spc + ?` で出るショートカット一覧
- [hammerspoon-ime-terminal.md](../hammerspoon-ime-terminal.md): macOS の IME 切り替え
