# コンフリクトをハンクごとに解消する

merge / rebase / cherry-pick でコンフリクトしたとき、VS Code のように各箇所でどちらを残すかをキー1つで選べる（git-conflict.nvim）。

## 手順

1. `Space gg` で Neogit を開き、コンフリクトしたファイルの行で `Enter` を押してファイルを開く。
2. `]x` / `[x` で次・前のコンフリクトへ移動する。
3. 各コンフリクトで、残す側をキーで選ぶ。

| キー | 残すもの |
| --- | --- |
| `co` | Current（`<<<<<<<` 側。merge では今いるブランチ） |
| `ct` | Incoming（`>>>>>>>` 側。取り込もうとしている変更） |
| `cb` | 両方（Current の下に Incoming） |
| `c0` | どちらも残さない |

4. 保存して Neogit に戻り、`s` でステージしてから続ける（rebase なら `r` → `r` で Continue など）。

細かく直したいときは、キーを使わずにそのままファイルを編集してよい。

## 補足

- キーはコンフリクトのあるファイルにだけ付く。ほかのファイルの `c` は普段どおり。
- rebase 中は Current が取り込み先（upstream）、Incoming が自分のコミットになる（Git の仕様で merge と逆）。
- コンフリクト中のファイルは、Neogit の差分画面で `s` を押しても「Conflicts must be resolved before staging」となりステージできない。先に上の手順で解消する。
