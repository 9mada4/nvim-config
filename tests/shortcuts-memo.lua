-- Run with: nvim --clean --headless -i NONE -l tests/shortcuts-memo.lua
-- Spc ? のヒント（docs/shortcuts.md）が、見出し・桁揃え・色づけつきで表示されるかを確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
vim.opt.rtp:prepend(root)

local memo = require("config.shortcuts_memo")

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

local function width(text)
  return vim.fn.strdisplaywidth(text)
end

-- 小さな入力で、書き方ごとの表示を確かめる
local small = memo.render({
  "# Move  移動",
  "h j k l   左 下 上 右",
  "Ctrl-w    ウィンドウ移動",
  "  （続き）",
  "※ 注意 `Esc` を押す",
  "## 表",
  "| | A | B",
  "| コピー | vy | yy",
  "| 編集 | vc | cc",
  "",
  "# Next  次",
  ":q   quit",
})
check(small.lines[1] == "■ Move  移動", "section header: " .. small.lines[1])
check(small.lines[2] == string.rep("─", small.width), "rule line under header spans the widest line: " .. small.lines[2])
check(vim.deep_equal(small.headers, { 0, 12 }), "header rows: " .. vim.inspect(small.headers))

-- キーの列が揃う（説明は同じ桁から始まる）
local function desc_col(line, desc)
  local s = line:find(desc, 1, true)
  return s and width(line:sub(1, s - 1))
end
check(desc_col(small.lines[3], "左 下 上 右") == desc_col(small.lines[4], "ウィンドウ移動"), "key column is aligned")
check(desc_col(small.lines[5], "（続き）") == desc_col(small.lines[4], "ウィンドウ移動"), "continuation line is aligned")
-- バッククォートは表示せず、その中身を色づけする
check(small.lines[6]:find("`", 1, true) == nil, "backticks are removed: " .. small.lines[6])
local inline
for _, m in ipairs(small.marks) do
  if m[1] == 5 and m[4]:match("^ShortcutMemoKey") then
    inline = small.lines[6]:sub(m[2] + 1, m[3])
  end
end
check(inline == "Esc", "inline key is highlighted: " .. tostring(inline))
-- 表は列が揃う
check(
  desc_col(small.lines[10], "vy") == desc_col(small.lines[11], "vc") and desc_col(small.lines[9], "A") == desc_col(small.lines[10], "vy"),
  "table columns are aligned"
)
check(small.lines[12] == "", "blank line is kept")

-- docs/shortcuts.md 全体
local source = vim.fn.readfile(memo.path())
local rendered = memo.render(source)
local text = table.concat(rendered.lines, "\n")

-- 元の内容が欠けていない（キーも説明も、書いた文字がそのまま表示に出る）
for _, raw in ipairs(source) do
  local body = raw:gsub("`", "")
  if body:match("^#+ ") then
    body = body:gsub("^#+ ", "")
    check(text:find(body, 1, true) ~= nil, "heading is shown: " .. body)
  elseif body:match("^|") then
    for cell in body:gmatch("[^|]+") do
      cell = vim.trim(cell)
      if cell ~= "" then
        check(text:find(cell, 1, true) ~= nil, "table cell is shown: " .. cell)
      end
    end
  elseif body:match("%S") then
    for piece in vim.gsplit(vim.trim(body), "%s%s+") do
      check(text:find(piece, 1, true) ~= nil, "text is shown: " .. piece)
    end
  end
end

-- 見出しが 9 色の範囲で並び、区分が 10 個ある
check(#rendered.headers >= 10, "sections: " .. #rendered.headers)

-- 色づけの範囲が行の中に収まり、UTF-8 の文字の途中で切れていない
for _, m in ipairs(rendered.marks) do
  local line = rendered.lines[m[1] + 1]
  check(line ~= nil and m[2] >= 0 and m[2] <= m[3] and m[3] <= #line, "mark inside line: " .. vim.inspect(m))
  if line then
    local function boundary(col)
      if col >= #line then
        return true
      end
      local byte = line:byte(col + 1)
      return byte < 0x80 or byte >= 0xC0
    end
    check(boundary(m[2]) and boundary(m[3]), "mark on character boundary: " .. vim.inspect(m) .. " " .. line)
  end
end

-- 開く: バッファに表示され、見出し移動と q が効く
vim.o.columns, vim.o.lines = 120, 50
local win = memo.open()
check(win ~= nil and vim.api.nvim_win_is_valid(win), "popup opens")
local buf = vim.api.nvim_win_get_buf(win)
check(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "■ Help  ヘルプ", "first line is the first header")
check(vim.api.nvim_win_get_config(win).relative == "editor", "popup is a floating window")
check(vim.wo[win].winhighlight:find("ShortcutMemoNormal", 1, true) ~= nil, "popup has its own background")

local function cursor_line()
  return vim.api.nvim_win_get_cursor(win)[1]
end
vim.api.nvim_feedkeys("]]", "x", false)
check(cursor_line() == rendered.headers[2] + 1, "]] moves to next header: " .. cursor_line())
vim.api.nvim_feedkeys("]]", "x", false)
vim.api.nvim_feedkeys("[[", "x", false)
check(cursor_line() == rendered.headers[2] + 1, "[[ moves to previous header: " .. cursor_line())
vim.api.nvim_feedkeys("q", "x", false)
check(not vim.api.nvim_win_is_valid(win), "q closes the popup")

-- どの色づけグループにも色がある（テーマに無くてもフォールバックで定義される）
for index = 1, 9 do
  check(next(vim.api.nvim_get_hl(0, { name = "ShortcutMemoSection" .. index, link = false })) ~= nil, "section color " .. index)
  check(next(vim.api.nvim_get_hl(0, { name = "ShortcutMemoKey" .. index, link = false })) ~= nil, "key color " .. index)
end

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  os.exit(1)
end
print(string.format("shortcuts-memo: %d checks passed", checks))
