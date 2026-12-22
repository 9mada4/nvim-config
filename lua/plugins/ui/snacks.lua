-- 通知（vim.notify）は snacks.notifier が表示する。
-- snacks.nvim は codex / claudecode の依存でもあるが、notifier は起動時から使うので lazy にしない。
return {
  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    opts = {
      notifier = {
        enabled = true,
        timeout = 3000,
      },
    },
  },
}
