-- カーソルの後ろに文字があるときに " を打つと、開き " はカーソル位置に、閉じ " は
-- 包む範囲の末尾（基本は行末）に入れる。続けて " を打つと "" / """ と両側が増える。
--   x = |hello        → " → x = "|hello"   → "" → x = ""|hello""  → """ → x = """|hello"""
--   print(|hello)     → " → print("|hello")       （対応の取れない閉じ括弧の手前まで）
--   foo(|a, b)        → " → foo("a, b")
--   d = {|key: 1}     → " → d = {"key: 1"}
-- nvim-autopairs の " キー処理の前に割り込んで使う（plugins/editor/autopairs.lua）。
local M = {}

local MAX_QUOTES = 3
local OPENERS = { ["("] = true, ["["] = true, ["{"] = true }
local CLOSERS = { [")"] = true, ["]"] = true, ["}"] = true }

local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, false, true)
end

local function cursor()
  local pos = vim.api.nvim_win_get_cursor(0)
  return pos[1], pos[2]
end

---直前にこのモジュールが包んだ直後で、まだ何も触っていなければその状態を返す。
local function current_state(bufnr, row, col)
  local state = vim.b[bufnr].quote_wrap_state
  if
    type(state) == "table"
    and state.row == row
    and state.col == col
    and state.tick == vim.api.nvim_buf_get_changedtick(bufnr)
  then
    return state
  end
end

local function set_state(bufnr, state)
  if state then
    state.tick = vim.api.nvim_buf_get_changedtick(bufnr)
  end
  vim.b[bufnr].quote_wrap_state = state
end

---カーソル後ろのテキストのうち、閉じ " の手前までの長さ（バイト）。包めないなら nil。
---@param after string
---@return integer|nil
function M.wrap_length(after)
  local depth = 0
  local stop = #after
  for i = 1, #after do
    local char = after:sub(i, i)
    if OPENERS[char] then
      depth = depth + 1
    elseif CLOSERS[char] then
      if depth == 0 then
        stop = i - 1
        break
      end
      depth = depth - 1
    elseif char == '"' then
      stop = i - 1
      break
    end
  end

  local text = after:sub(1, stop):gsub("[%s,;:]+$", "")
  if text == "" then
    return nil
  end
  return #text
end

local function inside_string(before)
  local unescaped = before:gsub("\\.", "")
  local _, count = unescaped:gsub('"', "")
  return count % 2 == 1
end

local function allowed_after_word(bufnr, before)
  if not before:match("[%w_]$") then
    return true
  end
  -- Python の f"..." / r"..." / b"..." などの接頭辞だけは単語の直後でも包む
  if vim.bo[bufnr].filetype == "python" then
    local word = before:match("[%w_]+$")
    return word:match("^[fFrRbBuU][fFrRbB]?$") ~= nil
  end
  return false
end

---新しく包み始めてよいか。
---@return boolean
function M.can_start(bufnr, line, col)
  local before = line:sub(1, col)
  local next_char = line:sub(col + 1, col + 1)
  if next_char == "" or next_char:match('[%s"%)%]},;:]') then
    return false
  end
  if not allowed_after_word(bufnr, before) or inside_string(before) then
    return false
  end
  return M.wrap_length(line:sub(col + 1)) ~= nil
end

---" キー。包む場合はキー列を返し、そうでなければ nil（autopairs に任せる）。
function M.on_quote(bufnr)
  local row, col = cursor()
  local state = current_state(bufnr, row, col)
  if state then
    if state.count >= MAX_QUOTES then
      set_state(bufnr, nil)
      return '"'
    end
    return termcodes("<Cmd>lua require('config.quote_wrap').apply()<CR>")
  end
  if M.can_start(bufnr, vim.api.nvim_get_current_line(), col) then
    return termcodes("<Cmd>lua require('config.quote_wrap').apply()<CR>")
  end
end

function M.apply()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = cursor()
  local state = current_state(bufnr, row, col)
  local close, count
  if state then
    close, count = state.close, state.count
  else
    local length = M.wrap_length(vim.api.nvim_get_current_line():sub(col + 1))
    if not length then
      vim.api.nvim_put({ '"' }, "c", false, true)
      return
    end
    close, count = col + length, 0
  end

  -- 閉じ側（後ろ）から入れれば開き側の位置はずれない
  vim.api.nvim_buf_set_text(bufnr, row - 1, close, row - 1, close, { '"' })
  vim.api.nvim_buf_set_text(bufnr, row - 1, col, row - 1, col, { '"' })
  vim.api.nvim_win_set_cursor(0, { row, col + 1 })
  set_state(bufnr, { row = row, col = col + 1, close = close + 1, count = count + 1 })
end

---<BS>。包んだ直後なら開き・閉じの " を 1 つずつ消す。
function M.on_backspace(bufnr)
  local row, col = cursor()
  if current_state(bufnr, row, col) then
    return termcodes("<Cmd>lua require('config.quote_wrap').unwrap()<CR>")
  end
end

function M.unwrap()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = cursor()
  local state = current_state(bufnr, row, col)
  if not state then
    return
  end
  vim.api.nvim_buf_set_text(bufnr, row - 1, state.close, row - 1, state.close + 1, { "" })
  vim.api.nvim_buf_set_text(bufnr, row - 1, col - 1, row - 1, col, { "" })
  vim.api.nvim_win_set_cursor(0, { row, col - 1 })
  if state.count > 1 then
    set_state(bufnr, { row = row, col = col - 1, close = state.close - 1, count = state.count - 1 })
  else
    set_state(bufnr, nil)
  end
end

return M
