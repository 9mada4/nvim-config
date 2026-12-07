-- Run with: nvim --clean --headless -i NONE -l tests/nvim-tree-git-sync.lua
-- Uses the installed nvim-tree and a temporary repository; no network calls.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(root)
local tree_path = vim.fn.stdpath("data") .. "/lazy/nvim-tree.lua"
assert(vim.fn.isdirectory(tree_path) == 1, "install nvim-tree.lua before this test")
vim.opt.runtimepath:append(tree_path)
vim.o.swapfile = false

local checks = 0
local function check(condition, message)
  assert(condition, message)
  checks = checks + 1
end

local repo = vim.fn.tempname()
vim.fn.mkdir(repo, "p")
local function git(...)
  local result = vim.system({ "git", "-C", repo, ... }, { text = true }):wait()
  assert(result.code == 0, result.stderr)
end
git("init", "-q")
git("config", "user.email", "test@example.com")
git("config", "user.name", "test")
vim.fn.writefile({ "a" }, repo .. "/a.txt")
git("add", ".")
git("commit", "-qm", "init")

vim.cmd.cd(repo)
require("nvim-tree").setup({ sync_root_with_cwd = true })
require("config.nvim_tree_git_sync").setup()
local api = require("nvim-tree.api")
api.tree.open()
local tree_buf = vim.api.nvim_get_current_buf()

local function line()
  for _, text in ipairs(vim.api.nvim_buf_get_lines(tree_buf, 0, -1, false)) do
    if text:find("a.txt", 1, true) then
      return text
    end
  end
  return ""
end
local function dirty()
  return line():find("✗", 1, true) ~= nil
end

-- 同じタブでの変更は nvim-tree 自身の監視で反映される（前提の確認）
vim.fn.writefile({ "b" }, repo .. "/a.txt")
api.tree.reload()
check(vim.wait(5000, dirty, 20), "変更したファイルに ✗ が付く: " .. line())

-- 別タブ（Neogit と同じ）でコミットしてから戻ると、記号が消えている
vim.cmd("tabnew")
git("commit", "-qam", "change")
vim.wait(500)
vim.cmd("tabprevious")
check(vim.wait(5000, function()
  return not dirty()
end, 20), "別タブでコミットしたあと元のタブに戻ると ✗ が消える: " .. line())

-- 同じタブで Neogit の完了イベントが来たら読み直す
vim.fn.writefile({ "c" }, repo .. "/a.txt")
api.tree.reload()
check(vim.wait(5000, dirty, 20), "再び変更すると ✗ が付く: " .. line())
vim.cmd("tabnew")
git("commit", "-qam", "change again")
vim.wait(500)
vim.cmd("noautocmd tabprevious")
check(dirty(), "TabEnter を飛ばすとまだ古い ✗ が残っている: " .. line())
vim.api.nvim_exec_autocmds("User", { pattern = "NeogitCommitComplete" })
check(vim.wait(5000, function()
  return not dirty()
end, 20), "NeogitCommitComplete で ✗ が消える: " .. line())

print(("ok: %d checks"):format(checks))
vim.cmd("qa!")
