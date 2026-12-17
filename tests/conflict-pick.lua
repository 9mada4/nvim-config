-- Run with: nvim --clean --headless -i NONE -l tests/conflict-pick.lua
-- 実際に rebase でコンフリクトを起こし、↑↓ と Enter で解消できることを確かめる。ネットワークは使わない。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(root)
vim.o.swapfile = false
vim.o.hidden = true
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
local function press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false)
end
local pick = require("config.conflict_pick")
local function texts()
  local out = {}
  for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, pick.namespace, 0, -1, { details = true })) do
    for _, chunks in ipairs(vim.list_extend({ mark[4].virt_text }, mark[4].virt_lines or {})) do
      local text = {}
      for _, chunk in ipairs(chunks or {}) do text[#text + 1] = chunk[1] end
      out[#out + 1] = table.concat(text)
    end
  end
  return table.concat(out, " / ")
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
  git("checkout", "-q", "topic")
  check(git("rebase", "main").code ~= 0, "rebase stops on a conflict")
  vim.fn.writefile({ "<<<<<<< x", "a", "=======", "b", ">>>>>>> y" }, temporary .. "/plain.txt")
  vim.fn.chdir(temporary)
  pick.setup()

  -- マーカーを含むだけで unmerged でないファイルでは何もしない。
  vim.cmd.edit("plain.txt")
  vim.wait(500)
  check(vim.b.conflict_pick == nil and vim.fn.maparg("<CR>", "n") == "", "ordinary files are left alone")

  vim.cmd.edit("a.txt")
  check(vim.wait(5000, function() return vim.b.conflict_pick ~= nil end), "opening a conflicted file starts the mode")
  local buf = vim.api.nvim_get_current_buf()
  check(vim.fn.line(".") == 2 and vim.api.nvim_get_current_line() == "<<<<<<< HEAD", "cursor moves to the first conflict")
  check(texts():find("コンフリクト 1/3", 1, true) and texts():find("▶ Current", 1, true), "first conflict selects Current: " .. texts())
  press("<Down>")
  check(texts():find("▶ Incoming", 1, true) and not texts():find("▶ Current", 1, true), "Down selects Incoming")
  press("<Up>")
  check(texts():find("▶ Current", 1, true), "Up selects Current")
  press("<Down>")
  press("<CR>")
  check(vim.api.nvim_get_current_line() == "<<<<<<< HEAD" and vim.fn.line(".") == 7, "Enter moves to the next conflict")
  check(texts():find("コンフリクト 2/3", 1, true) and texts():find("▶ Current", 1, true), "next conflict starts on Current: " .. texts())
  press("<CR>")
  check(texts():find("コンフリクト 3/3", 1, true), "third conflict is counted: " .. texts())
  press("<Down>")
  press("<CR>")
  check(not vim.api.nvim_buf_is_loaded(buf) or not vim.bo[buf].buflisted, "file closes after the last conflict")
  check(vim.deep_equal(vim.fn.readfile(temporary .. "/a.txt"),
    { "head", "A-mine", "m1", "m2", "m3", "m4", "B-theirs", "n1", "n2", "n3", "n4", "C-mine", "tail" }),
    "file is saved with the chosen sides: " .. table.concat(vim.fn.readfile(temporary .. "/a.txt"), " | "))

  -- 閉じたあとは Enter などが普段どおりに戻る。
  vim.cmd.edit("a.txt")
  vim.wait(500)
  check(vim.b.conflict_pick == nil and vim.fn.maparg("<CR>", "n") == "", "keys return to defaults once resolved")
end, debug.traceback)

vim.fn.chdir(original_cwd)
vim.fn.delete(temporary, "rf")
assert(ok, tostring(failure))
print(string.format("conflict-pick: %d checks passed", checks))
