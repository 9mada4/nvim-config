-- Run with: nvim --clean --headless -i NONE -l tests/indent-shift.lua
-- config/options.lua の設定で，# で始まるコメント行も >> / << / Visual の < > でずらせるかを確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
require("config.options")
vim.o.report = 9999 -- 「3 lines >ed」の表示を出さない
-- Visual の < / > は keymaps.lua で `<gv` / `>gv` に割り当てているので同じ形で試す
vim.keymap.set("x", "<", "<gv")
vim.keymap.set("x", ">", ">gv")

local checks, failures = 0, {}
local function check(name, got, want)
  checks = checks + 1
  if not vim.deep_equal(got, want) then
    failures[#failures + 1] = ("%s\n  got:  %s\n  want: %s"):format(name, vim.inspect(got), vim.inspect(want))
  end
end

local function run(lines, keys, opts)
  vim.cmd("enew!")
  for k, v in pairs(opts or {}) do
    vim.bo[k] = v
  end
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "mtx", false)
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

check("smartindent は OFF", vim.o.smartindent, false)
check("autoindent は ON", vim.o.autoindent, true)

check(">> で # コメントを右へ", run({ "# comment" }, ">>"), { "    # comment" })
check("<< で # コメントを左へ", run({ "        # comment" }, "<<"), { "    # comment" })
check("Visual > で # コメントを含む行を右へ", run({ "# a", "b", "# c" }, "Vjj>"), { "    # a", "    b", "    # c" })
check("Visual < で # コメントを含む行を左へ", run({ "    # a", "    b" }, "Vj<"), { "# a", "b" })
check("Visual > を続けて押せる", run({ "# a" }, "V>>"), { "        # a" })
check(
  "indentexpr があるバッファ（Python）でも # コメントをずらせる",
  run({ "def f():", "# comment" }, "j>>", { filetype = "python", indentexpr = "0" }),
  { "def f():", "    # comment" }
)

if #failures > 0 then
  io.stderr:write(("FAIL %d/%d\n%s\n"):format(#failures, checks, table.concat(failures, "\n")))
  vim.cmd("cquit 1")
end
io.stdout:write(("OK %d checks\n"):format(checks))
vim.cmd("qall!")
