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
        terminal = {
          provider = "snacks",
          -- ウィンドウを移動して戻ったとき，入力欄（端末モード）へ勝手に入らない．
          -- 入るとカーソルが Claude の入力欄へ移り，チャットで見ていた位置が失われたように見える．
          -- 開いた直後の INSERT は claude_terminal.lua（TermOpen）で行う．
          auto_insert = false,
          snacks_win_opts = {
            position = "bottom",
            height = 0.5,
          },
        },
      }
    end,
    config = function(_, opts)
      require("claudecode").setup(opts)

      -- 見ているファイルや選択範囲を Claude へ自動で知らせない．
      -- 知らせると，Neovim でウィンドウを移動しただけで入力欄の先頭に [⧉ In foo.lua] や
      -- [⧉ 21 lines selected] が付き，入力が折り返してレイアウトが崩れる．
      -- track_selection = false にすると Spc cs（選択範囲を送る）まで使えなくなるので，
      -- 選択範囲の追跡は残し，Claude への通知（selection_changed）だけを止める．
      require("claudecode.selection").send_selection_update = function() end
    end,
  },
}
