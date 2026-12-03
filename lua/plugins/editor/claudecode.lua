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
      local exe = vim.fn.exepath("claude")
      if exe == "" then
        exe = "claude"
      end

      -- このリポジトリの claude/settings.json（Vim モード，jj で NORMAL へ，描画は default（全画面オフ））を読ませる．
      -- fullscreen の描画は代替画面を使い，Neovim にスクロールバックが残らないので default（全画面オフ）にする．
      -- ~/.claude/settings.json より優先され，Neovim から開いた Claude だけに効く．
      local cmd = vim.fn.shellescape(exe)
        .. " --settings "
        .. vim.fn.shellescape(require("config.claude_terminal").settings_path())

      return {
        terminal_cmd = cmd,
        -- 見ているファイルや選択範囲を Claude へ自動で知らせない．
        -- オンだと Neovim でウィンドウを移動しただけで，入力欄の先頭に [⧉ In foo.lua] や
        -- [⧉ 21 lines selected] が付く．選択範囲を渡したいときは Spc cs で送る．
        track_selection = false,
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
