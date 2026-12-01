return {
  {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    config = function()
      local autopairs = require("nvim-autopairs")
      local quote_wrap = require("config.quote_wrap")
      local call_parens = require("config.cmp_call_parens")

      -- autopairs のキー処理に割り込む（setup 前に差し替えるとバッファの <BS> にも効く）
      local autopairs_map = autopairs.autopairs_map
      autopairs.autopairs_map = function(bufnr, char)
        local keys
        if char == '"' then
          keys = quote_wrap.on_quote(bufnr)
        elseif char == "(" then
          keys = call_parens.on_paren(bufnr)
        end
        return keys or autopairs_map(bufnr, char)
      end
      local autopairs_bs = autopairs.autopairs_bs
      autopairs.autopairs_bs = function(bufnr)
        return quote_wrap.on_backspace(bufnr or vim.api.nvim_get_current_buf()) or autopairs_bs(bufnr)
      end

      autopairs.setup()

      autopairs.get_rule("{"):with_pair(function(opts)
        local filetype = vim.bo[opts.bufnr].filetype
        if filetype ~= "tex" and filetype ~= "plaintex" and filetype ~= "latex" then
          return nil
        end

        -- TeX arguments need a closing brace even before text, punctuation or math.
        -- An escaped brace (\{) is a literal rather than an argument delimiter.
        local before = opts.line:sub(1, opts.col - 1)
        local backslashes = before:match("(\\+)$") or ""
        return #backslashes % 2 == 0
      end, 1)
    end,
  },
}
