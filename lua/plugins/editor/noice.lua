return {
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    opts = {
      lsp = {
        signature = {
          auto_open = {
            enabled = false,
          },
        },
      },
      -- vim.notify は snacks.notifier（plugins/ui/snacks.lua）に任せる
      notify = {
        enabled = false,
      },
      cmdline = {
        enabled = true,
      },
      popupmenu = {
        enabled = true,
      },
      presets = {
        command_palette = true,
      },
    },
    dependencies = {
      "MunifTanjim/nui.nvim",
    },
  },
}
