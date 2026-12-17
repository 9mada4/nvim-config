-- コンフリクトしたファイルで、VS Code のように各ハンクの採用側をキー1つで選ぶ。
-- Neogit の Enter でファイルを開くとそのまま使える。キーはコンフリクトのあるバッファだけに付く。
return {
  "akinsho/git-conflict.nvim",
  event = { "BufReadPre", "BufNewFile" },
  opts = {
    -- co / ct / cb / c0 で採用、]x / [x で移動（プラグイン既定と同じキー）。
    default_mappings = true,
    disable_diagnostics = false,
  },
}
