-- Run with: nvim --clean --headless -i NONE -l tests/git-conflict.lua
-- 実際のコンフリクトを作り、co / ct / cb と ]x がキー入力で効くことを確かめる。ネットワークは使わない。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local path = vim.fn.stdpath("data") .. "/lazy/git-conflict.nvim"
assert(vim.fn.isdirectory(path) == 1, "install git-conflict.nvim before this test")
vim.opt.runtimepath:append(path)
vim.o.swapfile = false
local checks = 0
local function check(condition, message)
  assert(condition, message)
  checks = checks + 1
end
local temporary = vim.fn.tempname()
vim.fn.mkdir(temporary, "p")
local original_cwd = vim.fn.getcwd()
local function git(...)
  return vim.system({ "git", "-C", temporary, ... }, { text = true }):wait()
end
local function body(side)
  return { "head", "A" .. side, "m1", "m2", "m3", "m4", "B" .. side, "n1", "n2", "n3", "n4", "C" .. side, "tail" }
end
-- 実際の画面では再描画のたびにコンフリクトを読み直すので、テストでも毎回再描画する。
local function press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false)
  vim.cmd("redraw!")
end

local ok, failure = xpcall(function()
  git("init", "-q", "-b", "main")
  git("config", "user.name", "t")
  git("config", "user.email", "t@example.invalid")
  git("config", "commit.gpgsign", "false")
  vim.fn.writefile(body(""), temporary .. "/a.txt")
  git("add", ".")
  git("commit", "-qm", "base")
  git("checkout", "-qb", "topic")
  vim.fn.writefile(body("-mine"), temporary .. "/a.txt")
  git("commit", "-qam", "mine")
  git("checkout", "-q", "main")
  vim.fn.writefile(body("-theirs"), temporary .. "/a.txt")
  git("commit", "-qam", "theirs")
  vim.fn.chdir(temporary)
  local spec = dofile(root .. "/lua/plugins/editor/git-conflict.lua")
  require("git-conflict").setup(spec.opts)
  -- nvim を開いたあとでコンフリクトが起きる、普段の流れを再現する。
  vim.cmd.edit("a.txt")
  vim.cmd("redraw!")
  vim.wait(1500)
  check(git("merge", "topic").code ~= 0, "merge stops on a conflict")
  vim.cmd("edit!")
  check(vim.wait(8000, function()
    vim.cmd("redraw!")
    return vim.fn.maparg("co", "n") ~= ""
  end, 50), "conflict keys are set on the conflicted buffer")
  for _, lhs in ipairs({ "co", "ct", "cb", "c0", "]x", "[x" }) do
    check(vim.fn.maparg(lhs, "n") ~= "", lhs .. " is mapped")
  end
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  press("]x")
  check(vim.api.nvim_get_current_line() == "<<<<<<< HEAD", "]x jumps to the first conflict")
  press("co")
  press("]x")
  press("ct")
  press("]x")
  press("cb")
  local expected = { "head", "A-theirs", "m1", "m2", "m3", "m4", "B-mine", "n1", "n2", "n3", "n4",
    "C-theirs", "C-mine", "tail" }
  check(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), expected),
    "co keeps current, ct keeps incoming, cb keeps both: "
      .. table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), " | "))
  -- c は普段の変更オペレーターとしてそのまま使える。
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  press("cwtop<Esc>")
  check(vim.api.nvim_get_current_line() == "top", "cw still changes a word")
end, debug.traceback)

vim.fn.chdir(original_cwd)
vim.fn.delete(temporary, "rf")
assert(ok, tostring(failure))
print(string.format("git-conflict: %d checks passed", checks))
