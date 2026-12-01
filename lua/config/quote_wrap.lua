-- カーソルの後ろに文字があるときに " ` 「 『 を打つと、開きはカーソル位置に、閉じは
-- 包む範囲の末尾（基本は行末）に入れる。" と ` は続けて打つと "" / """ のように両側が増える。
--   x = |hello        → " → x = "|hello"   → "" → x = ""|hello""  → """ → x = """|hello"""
--   print(|hello)     → " → print("|hello")       （対応の取れない閉じ括弧の手前まで）
--   foo(|a, b)        → " → foo("a, b")
--   彼は|こんにちはと言った。 → 「 → 彼は「|こんにちはと言った」。
-- " と ` は nvim-autopairs のルール（with_pair / replace_endpair）から、
-- 「 『 は自前の挿入モードマップから呼ぶ（plugins/editor/autopairs.lua）。
local M = {}

---@class QuoteWrapSpec
---@field close string 閉じ側の文字
---@field max integer 続けて打って増やせる最大数
---@field symmetric boolean 開きと閉じが同じ文字か
M.specs = {
  ['"'] = { close = '"', max = 3, symmetric = true },
  ["`"] = { close = "`", max = 3, symmetric = true },
  ["「"] = { close = "」", max = 1, symmetric = false },
  ["『"] = { close = "』", max = 1, symmetric = false },
}

local OPENERS = {
  ["("] = true, ["["] = true, ["{"] = true,
  ["（"] = true, ["［"] = true, ["｛"] = true, ["「"] = true, ["『"] = true, ["【"] = true, ["〔"] = true,
}
local CLOSERS = {
  [")"] = true, ["]"] = true, ["}"] = true,
  ["）"] = true, ["］"] = true, ["｝"] = true, ["」"] = true, ["』"] = true, ["】"] = true, ["〕"] = true,
}
-- 包む範囲の末尾から外す文字（"hello", や 「晴れ」。 のように外側に残す）
local TRAILING = {
  [" "] = true, ["\t"] = true, ["　"] = true,
  [","] = true, [";"] = true, [":"] = true,
  ["、"] = true, ["。"] = true, ["，"] = true, ["．"] = true,
}
-- 包まない（すぐ後ろがこれなら普通に入力する）
local NO_START = {
  [","] = true, [";"] = true, [":"] = true, ["、"] = true, ["。"] = true, ["，"] = true, ["．"] = true,
}
-- 途中にあったらそこで止める ASCII の引用符
local STOP_QUOTES = { ['"'] = true, ["`"] = true }

local UTF8_CHAR = "()([%z\1-\127\194-\244][\128-\191]*)"

local pending = {}

local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, false, true)
end

local function cursor()
  local pos = vim.api.nvim_win_get_cursor(0)
  return pos[1], pos[2]
end

local function chars(text)
  local list = {}
  for position, char in text:gmatch(UTF8_CHAR) do
    list[#list + 1] = { position, char }
  end
  return list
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

---カーソル後ろのテキストのうち、閉じ側を入れる位置までの長さ（バイト）。包めないなら nil。
---@param after string
---@return integer|nil
function M.wrap_length(after)
  local depth = 0
  local stop = #after
  for _, item in ipairs(chars(after)) do
    local position, char = item[1], item[2]
    if OPENERS[char] then
      depth = depth + 1
    elseif CLOSERS[char] then
      if depth == 0 then
        stop = position - 1
        break
      end
      depth = depth - 1
    elseif STOP_QUOTES[char] then
      stop = position - 1
      break
    end
  end

  local list = chars(after:sub(1, stop))
  while #list > 0 and TRAILING[list[#list][2]] do
    stop = list[#list][1] - 1
    list[#list] = nil
  end
  if stop <= 0 then
    return nil
  end
  return stop
end

local function inside_quote(before, char)
  local unescaped = before:gsub("\\.", "")
  local _, count = unescaped:gsub(vim.pesc(char), "")
  return count % 2 == 1
end

local function allowed_after_word(bufnr, before, char)
  if not before:match("[%w_]$") then
    return true
  end
  -- Python の f"..." / r"..." / b"..." などの接頭辞だけは単語の直後でも包む
  if char == '"' and vim.bo[bufnr].filetype == "python" then
    local word = before:match("[%w_]+$")
    return word:match("^[fFrRbBuU][fFrRbB]?$") ~= nil
  end
  return false
end

---新しく包み始めてよいか。
---@return boolean
function M.can_start(bufnr, line, col, char)
  local spec = M.specs[char]
  if not spec then
    return false
  end
  local before = line:sub(1, col)
  local next_char = line:sub(col + 1):match("^[%z\1-\127\194-\244][\128-\191]*") or ""
  if
    next_char == ""
    or next_char:match("^%s")
    or next_char == "　"
    or next_char == char
    or next_char == spec.close
    or CLOSERS[next_char]
    or NO_START[next_char]
  then
    return false
  end
  if spec.symmetric and (not allowed_after_word(bufnr, before, char) or inside_quote(before, char)) then
    return false
  end
  return M.wrap_length(line:sub(col + 1)) ~= nil
end

---char を打つ直前に呼ぶ。包むなら true（予定を覚える）、続けて打てる上限なら false、
---関係なければ nil を返す（autopairs の with_pair の条件としてそのまま使える）。
---@return boolean|nil
function M.plan(bufnr, char)
  pending[bufnr] = nil
  local spec = M.specs[char]
  if not spec then
    return nil
  end
  local row, col = cursor()
  local state = current_state(bufnr, row, col)
  local close, count
  if state and state.char == char then
    if state.count >= spec.max then
      set_state(bufnr, nil)
      return false
    end
    close, count = state.close, state.count
  elseif M.can_start(bufnr, vim.api.nvim_get_current_line(), col, char) then
    close, count = col + M.wrap_length(vim.api.nvim_get_current_line():sub(col + 1)), 0
  else
    return nil
  end
  pending[bufnr] = { row = row, col = col, close = close, count = count, char = char }
  return true
end

---plan が true だったとき、開き側の文字の後ろに続けるキー（閉じ側を入れる）。
function M.after_keys()
  return termcodes("<Cmd>lua require('config.quote_wrap').apply()<CR>")
end

function M.has_plan(bufnr)
  return pending[bufnr] ~= nil
end

---開き側が入力された直後に呼ばれ、閉じ側を入れる。
function M.apply()
  local bufnr = vim.api.nvim_get_current_buf()
  local plan = pending[bufnr]
  pending[bufnr] = nil
  local row, col = cursor()
  if not plan or plan.row ~= row or plan.col + #plan.char ~= col then
    return
  end
  local spec = M.specs[plan.char]
  local close = plan.close + #plan.char -- 開き側を入れた分だけ後ろにずれる
  vim.api.nvim_buf_set_text(bufnr, row - 1, close, row - 1, close, { spec.close })
  vim.api.nvim_win_set_cursor(0, { row, col })
  set_state(bufnr, { row = row, col = col, close = close, count = plan.count + 1, char = plan.char })
end

---「 『 用の挿入モードマップ（expr）。
function M.map_char(char)
  local bufnr = vim.api.nvim_get_current_buf()
  if M.plan(bufnr, char) then
    return char .. M.after_keys()
  end
  return char
end

---<BS>。包んだ直後なら開き・閉じを 1 つずつ消すキーを返す。そうでなければ nil。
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
  local spec = M.specs[state.char]
  local open_length, close_length = #state.char, #spec.close
  vim.api.nvim_buf_set_text(bufnr, row - 1, state.close, row - 1, state.close + close_length, { "" })
  vim.api.nvim_buf_set_text(bufnr, row - 1, col - open_length, row - 1, col, { "" })
  vim.api.nvim_win_set_cursor(0, { row, col - open_length })
  if state.count > 1 then
    set_state(bufnr, {
      row = row,
      col = col - open_length,
      close = state.close - open_length,
      count = state.count - 1,
      char = state.char,
    })
  else
    set_state(bufnr, nil)
  end
end

return M
