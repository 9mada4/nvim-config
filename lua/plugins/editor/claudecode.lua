return {
  {
    "coder/claudecode.nvim",
    dependencies = {
      "folke/snacks.nvim",
    },
    cmd = {
      "ClaudeCode",
      "ClaudeCodeFocus",
      "ClaudeCodeSend",
      "ClaudeCodeAdd",
      "ClaudeCodeTreeAdd",
      "ClaudeCodeDiffAccept",
      "ClaudeCodeDiffDeny",
    },
    keys = {
      { "<leader>cc", "<cmd>ClaudeCode<CR>", desc = "Claude: Toggle" },
      { "<leader>cf", "<cmd>ClaudeCodeFocus<CR>", desc = "Claude: Focus" },
      { "<leader>cs", "<cmd>ClaudeCodeSend<CR>", mode = "v", desc = "Claude: Send selection" },
      { "<leader>ca", "<cmd>ClaudeCodeDiffAccept<CR>", desc = "Claude: Accept diff" },
      { "<leader>cd", "<cmd>ClaudeCodeDiffDeny<CR>", desc = "Claude: Deny diff" },
    },
    init = function()
      require("config.claude_terminal").setup()
    end,
    opts = function()
      local cmd = vim.fn.exepath("claude")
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
      }
    end,
  },
}
