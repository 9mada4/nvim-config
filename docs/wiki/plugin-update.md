# プラグインの更新手順

プラグインのバージョンは `lazy-lock.json`（コミット済み）で全 PC にそろえる。
更新は月 1 回くらい、1 台の PC でまとめてやる。

## 更新する PC（月 1 回）

1. `git pull` で最新にする
2. nvim で `:Lazy update`
3. `:Lazy log` で変更点を見る（壊れそうな変更、セキュリティ修正がないか）
4. 動作確認する
   - `nvim --clean --headless -i NONE -l tests/editing-pairs.lua`
   - `nvim --clean --headless -i NONE -l tests/string-words.lua`
   - `nvim --clean --headless -i NONE -l tests/completion.lua`（補完メニュー。20 秒ほどかかる）
5. 問題なければ `lazy-lock.json` を commit して push

壊れたら `:Lazy restore` で `lazy-lock.json` の状態に戻せる（または `git checkout lazy-lock.json` のあと `:Lazy restore`）。

## ほかの PC

`git pull` したあと nvim で `:Lazy restore`。`:Lazy update` は実行しない（実行すると PC ごとにずれる）。
新しいプラグインが増えていると、起動時の自動インストールで `lazy-lock.json` が手元の古い版に書き換わる。その場合は `git checkout lazy-lock.json` のあとに `:Lazy restore` する。

## 勝手に動かさないプラグイン（spec で commit 固定）

`lazy-lock.json` は `:Lazy update` のたびに書き換わるので、壊れやすいものは各 spec に `commit = "..."` を書いて、`:Lazy update` で動かないようにしている。

| プラグイン | 場所 | 理由 |
| --- | --- | --- |
| nvim-scrollbar | `lua/plugins/ui/scrollbar.lua` | 未公開の `refactor/v2` ブランチを使っている |
| nvim-treesitter | `lua/plugins/coding/treesitter.lua` | `main` ブランチは API ごと変わる |
| codex.nvim | `lua/plugins/editor/codex.lua` | 小さな個人プラグイン |
| md-pdf.nvim | `lua/plugins/markdown/preview.lua` | 小さな個人プラグイン |
| reposcope / lib.nvim / ui.nvim | `lua/plugins/editor/reposcope.lua` | 内部モジュールを config で差し替えている |

上げたいときは、spec の `commit` を新しいコミットに書き換えて `:Lazy update`（または `:Lazy sync`）する。
固定を外して追いかけたいときは、`commit` の行を消す。

それ以外のプラグイン（メンテされているもの）は spec では固定せず、`:Lazy update` で最新を追う。セキュリティ修正を取り込むため。
