return {
  {
    "petertriho/nvim-scrollbar",
    -- v2 が main に入るまで refactor/v2 のこのコミットに固定する（入ったら commit を外して main を追う）
    branch = "refactor/v2",
    commit = "577c488dc6f30cd0e2faa5eebe6e19f7d343181e",
    event = { "BufReadPost", "BufNewFile" },
    config = function()
      local providers = require("scrollbar.providers")

      local function cursorword_marks(bufnr)
        if bufnr ~= vim.api.nvim_get_current_buf() or vim.bo[bufnr].buftype ~= "" or vim.fn.mode() ~= "n" then
          return {}
        end

        if vim.api.nvim_buf_line_count(bufnr) > 10000 then
          return {}
        end

        local word = vim.fn.expand("<cword>")
        if word == nil or word == "" or #word < 2 then
          return {}
        end

        local pattern = "\\V\\<" .. vim.fn.escape(word, "\\") .. "\\>"
        local ok, re = pcall(vim.regex, pattern)
        if not ok then
          return {}
        end
        local marks = {}

        -- 行を Vimscript の match() に渡すと、NUL を含む行 (PDF などのバイナリ) が
        -- Blob 扱いになって E976 になるため、バッファの行を直接マッチさせる。
        for index = 0, vim.api.nvim_buf_line_count(bufnr) - 1 do
          if re:match_line(bufnr, index) then
            marks[#marks + 1] = {
              line = index,
              text = "•",
              type = "Misc",
            }
          end
        end

        return marks
      end

      providers.register({
        name = "cursorword",
        refresh_owner = { buffer = "manager" },
        setup = function(context)
          vim.api.nvim_create_autocmd({ "CursorMoved", "WinEnter", "InsertEnter", "ModeChanged" }, {
            group = context.create_augroup("cursorword"),
            callback = function()
              local bufnr = vim.api.nvim_get_current_buf()
              context.set_marks(bufnr, cursorword_marks(bufnr))
            end,
          })
        end,
        refresh = cursorword_marks,
      })

      require("scrollbar").setup({
        set_highlights = true,
        exclude = {
          buftypes = { "terminal" },
          filetypes = {
            "NvimTree",
            "TelescopePrompt",
            "blink-cmp-documentation",
            "blink-cmp-menu",
            "dropbar_menu",
            "dropbar_menu_fzf",
            "lazy",
            "mason",
            "noice",
            "prompt",
            "reposcope",
          },
        },
        marks = {
          Cursor = {
            text = "•",
            highlight = "ScrollMarkCursor",
          },
          Search = {
            highlight = "ScrollMarkSearch",
          },
          Error = {
            highlight = "ScrollMarkError",
          },
          Warn = {
            highlight = "ScrollMarkWarn",
          },
          Info = {
            highlight = "ScrollMarkInfo",
          },
          Hint = {
            highlight = "ScrollMarkHint",
          },
          Misc = {
            text = { "•", "•" },
            highlight = "ScrollMarkMisc",
          },
          GitAdd = {
            highlight = "ScrollMarkGitAdd",
          },
          GitChange = {
            highlight = "ScrollMarkGitChange",
          },
          GitDelete = {
            highlight = "ScrollMarkGitDelete",
          },
        },
        providers = {
          cursor = true,
          diagnostic = true,
          gitsigns = true,
          search = false,
          marks = false,
          ale = false,
        },
        scrollbar = {
          show = true,
          visibility = "active",
          unit = "screenline",
          max_lines = false,
          hide_if_all_visible = false,
          hide_on_cursor = false,
          mouse = false,
          throttle_ms = 80,
          layout = {
            columns = { { "thumb", "marks" } },
          },
          thumb = {
            text = " ",
            blend = 45,
            highlight = "ScrollMarkThumb",
            hide_if_all_visible = true,
          },
        },
      })
    end,
  },
}
