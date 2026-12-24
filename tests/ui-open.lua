-- Run with: nvim --clean --headless -i NONE -l tests/ui-open.lua
-- Windows で、& などを含む URL やパスがそのまま渡ること（lua/config/ui_open.lua）を確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path

local original = vim.ui.open
require("config.ui_open")

if not require("config.os").is_windows then
  assert(vim.ui.open == original, "other systems keep Neovim's own vim.ui.open")
  print("ui-open: unchanged on this system")
  return
end

-- 何も開かないよう、start の代わりに echo を cmd に実行させて、届いた文字を見る
vim.ui._get_open_cmd = function()
  return { "cmd.exe", "/c", "echo" }
end
for _, target in ipairs({
  "https://example.com/?a=1&b=2&c=%20x",
  "https://example.com/a|b^c<d>",
  "C:/work/A&B.drawio",
}) do
  local out = vim.trim(vim.ui.open(target):wait().stdout)
  assert(out == target, ("%s arrived as %s"):format(target, out))
end
-- 空白を含むものは " " で囲まれて届く
local spaced = "C:/work/A & B.pdf"
assert(vim.trim(vim.ui.open(spaced):wait().stdout) == '"' .. spaced .. '"', "quoted path stays as it is")
-- 開くコマンドを自分で指定したときは、cmd を通らないので変えない
local custom = vim.ui.open("a&b", { cmd = { vim.v.progpath, "--version" } })
assert(custom.cmd[#custom.cmd] == "a&b", "custom command gets the path unchanged")
custom:wait()

print("ui-open: passed")
