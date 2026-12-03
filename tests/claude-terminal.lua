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

print(string.format("claude-terminal: %d checks passed", checks))
