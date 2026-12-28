-- 開いているファイル全体から ^M（CR，\r）を取り除く（Spc cm）。
--
-- ^M が見えるのは，改行コードが混ざったファイルを Neovim が fileformat=unix で読んだとき。
-- Excel の CSV は行末が CRLF，セルの中の改行（Alt+Enter）が LF なので，混ざった状態になる。
--
--   行末の ^M   : 消す
--   行の途中の ^M : 改行に置き換える（改行が CR だけの CSV は全体が 1 行に見える。消すと行がつながるため）
--
-- 全部の行が CRLF のファイル（fileformat=dos）は ^M が見えない。何も変えずに通知だけする。
-- 保存はしない。書き換えは 1 回の undo で戻せる。
local M = {}

local function say(message, level)
  vim.notify("remove_cr: " .. message, level or vim.log.levels.INFO)
end

---今のバッファから ^M を取り除く。
---@return integer removed 行末から消した行数
---@return integer split 改行に置き換えた数
function M.remove()
  if not vim.bo.modifiable then
    say("このバッファは書き換えできません", vim.log.levels.WARN)
    return 0, 0
  end

  local removed, split = 0, 0
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local body, trailing = line:gsub("\r+$", "")
    removed = removed + trailing
    split = split + select(2, body:gsub("\r", ""))
  end

  if removed + split == 0 then
    if vim.bo.fileformat == "dos" then
      say("^M はありません（改行コードは CRLF。LF にするなら :set ff=unix）")
    else
      say("^M はありません")
    end
    return 0, 0
  end

  local view = vim.fn.winsaveview()
  if removed > 0 then
    vim.cmd([[silent keepjumps keeppatterns %s/\r\+$//e]])
  end
  if split > 0 then
    -- 置き換え先の \r は「改行」の意味（:help sub-replace-special）
    vim.cmd([[silent keepjumps keeppatterns %s/\r/\r/]] .. (vim.o.gdefault and "e" or "ge"))
  end
  vim.fn.winrestview(view)

  local parts = {}
  if removed > 0 then
    parts[#parts + 1] = ("%d 行の行末の ^M を消しました"):format(removed)
  end
  if split > 0 then
    parts[#parts + 1] = ("行の途中の ^M %d 個を改行にしました"):format(split)
  end
  say(table.concat(parts, "，"))
  return removed, split
end

return M
