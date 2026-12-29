# 補完メニュー

入力中に出る候補の一覧。プラグインは blink.cmp（安定版の 1 系）で、足りない分を自前の Lua で足している。

## 操作

| キー | 動き |
| --- | --- |
| `Tab` / `Ctrl n` / `↓` | 次の候補を選ぶ |
| `Shift Tab` / `Ctrl p` / `↑` | 前の候補を選ぶ |
| `Enter` / `Ctrl y` | 選んでいる候補を確定する（何も選んでいなければ、ふつうの改行） |
| `Ctrl e` | 閉じる |
| `Ctrl Space` | 自分で開く |

- 最初はどの候補も選ばれていない。勝手に確定されることはない。
- メニューが出ていないときの `Tab` は、スニペットの次の欄へ移るか、ふつうの字下げになる。
- マクロ（`q`）の記録中と実行中は出ない。
- 引数がない関数を確定した直後に `(` を打つと、`()` が入ってカーソルが括弧の外に出る。

## 出る候補

| ファイル | 候補（上に出やすい順） |
| --- | --- |
| TeX | コマンド・ラベル・文献・ファイル名、本文の英単語、パス |
| HTML | タグの組（`<div></div>`）、LSP、パス、文字列 |
| Markdown | タグの組、パス、LSP、文字列（`` ` `` の中だけ） |
| そのほか | LSP、パス、文字列 |

- 「文字列」は `"` `'` `` ` `` の中だけで出る。同じファイルや開いているほかのファイルにある文字列と名前が候補になる。
- 本文の英単語は、日本語のすぐ後ろでも出る（`実験da` → `data`）。
- 打った文字が順番どおりに含まれていれば候補に残る（`pre` で `temperature` も残る）。頭から一致するものほど上に出る。

## ファイル

| 役割 | ファイル |
| --- | --- |
| キー、並び順、見た目 | `lua/plugins/coding/cmp.lua` |
| 自前の候補を blink.cmp につなぐ土台 | `lua/config/cmp_source.lua` |
| TeX のコマンドなど | `lua/config/cmp_tex_commands.lua` |
| TeX の本文の英単語 | `lua/config/cmp_buffer_words.lua` |
| HTML / Markdown のタグの組 | `lua/config/cmp_html_tag_pairs.lua` |
| 文字列の中 | `lua/config/cmp_string_words.lua` |
| `[` `{` を打った直後に開く | `lua/config/cmp_after_pair.lua` |
| 確定（確定の直後に打った文字が消えないようにする） | `lua/config/cmp_accept.lua` |
| 引数なし関数の `()` | `lua/config/cmp_call_parens.lua` |
| 枠の下のヒント、ステータスラインを避ける、説明の窓 | `lua/config/cmp_menu_window.lua` |
| テスト | `tests/completion.lua`、`tests/string-words.lua`、`tests/editing-pairs.lua` |

## 注意

- `cmp_after_pair.lua` と `cmp_menu_window.lua` は、blink.cmp の公開されていない部分を使っている。`:Lazy update` のあとは `tests/completion.lua` で確かめる。
- blink.cmp の 2 系は作り直しの途中なので、`version = "1.*"` で 1 系にとどめている。
- 絞り込みの部品（Rust 製）は、初めて起動したときに GitHub から自動で入る。入らないときは警告が出て、少し遅い Lua 版で動く。
- よく使う候補は少しずつ上に出るようになる。記録は PC ごとで、Git には入らない。
