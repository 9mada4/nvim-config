return {
  {
    "windwp/nvim-autopairs",
    event = "InsertEnter",
    config = function()
      local autopairs = require("nvim-autopairs")
      local quote_wrap = require("config.quote_wrap")
      local call_parens = require("config.cmp_call_parens")

      -- <BS> は下で自前に割り当てる（README にある map_bs = false + autopairs_bs() の使い方）
      autopairs.setup({ map_bs = false })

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

      -- autopairs の公開 API（Rule の with_pair / replace_endpair / set_end_pair_length）だけで割り込む。
      --   decide(opts) が true … このキーでは custom_end() を閉じ側として入れ、カーソルは戻さない
      --                 false … ペアにしない / nil … 通常どおり
      local function hook(start_pairs, decide, custom_end)
        for _, start_pair in ipairs(start_pairs) do
          for _, rule in ipairs(autopairs.get_rules(start_pair)) do
            if not rule.is_regex then
              local end_pair, end_pair_length = rule.end_pair, rule.end_pair_length
              local active = {}
              rule:with_pair(function(opts)
                local result = decide(opts)
                active[opts.bufnr] = result == true or nil
                return result
              end, 1)
              rule:replace_endpair(function(opts)
                if active[opts.bufnr] then
                  active[opts.bufnr] = nil
                  rule:set_end_pair_length(0)
                  return custom_end(opts)
                end
                rule:set_end_pair_length(end_pair_length)
                return end_pair
              end)
            end
          end
        end
      end

      -- 後ろに文字があるときの " ` は閉じ側を行末側に入れる（config/quote_wrap.lua）
      hook({ '"', '"""', "`", "```" }, function(opts)
        return quote_wrap.plan(opts.bufnr, opts.char)
      end, quote_wrap.after_keys)

      -- 引数なし関数を補完した直後の ( は () を入れてカーソルを外に置く（config/cmp_call_parens.lua）
      hook({ "(" }, function(opts)
        return call_parens.consume(opts.bufnr) or nil
      end, function()
        return ")"
      end)

      -- 「 『 は autopairs のルールにないので自前で割り当てる
      for char in pairs(quote_wrap.specs) do
        if #char > 1 then
          vim.keymap.set("i", char, function()
            return quote_wrap.map_char(char)
          end, { expr = true, replace_keycodes = false, desc = "後ろの文字を " .. char .. " で包む" })
        end
      end

      vim.keymap.set("i", "<BS>", function()
        return quote_wrap.on_backspace(vim.api.nvim_get_current_buf()) or autopairs.autopairs_bs()
      end, { expr = true, replace_keycodes = false, desc = "autopairs delete" })
    end,
  },
}
