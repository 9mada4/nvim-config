-- Run with: nvim --clean --headless -i NONE -l tests/remove-cr.lua
-- config/remove_cr.lua が，実際に読み込んだファイルの ^M を取り除き，保存後のバイト列・undo・
-- カーソル位置・^M が無いときの通知を仕様どおりにするかを確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
vim.o.showmode = false
vim.o.swapfile = false
-- 検証に使う読み込み方を固定する（Windows の既定は dos,unix）
vim.o.fileformats = "unix,dos"

local remove_cr = require("config.remove_cr")

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

local notices = {}
vim.notify = function(message, level)
  notices[#notices + 1] = { message = message, level = level }
end

local path = vim.fn.tempname() .. ".csv"

local function read_bytes()
  local file = assert(io.open(path, "rb"))
  local bytes = file:read("*a")
  file:close()
  return bytes
end

---bytes をファイルに書いて開く。
local function open(bytes)
  local file = assert(io.open(path, "wb"))
  file:write(bytes)
  file:close()
  vim.cmd("edit! " .. vim.fn.fnameescape(path))
  vim.cmd("let &undolevels = &undolevels") -- 読み込み直しと取り除きを undo の別の単位にする
  notices = {}
end

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

local function same(expected, message)
  check(vim.deep_equal(lines(), expected), message .. " " .. vim.inspect(lines()))
end

-- 1: セルの中に改行がある Excel の CSV（CRLF と LF が混ざる）
do
  open('name,note\r\nA,"1行目\n2行目"\r\nB,x\r\n')
  check(vim.bo.fileformat == "unix", "1: 前提の fileformat が違う " .. vim.bo.fileformat)
  local before = lines()
  check(before[1] == "name,note\r", "1: 前提の ^M が無い " .. vim.inspect(before))
  vim.fn.setreg("/", "残す")
  vim.api.nvim_win_set_cursor(0, { 3, 2 })
  local removed, split = remove_cr.remove()
  same({ "name,note", 'A,"1行目', '2行目"', "B,x" }, "1: ^M が残っている")
  check(removed == 3 and split == 0, ("1: 数が違う %d %d"):format(removed, split))
  check(vim.deep_equal(vim.api.nvim_win_get_cursor(0), { 3, 2 }), "1: カーソルが動いた")
  check(vim.fn.getreg("/") == "残す", "1: 検索パターンが変わった")
  check(#notices == 1 and notices[1].message:find("3 行", 1, true) ~= nil, "1: 通知が違う " .. vim.inspect(notices))
  check(vim.bo.modified, "1: 勝手に保存した")
  vim.cmd("silent undo")
  check(vim.deep_equal(lines(), before), "1: 1 回の undo で戻らない " .. vim.inspect(lines()))
  vim.cmd("silent redo")
  vim.cmd("silent write")
  check(read_bytes() == 'name,note\nA,"1行目\n2行目"\nB,x\n', "1: 保存後の中身が違う " .. vim.inspect(read_bytes()))
end

-- 2: 改行が CR だけの CSV は，行がつながらず改行に分かれる。undo も 1 回
for _, gdefault in ipairs({ false, true }) do
  vim.o.gdefault = gdefault
  open("name,note\rA,1\rB,x\r")
  local before = lines()
  check(#before == 1, "2: 前提の行数が違う " .. vim.inspect(before))
  local removed, split = remove_cr.remove()
  same({ "name,note", "A,1", "B,x" }, "2: 改行に分かれない（gdefault=" .. tostring(gdefault) .. "）")
  check(removed == 1 and split == 2, ("2: 数が違う %d %d"):format(removed, split))
  vim.cmd("silent undo")
  check(vim.deep_equal(lines(), before), "2: 1 回の undo で戻らない " .. vim.inspect(lines()))
end
vim.o.gdefault = false

-- 3: 全部 CRLF のファイルは ^M が無い。何も変えずに通知する
do
  open("name,note\r\nA,1\r\n")
  check(vim.bo.fileformat == "dos", "3: 前提の fileformat が違う " .. vim.bo.fileformat)
  local removed, split = remove_cr.remove()
  check(removed == 0 and split == 0, "3: 数が 0 でない")
  check(not vim.bo.modified and vim.bo.fileformat == "dos", "3: バッファが変わった")
  check(#notices == 1 and notices[1].message:find("CRLF", 1, true) ~= nil, "3: 通知が違う " .. vim.inspect(notices))
end

-- 4: LF のファイルは何も変えない
do
  open("a,b\n1,2\n")
  remove_cr.remove()
  check(not vim.bo.modified, "4: バッファが変わった")
  check(#notices == 1 and notices[1].message:find("CRLF", 1, true) == nil, "4: 通知が違う " .. vim.inspect(notices))
end

-- 5: 行末に ^M が重なっていても全部消す
do
  open("a,b\r\r\n1,2\n")
  remove_cr.remove()
  same({ "a,b", "1,2" }, "5: ^M が残っている")
end

-- 6: 書き換えできないバッファはエラーにせず警告する
do
  open("a,b\r\n1,2\n")
  vim.bo.modifiable = false
  local ok, removed = pcall(remove_cr.remove)
  check(ok and removed == 0, "6: エラーになった " .. tostring(removed))
  check(#notices == 1 and notices[1].level == vim.log.levels.WARN, "6: 警告が出ない " .. vim.inspect(notices))
  vim.bo.modifiable = true
end

vim.fn.delete(path)

if #failures > 0 then
  io.stderr:write(("FAILED %d/%d\n"):format(#failures, checks))
  for _, message in ipairs(failures) do
    io.stderr:write("  - " .. message .. "\n")
  end
  os.exit(1)
end
print(("OK %d checks"):format(checks))
