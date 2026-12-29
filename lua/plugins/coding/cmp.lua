-- 補完メニュー（blink.cmp）。自作の候補は config/cmp_*.lua にあり、config/cmp_source.lua を土台にして動く。

return {
  {
    "saghen/blink.cmp",
    -- v2 は開発中で互換性のない変更が続いているので、安定版の 1 系を追う。
    -- リリースのタグに合わせておくと、絞り込み用のバイナリもビルドせずに自動で入る
    version = "1.*",
    dependencies = { "L3MON4D3/LuaSnip" },
    config = function()
      local blink = require("blink.cmp")
      local luasnip = require("luasnip")
      local accept = require("config.cmp_accept")
      local call_parens = require("config.cmp_call_parens")
      local menu_window = require("config.cmp_menu_window")
      local after_pair = require("config.cmp_after_pair")

      call_parens.setup()
      menu_window.setup()
      after_pair.setup()

      -- メニューは下に出し、下に入りきらないときだけ上に出す
      local function menu_direction()
        local rows_below = menu_window.rows_below()
        return rows_below < math.min(10, #blink.get_items()) and { "n" } or { "s" }
      end

      -- 一致の度合いも sortText も同じなら、短いほうを上に出す（\begin → \begin figure textwidth の順）
      local function by_length(a, b)
        if #a.label ~= #b.label then
          return #a.label < #b.label
        end
      end

      -- CmpBorderWhite の色は tokyonight.lua の on_highlights で背景に合わせて設定
      local winhighlight = "Normal:NormalFloat,FloatBorder:CmpBorderWhite,CursorLine:Visual,Search:None"

      local per_filetype = {
        markdown = { "html_tag_pairs", "path", "lsp", "string_words" },
        html = { "html_tag_pairs", "lsp", "path", "string_words" },
      }
      for _, filetype in ipairs(after_pair.tex_filetypes) do
        per_filetype[filetype] = { "tex_commands", "buffer_words", "path", "lsp" }
      end

      blink.setup({
        -- マクロの記録中と実行中は出さない（記録した打鍵どおりに再生するため）
        enabled = function()
          return vim.fn.reg_recording() == "" and vim.fn.reg_executing() == ""
        end,

        keymap = {
          preset = "none",
          ["<C-n>"] = { "select_next", "show" },
          ["<C-p>"] = { "select_prev", "show" },
          ["<Down>"] = { "select_next", "fallback" },
          ["<Up>"] = { "select_prev", "fallback" },
          -- メニューが出ているときだけ Tab / S-Tab で選択。出ていなければ snippet の移動か通常の Tab
          ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
          ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
          -- 最後の関数は、メニューが出ているときに <C-Space> 本来の動き（直前の入力の繰り返し）をさせないため
          ["<C-Space>"] = { "show", function() return true end },
          ["<C-e>"] = { "cancel", "fallback" },
          ["<CR>"] = { accept.key, "fallback" },
          ["<C-y>"] = { accept.key, "fallback" },
        },

        snippets = {
          preset = "luasnip",
          active = function(filter)
            return luasnip.locally_jumpable(filter and filter.direction or 1)
          end,
          jump = function(direction)
            luasnip.jump(direction)
          end,
        },

        completion = {
          trigger = {
            -- 開くのは文字を打ったときと C-Space / C-n / C-p だけにする
            show_on_backspace_after_accept = false,
            show_on_backspace_after_insert_enter = false,
            show_on_insert_on_trigger_character = false,
            show_on_accept_on_trigger_character = false,
            show_on_x_blocked_trigger_characters = {}, -- [ などでも config/cmp_after_pair.lua から開けるように
          },
          list = { selection = { preselect = false, auto_insert = false } },
          -- 括弧は自分で打つ（引数なし関数の () は config/cmp_call_parens.lua）
          accept = { auto_brackets = { enabled = false }, create_undo_point = false },
          menu = {
            border = "rounded",
            winhighlight = winhighlight .. ",FloatFooter:Comment",
            max_height = 200, -- 画面に入るだけ出す（ステータスラインは config/cmp_menu_window.lua が避ける）
            scrolloff = 0,
            direction_priority = menu_direction,
            draw = {
              columns = { { "label" }, { "kind" }, { "label_description" } },
              components = {
                label = {
                  text = function(ctx)
                    return ctx.label
                  end,
                },
                label_description = {
                  text = function(ctx)
                    return ctx.label_detail .. ctx.label_description
                  end,
                },
              },
            },
          },
          documentation = {
            auto_show = true,
            auto_show_delay_ms = 0,
            window = { border = "rounded", winhighlight = winhighlight },
            draw = menu_window.draw_documentation,
          },
        },

        fuzzy = {
          max_typos = 0, -- 打ち間違いを補う絞り込みはしない（関係ない候補が混ざるので）
          sorts = { "exact", "score", "sort_text", by_length, "label" },
        },

        sources = {
          default = { "lsp", "path", "string_words" },
          per_filetype = per_filetype,
          -- score_offset は、一致の度合いが同じくらいのときにどのソースを上に出すか
          providers = {
            lsp = {
              fallbacks = {},
              timeout_ms = 200, -- 返事が遅い LSP を待たずに、ほかの候補を先に出す
              score_offset = function()
                return vim.bo.filetype == "markdown" and 2 or 6
              end,
              override = { resolve = call_parens.resolve },
            },
            path = { fallbacks = {}, score_offset = 4 },
            -- 文字列（" ' `）の中だけ、バッファの文字列リテラルと識別子を出す
            string_words = { name = "文字列", module = "config.cmp_string_words" },
            html_tag_pairs = { name = "HTML タグ", module = "config.cmp_html_tag_pairs", score_offset = 100 },
            tex_commands = { name = "TeX", module = "config.cmp_tex_commands", score_offset = 100 },
            buffer_words = { name = "バッファ", module = "config.cmp_buffer_words", score_offset = 6 },
          },
        },

        cmdline = { enabled = false },
      })
    end,
  },
}
