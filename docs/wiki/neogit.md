# Neogit で変更をすぐ push する

`Space gg` で Neogit を開くと、カーソルが最初から **Unstaged changes** の見出しに乗る（`lua/config/neogit.lua` の `focus_initial_section`）。次の流れで、開いてすぐ push まで進める。

1. `Space gg` で開く（カーソルは `Unstaged changes` の見出し）
2. `s` で変更をまとめてステージ（見出しの上で押すと、そのセクション全体が対象）
3. `c` → `g` でコミットメッセージを自動生成して編集画面へ
4. `:wq` でコミット
5. `P` → `p` で push

## 補足

- Unstaged changes が無いときは **Untracked files** の見出しに乗る。どちらも無いときは Neogit の元の位置のまま。
- カーソルを動かすのは開いた直後の最初の更新だけ。開いたあとの更新（`Ctrl-r` や自動更新）ではカーソルに触らない。
- 1 ファイルだけステージしたいときは、`j` でそのファイルの行へ動いてから `s`。
