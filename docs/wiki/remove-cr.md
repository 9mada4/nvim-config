# ^M を取り除く

Excel で保存した CSV を開いたときなどに出る `^M` を、開いているファイル全体から取り除く。CSV 以外のファイルでも使える。

| 操作 | 動き |
| --- | --- |
| `Space c m` | ファイル全体の `^M` を取り除く（保存はしない。`u` 1 回で戻る） |

## ^M が出る理由

`^M` は改行コードの CR のこと。Excel の CSV は、行の終わりが CRLF、セルの中の改行 (Alt+Enter) が LF だけになる。2 種類が混ざったファイルを Neovim は LF のファイルとして読むので、残った CR が `^M` と表示される。

| ファイルの改行コード | 見え方 | `Space c m` の動き |
| --- | --- | --- |
| CRLF と LF が混ざっている | 行末に `^M` | 行末の `^M` を消す |
| CR だけ | 全体が 1 行で、途中に `^M` | `^M` を改行に置き換える |
| 全部 CRLF | `^M` は出ない | 何も変えず、通知だけ出す |

`^M` を取り除いて保存すると、改行コードは LF になる。全部 CRLF のファイルを LF にしたいときは `:set ff=unix` してから保存する。

| 役割 | ファイル |
| --- | --- |
| 取り除く処理 | `lua/config/remove_cr.lua` |
| `Space c m` | `lua/config/keymaps.lua` |
| テスト | `tests/remove-cr.lua`（`nvim --clean --headless -i NONE -l tests/remove-cr.lua`） |
