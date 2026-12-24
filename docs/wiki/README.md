# Wiki

この設定の機能ごとの使い方メモ。ページを足したらここに 1 行追加する。

| ページ | 内容 |
| --- | --- |
| [コンフリクトの解消](git-conflict.md) | コンフリクトした箇所ごとに残す側を ↑↓ と Enter で選ぶ（VS Code 風） |
| [Neogit](neogit.md) | 開いた直後は Unstaged changes にカーソル。`s` → `c g` → `:wq` → `P p` ですぐ push |
| [TeX](tex.md) | LaTeX のビルド、PDF の開き方、補完、トラブル対応 |
| [draw.io](drawio.md) | Enter は nvim で編集、nvim-tree の `s` はブラウザかアプリで開く（`Spc d r` で切り替え） |
| [行末コメントを揃える](align-comment.md) | Visual で選んだ行の行末コメントを、上にある行末コメントの列に揃える（`Space ;`） |
| [swap ファイルが見つかったとき](swap-file.md) | 英語の E325 画面を、短い日本語のダイアログに置き換え。状況に応じて Enter の既定が変わる（変更が消える選択肢は既定にしない） |
| [プラグインの更新手順](plugin-update.md) | 月 1 回 `:Lazy update` して `lazy-lock.json` を commit、ほかの PC は `:Lazy restore` |

関連ドキュメント:

- [shortcuts.md](../shortcuts.md): `Spc + ?` で出るショートカット一覧
- [hammerspoon-ime-terminal.md](../hammerspoon-ime-terminal.md): macOS の IME 切り替え
