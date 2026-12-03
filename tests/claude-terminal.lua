-- Run with: nvim --clean --headless -l tests/claude-terminal.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path

local claude = require("config.claude_terminal")
local checks = 0
local function check(condition, message)
  assert(condition, message)
  checks = checks + 1
end

-- 対象は Claude のターミナルとして扱う（ターミナルバッファは headless で作れないので，判定だけ差し替える）
claude.is_claude_buf = function()
  return true
end

local rule = string.rep("─", 40)

local function mode_of(lines)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local mode = claude.vim_mode(buf)
  vim.api.nvim_buf_delete(buf, { force = true })
  return mode
end

-- 入力欄の下に "-- INSERT --" が出る形
check(mode_of({ "✻ Done", rule, "❯ hello", rule, "  -- INSERT --" }) == "insert", "INSERT label below the input rule")

-- "-- INSERT --" が入力欄の下の罫線に載り，ヒントが罫線の下に出る形（auto mode 表示の画面）
check(
  mode_of({
    "✻ Cogitated for 2s · done 15:51",
    rule,
    "❯",
    "──-- INSERT -- ▶▶ auto mode on (shift+tab to cycle)───",
    "  ▶▶ auto mode on (shift+tab to cycle)",
  }) == "insert",
  "INSERT label on the bottom rule is still INSERT"
)

-- INSERT ラベルが無ければ NORMAL（ヒントだけの行は NORMAL のまま）
check(mode_of({ "✻ Done", rule, "❯ hello", rule, "  ▶▶ auto mode on" }) == "normal", "no INSERT label is NORMAL")

-- / の候補一覧が出ている間は判定しない
check(mode_of({ "✻ Done", rule, "❯ /r", rule, "    /recap  summarize" }) == nil, "slash-command list is not judged")

-- 入力欄が複数行か（実際の Claude の画面（幅 60）を写したもの）
local wide = string.rep("─", 60)
local function multi_of(input, hint)
  local lines = { "✻ Done", wide }
  vim.list_extend(lines, input)
  vim.list_extend(lines, { wide, "  -- INSERT -- ⏵⏵ auto mode on (shift+tab to cycle)", hint })
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  local multi = claude.input_multiline(buf)
  vim.api.nvim_buf_delete(buf, { force = true })
  return multi
end
local effort = "                                          ● high · /effort"
local ctrl_g = "                                 ctrl+g to edit in VS Code"
local ctrl_y = "                              ctrl+y to paste deleted text"

check(multi_of({ "❯ a" }, effort) == false, "one short line is single")
check(multi_of({ "❯ a", "  b" }, ctrl_g) == true, "ctrl+g hint means multi-line")
check(multi_of({ "❯ a", "  b" }, ctrl_y) == true, "short rows without the ctrl+g hint are multi-line")
check(
  multi_of({
    "❯ aabcdefghij abcdefghij abcdefghij abcdefghij abcdefghij",
    "  abcdefghij abcdefghij abcdefghij abcdefghij abcdefghij",
    "  abcdefghij abcdefghij",
  }, effort) == false,
  "word-wrapped long line is single"
)
check(
  multi_of({
    "❯ iあいうえおかきくけこあいうえおかきくけこあいうえおかき",
    "  くけこあいうえおかきくけこ abc def ghi jkl mno pqr stu",
    "  vwx yz",
  }, effort) == false,
  "wrapped Japanese line is single"
)
check(
  multi_of({
    "❯ iあいうえおかきくけこあいうえおかきくけこあいうえおかき",
    "  くけこあいうえおかきくけこ abc def ghi jkl mno pqr stu",
    "  vwx yz",
    "  second",
  }, ctrl_y) == true,
  "newline after a wrapped line is multi-line"
)
-- シェルモード（! で始めた入力）は ❯ ではなく "!"＋ノーブレークスペースで始まる
check(multi_of({ "!\u{a0}echo one", "  echo two" }, ctrl_y) == true, "shell-mode input is found")

print(string.format("claude-terminal: %d checks passed", checks))
