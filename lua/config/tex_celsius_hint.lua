-- TeX で ℃ や °C などを直接書いたら、siunitx の \SI{550}{\celsius} を勧める。
-- LSP の警告と同じ vim.diagnostic (HINT) で出すので、行末の文字・左端の印・下線で見える。
-- 本文は自動では書き換えず、ヒントの上で Enter (ノーマルモード) を押したときだけ勧める書き方に直す。
local M = {}

local ns = vim.api.nvim_create_namespace("tex_celsius_hint")
local tex_filetypes = { tex = true, plaintex = true, latex = true }

-- それだけで ℃ を表す書き方
local single_units = {
  { pattern = "℃" },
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
    local col, message, replacement = unit.first - 1, nil, nil
    if in_unit_argument(prefix) then
      if not unit.needs_number then
        message = "siunitx の単位は \\celsius と書きます"
        replacement = "\\celsius"
      end
    else
      local start, number = number_before(prefix)
      if start then
        col = start
        replacement = "\\SI{" .. number .. "}{\\celsius}"
        message = "siunitx なら " .. replacement .. " にすると表記が揃います"
      elseif not unit.needs_number then
        replacement = "\\si{\\celsius}"
        message = "siunitx なら " .. replacement .. " にすると表記が揃います"
      end
    end
    if message then
      found[#found + 1] = { col = col, end_col = unit.last, message = message, replacement = replacement }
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
        message = item.message .. " (Enter で適用)",
        user_data = { replacement = item.replacement },
      }
    end
  end
  vim.diagnostic.set(ns, buf, diagnostics)
end

local function apply(buf, row, item)
  vim.api.nvim_buf_set_text(buf, row, item.col, row, item.end_col, { item.replacement })
  refresh(buf)
end

-- 後ろの桁から置き換えると、前の桁がずれない
local function apply_all(buf, row, items)
  for index = #items, 1, -1 do
    local item = items[index]
    vim.api.nvim_buf_set_text(buf, row, item.col, row, item.end_col, { item.replacement })
  end
  refresh(buf)
end

local dialog = nil

local function close_dialog()
  if not dialog then
    return
  end
  local current = dialog
  dialog = nil
  if vim.api.nvim_win_is_valid(current.win) then
    vim.api.nvim_win_close(current.win, true)
  end
  if vim.api.nvim_win_is_valid(current.source_win) then
    vim.api.nvim_set_current_win(current.source_win)
  end
end

-- 小さなフローティングウィンドウを開く。keys は { キー = 関数 }
local function open_dialog(lines, title, footer, keys)
  close_dialog()
  local float_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[float_buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(float_buf, 0, -1, false, lines)
  vim.bo[float_buf].modifiable = false
  local width = math.max(vim.fn.strdisplaywidth(title), vim.fn.strdisplaywidth(footer))
  for _, text in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(text))
  end
  local source_win = vim.api.nvim_get_current_win()
  local win = vim.api.nvim_open_win(float_buf, true, {
    relative = "cursor",
    row = 1,
    col = 0,
    width = width + 1,
    height = #lines,
    style = "minimal",
    border = "rounded",
    title = title,
    title_pos = "left",
    footer = footer,
    footer_pos = "right",
  })
  dialog = { win = win, source_win = source_win }
  local opts = { buffer = float_buf, nowait = true, silent = true }
  for lhs, run in pairs(keys) do
    vim.keymap.set("n", lhs, run, opts)
  end
  for _, lhs in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", lhs, close_dialog, opts)
  end
  vim.api.nvim_create_autocmd("WinLeave", {
    buffer = float_buf,
    once = true,
    callback = function()
      vim.schedule(function()
        if dialog and dialog.win == win then
          close_dialog()
        end
      end)
    end,
  })
end

-- 複数のヒントがある行: 一覧 (Enter) → 番号の入力 (数字で 1 つ、a ですべて)
local function choose(buf, row, line, items)
  local function still_same()
    return vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] == line
  end
  local function pick(number)
    close_dialog()
    if still_same() and items[number] then
      apply(buf, row, items[number])
    end
  end
  local function pick_all()
    close_dialog()
    if still_same() then
      apply_all(buf, row, items)
    end
  end
  local keys = { a = pick_all }
  for number = 1, math.min(#items, 9) do
    keys[tostring(number)] = function()
      pick(number)
    end
  end

  local lines = {}
  for number, item in ipairs(items) do
    lines[number] = string.format(" %d  %s → %s", number, line:sub(item.col + 1, item.end_col), item.replacement)
  end
  local list_title = string.format(" ℃ のヒント %d 件 ", #items)
  local ask_keys = vim.tbl_extend("force", {}, keys)
  local function ask()
    open_dialog({ " 番号 (a = すべて): " }, " どれを直す？ ", " 1-" .. math.min(#items, 9) .. " 直す  a すべて  q 閉じる ", ask_keys)
  end
  local list_keys = vim.tbl_extend("force", {}, keys)
  list_keys["<CR>"] = ask
  open_dialog(lines, list_title, " Enter 番号を入力  a すべて  q 閉じる ", list_keys)
end

-- カーソル行のヒントを直す。1 つだけならそのまま直し、
-- 複数あれば一覧 → 番号入力のダイアログで選んでもらう。
-- 戻り値は、ヒントがあって処理したか。
function M.apply_at_cursor(buf)
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  local items = M.check_line(line)
  if #items == 0 then
    return false
  end
  if #items == 1 then
    apply(buf, row, items[1])
  else
    choose(buf, row, line, items)
  end
  return true
end

function M.setup()
  local filetype_group = vim.api.nvim_create_augroup("tex-celsius-hint", { clear = true })
  local watch_group = vim.api.nvim_create_augroup("tex-celsius-hint-watch", { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    group = filetype_group,
    callback = function(args)
      vim.api.nvim_clear_autocmds({ group = watch_group, buffer = args.buf })
      -- filetype が tex 以外に変わったときだけ、自分が張った Enter を外す。
      -- 無条件に消すと、Neogit など他のプラグインがバッファに張った Enter（コミットを開くなど）まで消える。
      if vim.b[args.buf].tex_celsius_hint_cr then
        pcall(vim.keymap.del, "n", "<CR>", { buffer = args.buf })
        vim.b[args.buf].tex_celsius_hint_cr = nil
      end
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
      -- ヒントのある行で Enter を押すと直す。ヒントがなければ普段どおりの Enter
      vim.keymap.set("n", "<CR>", function()
        if not M.apply_at_cursor(args.buf) then
          vim.cmd.normal({ args = { vim.v.count1 .. "\r" }, bang = true })
        end
      end, { buffer = args.buf, silent = true, desc = "℃ のヒントを適用 (なければ通常の Enter)" })
      vim.b[args.buf].tex_celsius_hint_cr = true
      refresh(args.buf)
    end,
  })
end

return M
