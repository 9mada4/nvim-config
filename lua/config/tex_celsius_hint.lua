-- TeX で ℃ や \circleC などを直接書いたら、siunitx の \SI{550}{\celsius} を勧める。
-- LSP の警告と同じ vim.diagnostic (HINT) で出すので、行末の文字・左端の印・下線で見える。
-- 本文は書き換えない。
local M = {}

local ns = vim.api.nvim_create_namespace("tex_celsius_hint")
local tex_filetypes = { tex = true, plaintex = true, latex = true }

-- それだけで ℃ を表す書き方
local single_units = {
  { pattern = "℃" },
  { pattern = "\\circleC%f[%A]" },
  { pattern = "\\textcelsius%f[%A]" },
  -- 次の 3 つは単位の指定として正しく使うことがあるので、数値の直後のときだけ知らせる
  { pattern = "\\celsius%f[%A]", needs_number = true },
  { pattern = "\\degreecelsius%f[%A]", needs_number = true },
  { pattern = "\\degreeCelsius%f[%A]", needs_number = true },
}

-- 「度の記号」+「C」で ℃ を表す書き方の、度の記号の側。
-- \circ は関数の合成 (f \circ C) と区別するため、^ が付いたものだけを見る。
local degree_marks = {
  "°",
  "˚",
  "º",
  "\\textdegree%f[%A]",
  "\\degree%f[%A]",
  "%^%s*\\circ%f[%A]",
  "%^%s*{%s*\\circ%s*}",
}

-- 度の記号と C の間に挟まってよいもの (例: $^\circ$C、\degree{}C)
local gaps = { "^%s+", "^~", "^\\[,;:! ]", "^%$", "^{}" }

local celsius_letters = {
  "^C%f[%A]",
  "^{%s*C%s*}",
  "^{%s*\\rm%s+C%s*}",
  "^\\rm%s+C%f[%A]",
  "^\\mathrm%s*{%s*C%s*}",
  "^\\mathrm%s+C%f[%A]",
  "^\\text%s*{%s*C%s*}",
  "^\\textrm%s*{%s*C%s*}",
  "^\\mbox%s*{%s*C%s*}",
}

-- 数値と単位の間に挟まってよいもの (例: 550~℃、$550$℃、550\,\mathrm{...)
local separators = {
  "\\[,;:! ]$",
  "\\qquad$",
  "\\quad$",
  "\\mathrm%s*{$",
  "\\textrm%s*{$",
  "\\text%s*{$",
  "\\mbox%s*{$",
  "\\[()]$",
  "{}$",
  "{$",
  "%^$",
  "~$",
  "%$$",
  "%s+$",
  "\194\160$", -- ノーブレークスペース
  "\226\128\137$", -- 細いスペース
  "\227\128\128$", -- 全角スペース
}

-- siunitx の単位を書く引数の中にいるか
local unit_arguments = {
  "\\SI%s*%b{}%s*{[^{}]*$",
  "\\qty%s*%b{}%s*{[^{}]*$",
  "\\si%s*{[^{}]*$",
  "\\unit%s*{[^{}]*$",
  "\\SIlist%s*%b{}%s*{[^{}]*$",
  "\\qtylist%s*%b{}%s*{[^{}]*$",
  "\\SIrange%s*%b{}%s*%b{}%s*{[^{}]*$",
  "\\qtyrange%s*%b{}%s*%b{}%s*{[^{}]*$",
}

-- エスケープされていない % 以降はコメント
local function strip_comment(line)
  local from = 1
  while true do
    local at = line:find("%", from, true)
    if not at then
      return line
    end
    local backslashes = #line:sub(1, at - 1):match("\\*$")
    if backslashes % 2 == 0 then
      return line:sub(1, at - 1)
    end
    from = at + 1
  end
end

local function trim_separators(text)
  local trimmed = true
  while trimmed do
    trimmed = false
    for _, pattern in ipairs(separators) do
      local at = text:find(pattern)
      if at then
        text = text:sub(1, at - 1)
        trimmed = true
        break
      end
    end
  end
  return text
end

-- 末尾の数値を取り出す。戻り値は (その前の文字列, 数値)
local function split_number(text)
  local at = text:find("%d[%d%.,]*$")
  if not at then
    return nil
  end
  local number = text:sub(at)
  if number:find("[%.,]$") then
    return nil
  end
  -- "1,550" は桁区切り。"20,30" のような並びは最後の 30 だけを数値にする
  if number:find(",") and not number:find("^%d%d?%d?,%d%d%d%f[%D]") then
    local last = number:match("[^,]*$")
    at = at + #number - #last
    number = last
  end
  local head = text:sub(1, at - 1)
  -- 10^3 や x_1 の添字は温度の数値ではない
  if head:find("[%^_]{?$") then
    return nil
  end
  return head, number
end

-- 単位の直前にある数値。戻り値は (開始位置 (0 始まりのバイト), \SI に入れる文字列)
local function number_before(prefix)
  local head, number = split_number(trim_separators(prefix))
  if not head then
    return nil
  end

  -- 符号。"20-30℃" の - は範囲の区切りなので含めない
  for _, sign in ipairs({ "-", "+", "−" }) do
    if head:sub(-#sign) == sign then
      local before = head:sub(1, -#sign - 1)
      if not before:find("[%d%-}%)]$") then
        head = before
        number = (sign == "−" and "-" or sign) .. number
      end
      break
    end
  end

  -- 550 ± 5 のような誤差付き
  local rest = trim_separators(head)
  for _, mark in ipairs({ "±", "\\pm" }) do
    if rest:sub(-#mark) == mark then
      local value_head, value = split_number(trim_separators(rest:sub(1, -#mark - 1)))
      if value_head then
        head = value_head
        number = value .. " \\pm " .. number
      end
      break
    end
  end

  return #head, number
end

local function in_unit_argument(prefix)
  local text = prefix:gsub("%b[]", "")
  for _, pattern in ipairs(unit_arguments) do
    if text:find(pattern) then
      return true
    end
  end
  return false
end

-- 度の記号の後ろが C なら、C の終わりの位置を返す
local function celsius_end(code, from)
  local rest = code:sub(from)
  local skipped = 0
  local moved = true
  while moved do
    moved = false
    for _, pattern in ipairs(gaps) do
      local _, last = rest:find(pattern)
      if last then
        rest = rest:sub(last + 1)
        skipped = skipped + last
        moved = true
        break
      end
    end
  end
  for _, pattern in ipairs(celsius_letters) do
    local _, last = rest:find(pattern)
    if last then
      return from + skipped + last - 1
    end
  end
  return nil
end

local function find_units(code)
  local units = {}
  for _, unit in ipairs(single_units) do
    local from = 1
    while true do
      local first, last = code:find(unit.pattern, from)
      if not first then
        break
      end
      units[#units + 1] = { first = first, last = last, needs_number = unit.needs_number }
      from = last + 1
    end
  end
  for _, mark in ipairs(degree_marks) do
    local from = 1
    while true do
      local first, last = code:find(mark, from)
      if not first then
        break
      end
      local unit_last = celsius_end(code, last + 1)
      if unit_last then
        units[#units + 1] = { first = first, last = unit_last }
      end
      from = last + 1
    end
  end
  return units
end

-- 1 行分の指摘を返す。col / end_col は 0 始まりのバイト位置
function M.check_line(line)
  local code = strip_comment(line)
  -- ほとんどの行はここで終わる
  if not (code:find("\\", 1, true) or code:find("℃", 1, true) or code:find("°", 1, true)
    or code:find("˚", 1, true) or code:find("º", 1, true)) then
    return {}
  end

  local found = {}
  for _, unit in ipairs(find_units(code)) do
    local prefix = code:sub(1, unit.first - 1)
    local col, message = unit.first - 1, nil
    if in_unit_argument(prefix) then
      if not unit.needs_number then
        message = "siunitx の単位は \\celsius と書きます"
      end
    else
      local start, number = number_before(prefix)
      if start then
        col = start
        message = "siunitx なら \\SI{" .. number .. "}{\\celsius} にすると表記が揃います"
      elseif not unit.needs_number then
        message = "siunitx なら \\si{\\celsius} にすると表記が揃います"
      end
    end
    if message then
      found[#found + 1] = { col = col, end_col = unit.last, message = message }
    end
  end
  table.sort(found, function(a, b)
    return a.col < b.col
  end)
  return found
end

local function refresh(buf)
  local diagnostics = {}
  for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    for _, item in ipairs(M.check_line(line)) do
      diagnostics[#diagnostics + 1] = {
        lnum = row - 1,
        col = item.col,
        end_col = item.end_col,
        severity = vim.diagnostic.severity.HINT,
        source = "siunitx",
        message = item.message,
      }
    end
  end
  vim.diagnostic.set(ns, buf, diagnostics)
end

function M.setup()
  local filetype_group = vim.api.nvim_create_augroup("tex-celsius-hint", { clear = true })
  local watch_group = vim.api.nvim_create_augroup("tex-celsius-hint-watch", { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    group = filetype_group,
    callback = function(args)
      vim.api.nvim_clear_autocmds({ group = watch_group, buffer = args.buf })
      if not tex_filetypes[args.match] then
        vim.diagnostic.reset(ns, args.buf)
        return
      end
      -- 挿入中は表示を変えず、抜けたときに更新する (diagnostics の設定に合わせる)
      vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave", "BufEnter" }, {
        group = watch_group,
        buffer = args.buf,
        callback = function()
          refresh(args.buf)
        end,
      })
      refresh(args.buf)
    end,
  })
end

return M
