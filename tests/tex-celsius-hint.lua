-- Run with: nvim --clean --headless -i NONE -l tests/tex-celsius-hint.lua
-- TeX で ℃ などを直接書いたときに siunitx を勧めるヒントが出るかを確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path

local hint = require("config.tex_celsius_hint")
hint.setup()

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

-- 1 行に出る指摘を「下線の文字列 → 勧める書き方」にして比べる
local function expect(line, expected)
  local got = {}
  for _, item in ipairs(hint.check_line(line)) do
    got[#got + 1] = {
      line:sub(item.col + 1, item.end_col),
      item.message:match("\\SI{.-}{\\celsius}") or item.message:match("\\si{\\celsius}") or "unit",
    }
  end
  check(vim.deep_equal(got, expected), line .. " => " .. vim.inspect(got))
end

local function si(number)
  return "\\SI{" .. number .. "}{\\celsius}"
end
local bare = "\\si{\\celsius}"

-- 書き方の違い
expect("550~℃で焼成した", { { "550~℃", si("550") } })
expect("550℃", { { "550℃", si("550") } })
expect("550 °C", { { "550 °C", si("550") } })
expect("550˚C", { { "550˚C", si("550") } })
expect("550\\textcelsius{}", { { "550\\textcelsius", si("550") } })
expect("550\\,\\celsius", { { "550\\,\\celsius", si("550") } })
expect("$550^\\circ C$", { { "550^\\circ C", si("550") } })
expect("$550^{\\circ}\\mathrm{C}$", { { "550^{\\circ}\\mathrm{C}", si("550") } })
expect("550$^\\circ$C", { { "550$^\\circ$C", si("550") } })
expect("$550\\,{}^{\\circ}{\\rm C}$", { { "550\\,{}^{\\circ}{\\rm C}", si("550") } })
expect("$550~\\mathrm{^\\circ C}$", { { "550~\\mathrm{^\\circ C", si("550") } })
expect("550\\degree{}C", { { "550\\degree{}C", si("550") } })
expect("550\\textdegree C", { { "550\\textdegree C", si("550") } })

-- 数値の形
expect("$-20$℃", { { "-20$℃", si("-20") } })
expect("−20℃", { { "−20℃", si("-20") } })
expect("20-30℃", { { "30℃", si("30") } })
expect("20--30℃", { { "30℃", si("30") } })
expect("25.5℃ と 1,000℃", { { "25.5℃", si("25.5") }, { "1,000℃", si("1,000") } })
expect("20,30℃", { { "30℃", si("30") } })
expect("$550 \\pm 5$℃", { { "550 \\pm 5$℃", si("550 \\pm 5") } })

-- 数値がない
expect("温度 [℃]", { { "℃", bare } })
expect("$10^3$℃", { { "℃", bare } })
expect("図 1. ℃", { { "℃", bare } })

-- siunitx の単位の引数に直接書いた
expect("\\SI{550}{℃}", { { "℃", "unit" } })
expect("\\qty{550}{\\degree C}", { { "\\degree C", "unit" } })
expect("\\si{\\textcelsius}", { { "\\textcelsius", "unit" } })

-- 出さない
expect("\\SI{550}{\\celsius}", {})
expect("\\qty{550}{\\degreeCelsius}", {})
expect("\\SIrange{20}{30}{\\celsius}", {})
expect("\\si{\\celsius\\per\\minute}", {})
expect("$f \\circ C$", {})
expect("$90^\\circ$ の角、30\\degree の傾き", {})
expect("$90^\\circ Cu$", {})
expect("% 550℃", {})
expect("本文 % 550℃", {})
expect("50\\% で 550℃", { { "550℃", si("550") } })

-- バッファに診断として出る / 直すと消える / TeX 以外では出さない
local buf = vim.api.nvim_get_current_buf()
local function diagnostics()
  return vim.diagnostic.get(buf)
end
local function changed()
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = buf })
end

vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "% 550℃", "550~℃で焼成した" })
vim.bo[buf].filetype = "tex"
local list = diagnostics()
check(#list == 1, "opening a tex buffer shows the hint: " .. vim.inspect(list))
check(list[1] and list[1].lnum == 1 and list[1].col == 0 and list[1].end_col == #"550~℃"
  and list[1].severity == vim.diagnostic.severity.HINT and list[1].source == "siunitx", "position and severity")

vim.api.nvim_buf_set_lines(buf, 1, 2, false, { "\\SI{550}{\\celsius}で焼成した" })
changed()
check(#diagnostics() == 0, "fixing the text clears the hint")

vim.api.nvim_buf_set_lines(buf, 1, 2, false, { "600℃" })
changed()
check(#diagnostics() == 1, "editing brings the hint back")

-- Enter で直す
local function press_enter(row, col)
  vim.api.nvim_win_set_cursor(0, { row, col })
  vim.api.nvim_feedkeys(vim.keycode("<CR>"), "xt", false)
end
local function line(row)
  return vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1]
end

vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "温度は 550℃ で、", "普通の行", "20 ℃ から 30 ℃ まで" })
changed()
check(diagnostics()[1].message:find("Enter で適用", 1, true), "message mentions Enter")
press_enter(1, 0) -- ヒントが 1 つの行は、カーソルが外れていても直す
check(line(1) == "温度は \\SI{550}{\\celsius} で、", "enter applies the only hint on the line: " .. line(1))
check(#diagnostics() == 2, "applied hint disappears: " .. #diagnostics())
press_enter(2, 0) -- ヒントがなければ普通の Enter (次の行の先頭へ)
check(vim.api.nvim_win_get_cursor(0)[1] == 3 and line(2) == "普通の行", "enter without hint behaves normally")
press_enter(3, #"20 ℃ から 30 " + 1) -- 2 つ目の上で押せば 2 つ目だけ直す
check(line(3) == "20 ℃ から \\SI{30}{\\celsius} まで", "enter applies the hint under the cursor: " .. line(3))

vim.bo[buf].filetype = "markdown"
check(#diagnostics() == 0, "leaving tex clears the hint")
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a", "b" })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.api.nvim_feedkeys(vim.keycode("<CR>"), "xt", false)
check(vim.api.nvim_win_get_cursor(0)[1] == 2, "no enter mapping outside tex")
changed()
check(#diagnostics() == 0, "no hint outside tex")

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  os.exit(1)
end
print(string.format("tex-celsius-hint: %d checks passed", checks))
