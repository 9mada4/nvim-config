-- 補完メニューの枠の下辺に操作のヒント（C-n/C-p など）を出す。
-- nvim-cmp には footer の設定がないので、メニューを開く・更新するたびに付け直す。
local M = {}

-- 幅に収まる最初のものを使う（メニューが細いときは短い版にする）
M.hints = {
  " Tab/C-n ↓  S-Tab/C-p ↑  CR 確定  C-e 閉じる ",
  " Tab/C-n ↓  S-Tab/C-p ↑  CR 確定 ",
  " Tab/C-n ↓  S-Tab/C-p ↑ ",
  " Tab ↓  S-Tab ↑  CR 確定 ",
  " Tab ↓  S-Tab ↑ ",
  " Tab/C-n ",
}

function M.pick(width)
  for _, hint in ipairs(M.hints) do
    if vim.fn.strdisplaywidth(hint) <= width then
      return hint
    end
  end
end

function M.apply(win)
  if not (win and vim.api.nvim_win_is_valid(win)) then
    return
  end
  local config = vim.api.nvim_win_get_config(win)
  if not config.border or config.border == "none" then
    return
  end
  local hint = M.pick(vim.api.nvim_win_get_width(win))
  if hint then
    pcall(vim.api.nvim_win_set_config, win, { footer = hint, footer_pos = "center" })
  end
end

function M.setup()
  local entries_view = require("cmp.view.custom_entries_view")
  if entries_view._footer_hint_patched then
    return
  end
  entries_view._footer_hint_patched = true

  local open = entries_view.open
  entries_view.open = function(self, ...)
    local result = open(self, ...)
    M.apply(self.entries_win and self.entries_win.win)
    return result
  end
end

return M
