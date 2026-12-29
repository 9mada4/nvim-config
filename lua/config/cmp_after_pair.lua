-- 開き括弧を打って閉じ括弧が自動で入った直後に、補完メニューを開く。
-- blink.cmp は「最後に入った文字」で開くかどうかを決めるので、autopairs が入れた閉じ括弧のほうを見て
-- 開かずに終わる。ここで、カーソルの左にある開き括弧で判断し直す。
--   ・どの言語でも: LSP などが合図の文字にしている括弧（Python の辞書["…"] の [ など）
--   ・TeX: \ref{} \cite{} \includegraphics{} などの中（スニペットで入れたときや、後から入ったときも）
local M = {}

local PAIRS = { ["("] = ")", ["["] = "]", ["{"] = "}" }
M.tex_filetypes = { "tex", "plaintex", "latex" }

local function around_cursor()
  local line = vim.api.nvim_get_current_line()
  local column = vim.api.nvim_win_get_cursor(0)[2]
  return line:sub(1, column), line:sub(column + 1)
end

local function is_inside_empty_pair(before, after)
  local closing = PAIRS[before:sub(-1)]
  return closing ~= nil and after:sub(1, 1) == closing
end

local function open_menu(typed_pair)
  local blink = require("blink.cmp")
  if vim.api.nvim_get_mode().mode ~= "i" or blink.is_menu_visible() then
    return
  end
  local before, after = around_cursor()
  if
    vim.tbl_contains(M.tex_filetypes, vim.bo.filetype)
    and require("config.cmp_tex_commands").should_complete_after_pair(before, after)
  then
    blink.show({ providers = { "tex_commands" } })
  elseif typed_pair and is_inside_empty_pair(before, after) then
    -- 合図の文字かどうかの判断まで任せられる関数は、公開 API にはない
    local ok, trigger = pcall(require, "blink.cmp.completion.trigger")
    if ok then
      trigger.show_if_on_trigger_character()
    end
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("cmp-after-pair", { clear = true })
  local last_char, typed_pair = "", false

  vim.api.nvim_create_autocmd("InsertCharPre", {
    group = group,
    desc = "開き括弧と閉じ括弧が続けて入ったかを覚える",
    callback = function()
      typed_pair = PAIRS[last_char] == vim.v.char
      last_char = vim.v.char
    end,
  })
  vim.api.nvim_create_autocmd("CursorMovedI", {
    group = group,
    desc = "空の括弧の中で補完メニューを開く",
    callback = function()
      local was_pair = typed_pair
      last_char, typed_pair = "", false
      -- 括弧を打つ前から出ていたメニューが閉じるのを待ってから調べる
      vim.schedule(function()
        open_menu(was_pair)
      end)
    end,
  })
end

return M
