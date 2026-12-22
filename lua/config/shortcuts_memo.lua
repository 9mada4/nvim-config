-- Spc ? で開くヒント（docs/shortcuts.md）を、見出し・色・桁揃えつきで表示する。
--
-- docs/shortcuts.md の書き方:
--   # 見出し        大きな区分（区分ごとに色が変わる。]] [[ で見出しへ移動）
--   ## 小見出し     区分の中のグループ
--   キー  説明      キーと説明は 2 つ以上のスペースで区切る。キーの列は自動で揃える
--     説明          先頭が 2 つ以上のスペースなら、上の行の説明の続き
--   ※ 注意書き      注意書き（目立たない色）
--   | a | b | c      表。連続する行をひとつの表にして、列を揃える（1 行目は見出し）
--   `x`             説明や注意書きの中のキー（バッククォートは表示しない）
--   空行            そのまま空行
local M = {}

local SECTION_COLORS = 9
local KEY_GAP = 2 -- キーと説明の間
local KEY_MAX = 26 -- キー列の最大幅（これを超えるキーは列を押し広げない）
local CELL_GAP = 3 -- 表の列と列の間
local INDENT = 2 -- 見出しの下の字下げ

local function pad(n)
  return string.rep(" ", math.max(0, n))
end

local function display_width(text)
  return vim.fn.strdisplaywidth(text)
end

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- バッククォートで囲んだ部分を取り除き、その範囲（バイト位置）を返す
local function strip_inline(text, offset)
  local parts, spans, pos, length = {}, {}, 1, 0
  while true do
    local s, e, inner = text:find("`([^`]*)`", pos)
    if not s then
      break
    end
    local before = text:sub(pos, s - 1)
    parts[#parts + 1] = before
    length = length + #before
    spans[#spans + 1] = { offset + length, offset + length + #inner }
    parts[#parts + 1] = inner
    length = length + #inner
    pos = e + 1
  end
  parts[#parts + 1] = text:sub(pos)
  return table.concat(parts), spans
end

-- 文字列を行ごとの項目に分ける。表は連続する行をひとつにまとめる
local function parse(src)
  local items = {}
  local i = 1
  while i <= #src do
    local raw = src[i]
    if raw:match("^%s*$") then
      items[#items + 1] = { kind = "blank" }
    elseif raw:match("^## ") then
      items[#items + 1] = { kind = "sub", text = trim(raw:sub(4)) }
    elseif raw:match("^# ") then
      items[#items + 1] = { kind = "section", text = trim(raw:sub(3)) }
    elseif raw:match("^|") then
      local rows = {}
      while i <= #src and src[i]:match("^|") do
        local cells = {}
        -- 先頭の | の後ろを | で区切る（最後の | があっても空の列は作らない）
        local body = src[i]:sub(2):gsub("|%s*$", "")
        for _, cell in ipairs(vim.split(body, "|", { plain = true })) do
          cells[#cells + 1] = trim(cell)
        end
        rows[#rows + 1] = cells
        i = i + 1
      end
      i = i - 1
      items[#items + 1] = { kind = "table", rows = rows }
    elseif raw:match("^※") then
      items[#items + 1] = { kind = "note", text = trim(raw) }
    elseif raw:match("^%s%s+%S") then
      items[#items + 1] = { kind = "cont", desc = trim(raw) }
    else
      local key, desc = raw:match("^(.-%S)%s%s+(%S.*)$")
      if key then
        items[#items + 1] = { kind = "row", key = key, desc = trim(desc) }
      else
        items[#items + 1] = { kind = "note", text = trim(raw) }
      end
    end
    i = i + 1
  end
  return items
end

-- 項目を表示用の行と色づけの範囲にする。
-- 戻り値: { lines, marks = { { row, col, end_col, group, priority } }, headers = { row... }, width }
-- row は 0 始まり、col は行内のバイト位置
function M.render(src)
  local items = parse(src)

  -- 見出しごとに、キー列の幅を決める
  local key_width, scope = {}, 0
  for _, item in ipairs(items) do
    if item.kind == "section" or item.kind == "sub" then
      scope = scope + 1
      key_width[scope] = 0
    elseif item.kind == "row" then
      key_width[scope] = math.min(KEY_MAX, math.max(key_width[scope] or 0, display_width(item.key)))
    end
  end

  local lines, marks, headers, rules = {}, {}, {}, {}
  local function push(text)
    lines[#lines + 1] = text
    return #lines - 1
  end
  local function mark(row, col, end_col, group, priority)
    marks[#marks + 1] = { row, col, end_col, group, priority or 100 }
  end
  local function key_group(section)
    return "ShortcutMemoKey" .. section
  end
  local function inline_marks(row, spans, section)
    for _, span in ipairs(spans) do
      mark(row, span[1], span[2], key_group(section), 200)
    end
  end

  local section, in_sub, scope_index = 0, false, 0
  local function base_indent()
    return in_sub and INDENT + 2 or INDENT
  end

  for _, item in ipairs(items) do
    local kind = item.kind
    if kind == "blank" then
      push("")
    elseif kind == "section" then
      section = section + 1
      in_sub = false
      scope_index = scope_index + 1
      if #lines > 0 and lines[#lines] ~= "" then
        push("")
      end
      local text = "■ " .. item.text
      local row = push(text)
      headers[#headers + 1] = row
      mark(row, 0, #text, "ShortcutMemoSection" .. ((section - 1) % SECTION_COLORS + 1), 100)
      rules[#rules + 1] = push("")
    elseif kind == "sub" then
      in_sub = true
      scope_index = scope_index + 1
      if #lines > 0 and lines[#lines] ~= "" and rules[#rules] ~= #lines - 1 then
        push("")
      end
      local text = pad(INDENT) .. "▸ " .. item.text
      mark(push(text), INDENT, #text, "ShortcutMemoSub", 100)
    elseif kind == "row" or kind == "cont" then
      local width = key_width[scope_index] or 0
      local indent = base_indent()
      local group = (section - 1) % SECTION_COLORS + 1
      if kind == "row" then
        local gap = math.max(KEY_GAP, width - display_width(item.key) + KEY_GAP)
        local prefix = pad(indent) .. item.key .. pad(gap)
        local desc, spans = strip_inline(item.desc, #prefix)
        local row = push(prefix .. desc)
        mark(row, indent, indent + #item.key, key_group(group), 100)
        inline_marks(row, spans, group)
      else
        local prefix = pad(indent + width + KEY_GAP)
        local desc, spans = strip_inline(item.desc, #prefix)
        local row = push(prefix .. desc)
        inline_marks(row, spans, group)
      end
    elseif kind == "note" then
      local indent = base_indent()
      local prefix = pad(indent)
      local text, spans = strip_inline(item.text, #prefix)
      local row = push(prefix .. text)
      mark(row, indent, #prefix + #text, "ShortcutMemoNote", 100)
      inline_marks(row, spans, math.max(section - 1, 0) % SECTION_COLORS + 1)
    elseif kind == "table" then
      local widths = {}
      for _, cells in ipairs(item.rows) do
        for c, cell in ipairs(cells) do
          widths[c] = math.max(widths[c] or 0, display_width(cell))
        end
      end
      local indent = base_indent()
      local group = (section - 1) % SECTION_COLORS + 1
      for r, cells in ipairs(item.rows) do
        local text = pad(indent)
        local cell_marks = {}
        for c, cell in ipairs(cells) do
          local start = #text
          text = text .. cell
          local label = r == 1 or c == 1
          cell_marks[#cell_marks + 1] = { start, #text, label and "ShortcutMemoSub" or key_group(group) }
          if c < #cells then
            text = text .. pad(widths[c] - display_width(cell) + CELL_GAP)
          end
        end
        local row = push(text)
        for _, m in ipairs(cell_marks) do
          mark(row, m[1], m[2], m[3], 100)
        end
      end
    end
  end

  -- 見出しの下の線は、いちばん長い行に合わせる
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, display_width(line))
  end
  local rule = string.rep("─", width)
  for _, row in ipairs(rules) do
    lines[row + 1] = rule
    mark(row, 0, #rule, "ShortcutMemoRule", 100)
  end

  return { lines = lines, marks = marks, headers = headers, width = width }
end

-- テーマに ShortcutMemo* がないときの色（tokyonight では tokyonight.lua で上書きされる）
local FALLBACK_LINKS = {
  "Title",
  "Statement",
  "String",
  "Special",
  "Identifier",
  "Constant",
  "Type",
  "Function",
  "PreProc",
}

local function define_highlights()
  local function default(name, link)
    vim.api.nvim_set_hl(0, name, { default = true, link = link })
  end
  default("ShortcutMemoNormal", "NormalFloat")
  default("ShortcutMemoBorder", "FloatBorder")
  default("ShortcutMemoTitle", "FloatTitle")
  default("ShortcutMemoSub", "Title")
  default("ShortcutMemoNote", "Comment")
  default("ShortcutMemoRule", "Comment")
  for i, link in ipairs(FALLBACK_LINKS) do
    default("ShortcutMemoSection" .. i, link)
    default("ShortcutMemoKey" .. i, link)
  end
end

local namespace = vim.api.nvim_create_namespace("shortcuts_memo")

function M.path()
  return vim.fs.joinpath(vim.fn.stdpath("config"), "docs", "shortcuts.md")
end

-- ポップアップを開く。開いたウィンドウの番号を返す（ファイルがなければ nil）
function M.open()
  local path = M.path()
  if vim.fn.filereadable(path) ~= 1 then
    vim.notify("memo file not found: " .. path, vim.log.levels.WARN, { title = "Memo" })
    return nil
  end

  define_highlights()
  local rendered = M.render(vim.fn.readfile(path))
  local lines = rendered.lines

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for _, m in ipairs(rendered.marks) do
    vim.api.nvim_buf_set_extmark(buf, namespace, m[1], m[2], {
      end_col = m[3],
      hl_group = m[4],
      priority = m[5],
    })
  end
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false

  -- 左右に 1 桁ずつ余白を持たせる
  local width = math.max(1, math.min(math.max(40, rendered.width) + 2, vim.o.columns - 4))
  local height = math.max(1, math.min(#lines, vim.o.lines - vim.o.cmdheight - 4))
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - vim.o.cmdheight - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2) - 1),
    style = "minimal",
    border = "rounded",
    title = " Shortcut Memo (q: close  ]] [[: section) ",
    title_pos = "center",
  })
  vim.wo[win].wrap = false
  vim.wo[win].foldenable = false
  vim.wo[win].cursorline = true
  vim.wo[win].winhighlight =
    "NormalFloat:ShortcutMemoNormal,FloatBorder:ShortcutMemoBorder,FloatTitle:ShortcutMemoTitle"

  local function map(lhs, rhs, desc)
    vim.keymap.set("n", lhs, rhs, { buffer = buf, silent = true, nowait = true, desc = desc })
  end
  local function close()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end
  map("q", close, "Close shortcut memo")
  map("<Esc>", close, "Close shortcut memo")

  -- 見出しへ移動（0 始まりの行番号を 1 始まりにして比べる）
  local function jump(direction)
    local current = vim.api.nvim_win_get_cursor(win)[1]
    local target
    if direction > 0 then
      for _, row in ipairs(rendered.headers) do
        if row + 1 > current then
          target = row + 1
          break
        end
      end
    else
      for index = #rendered.headers, 1, -1 do
        if rendered.headers[index] + 1 < current then
          target = rendered.headers[index] + 1
          break
        end
      end
    end
    if target then
      vim.api.nvim_win_set_cursor(win, { target, 0 })
      vim.cmd("normal! zt")
    end
  end
  map("]]", function()
    jump(1)
  end, "Next section")
  map("[[", function()
    jump(-1)
  end, "Previous section")

  return win
end

return M
