return {
  {
    "ishiooon/codex.nvim",
    -- 小さな個人プラグインなので、:Lazy update で勝手に動かさない（上げるときはこのコミットを手で更新する）
    commit = "35e1f0ca76887a8e675dd4e329578a67f8f07273",
    dependencies = {
      "folke/snacks.nvim",
    },
    cmd = {
      "Codex",
      "CodexFocus",
      "CodexSend",
      "CodexTreeAdd",
    },
    keys = {
      { "<leader>xc", "<cmd>Codex<CR>", desc = "Codex: Toggle" },
      { "<leader>xf", "<cmd>CodexFocus<CR>", desc = "Codex: Focus" },
      { "<leader>xs", "<cmd>CodexSend<CR>", mode = "v", desc = "Codex: Send selection" },
    },
    opts = function()
      local cmd = vim.fn.exepath("codex")
      if cmd == "" and vim.fn.filereadable("/Applications/Codex.app/Contents/Resources/codex") == 1 then
        cmd = "/Applications/Codex.app/Contents/Resources/codex"
      end
      if cmd == "" then
        cmd = nil
      end

      return {
        terminal_cmd = cmd,
        terminal = {
          provider = "snacks",
          snacks_win_opts = {
            position = "bottom",
            height = 0.5,
          },
        },
        status_indicator = {
          enabled = false,
        },
      }
    end,
  },
}
