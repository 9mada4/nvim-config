# draw.io

`*.drawio` と `*.dio` の開き方は 2 通り。

| 操作 | 動き |
| --- | --- |
| nvim-tree で `Enter`（や `:edit`） | ふつうに nvim のバッファで開き、XML として編集する |
| nvim-tree で `s` | ブラウザの draw.io か、OS の既定アプリ（draw.io アプリなど）で開く |
| `Space d r` | `s` と `:Drawio` の開き先を「ブラウザ ⇄ アプリ」で切り替える（切り替えるたびに通知で今の開き先が出る） |

`s` は drawio のファイルの上でだけ変わる。ほかのファイルやフォルダの `s` は nvim-tree 標準のまま（OS の既定アプリで開く）。

| 役割 | ファイル |
| --- | --- |
| 開く処理、開き先の切り替え、`:Drawio` | `lua/config/drawio.lua` |
| nvim-tree の `s` | `lua/plugins/ui/nvim-tree.lua` |
| `Space d r` | `lua/config/keymaps.lua` |
| テスト | `tests/drawio.lua` |

## 開き先

- **ブラウザ**（初期値）: draw.io のファイルは XML なので、ブラウザに直接渡しても図にならない。そこで draw.io 公式の埋め込みエディタ (`embed.diagrams.net`) を載せた小さな HTML を一時ファイルに書き、それを既定のブラウザで開く。図の中身は URL に載せず、ブラウザ側で埋め込みエディタに渡すだけなので、大きな図でも開ける (macOS / Windows (Nlab28) / Linux で同じ)。ネットワークに繋がっていないと埋め込みエディタが読み込めない。
- **アプリ**: ファイルをそのまま OS の既定アプリに渡す（macOS の `open`、Windows の `start` と同じ）。draw.io のアプリを入れていないと開けない。
- どちらを使うかは、nvim を起動するたびにブラウザに戻る（保存はしない）。

## ブラウザで開いたとき

- 一時ファイルは `:echo stdpath("cache")` の下の `drawio/` に置く。同じ図は同じファイルを上書きする。
- 編集した図は、ブラウザの「保存」を押すと元のファイル名で ダウンロード フォルダに保存される。元のファイルは直接は書き換わらないので、保存したものを元の場所へ上書きする。
- 存在しないファイル名を指定すると空の図が開く（ファイルは作られない）。

## コマンド

| コマンド | 内容 |
| --- | --- |
| `:Drawio` | 今のバッファのファイルを、今の開き先で開く |
| `:Drawio path/to/foo.drawio` | 指定した図を、今の開き先で開く |
| `:DrawioToggle` | `Space d r` と同じ。開き先を切り替える |

`foo.drawio.svg` や `foo.drawio.png` は対象外（`s` は標準の動き）。
