-- Run with: nvim --clean --headless -i NONE -l tests/reindent.lua
-- config/reindent.lua が，関数の先頭基準・元の空白からの単位判定・範囲外のズレ通知・
-- エラー処理（書き換えない場合）を仕様どおりに行うかを確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
-- Lua の Treesitter パーサーと indentexpr（nvim-treesitter）を使う
vim.opt.runtimepath:prepend(vim.fn.stdpath("data") .. "/lazy/nvim-treesitter")
-- インデント用のクエリとパーサーは site 配下にある
vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site")
vim.o.showmode = false

local reindent = require("config.reindent")
local INDENT_EXPR = "v:lua.require'nvim-treesitter'.indentexpr()"

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

-- vim.notify を捕まえる
local notices = {}
vim.notify = function(message, level)
  notices[#notices + 1] = { message = message, level = level }
end

---lines を Lua バッファに入れ，first..last を揃える。結果の行と成否を返す。
local function run(lines, first, last, filetype)
  vim.cmd("enew!")
  vim.bo.filetype = filetype or "lua"
  pcall(vim.treesitter.start, 0, filetype or "lua")
  vim.bo.indentexpr = INDENT_EXPR
  vim.bo.expandtab = true
  vim.bo.tabstop = 4
  vim.bo.shiftwidth = 4
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  notices = {}
  local ok = reindent.reindent_range(first, last)
  return vim.api.nvim_buf_get_lines(0, 0, -1, false), ok
end

local function same(a, b)
  if #a ~= #b then
    return false
  end
  for i = 1, #a do
    if a[i] ~= b[i] then
      return false
    end
  end
  return true
end

local function show(lines)
  return "{" .. table.concat(vim.tbl_map(function(l) return ("%q"):format(l) end, lines), ", ") .. "}"
end

local function has_notice(pattern, level)
  for _, n in ipairs(notices) do
    if n.message:find(pattern, 1, true) and (not level or n.level == level) then
      return true
    end
  end
  return false
end

-- A. 範囲内に関数の先頭がある → 兄弟の先頭（範囲外・上）に揃え，本文は元の幅 2 から階層で組む
do
  local out = run({
    "local function a()",
    "  return 1",
    "end",
    "",
    "    local function b()",
    "      return 2",
    "    end",
  }, 5, 7)
  local want = { "local function a()", "  return 1", "end", "", "local function b()", "\treturn 2", "end" }
  check(same(out, want), "A: 兄弟に揃えた結果が違う " .. show(out))
  check(not has_notice("ずれ", vim.log.levels.WARN), "A: 余計な警告が出た")
end

-- B. 範囲内が関数の本文 → 範囲外の先頭（そのまま）を基準に，範囲内だけ直す。範囲外も一致してズレなし
do
  local out = run({
    "local function a()",
    "    local x = 1",
    "    if x then",
    "        print(x)",
    "    end",
    "end",
  }, 2, 3)
  local want = { "local function a()", "\tlocal x = 1", "\tif x then", "        print(x)", "    end", "end" }
  check(same(out, want), "B: 本文の結果が違う " .. show(out))
  check(not has_notice("ずれ"), "B: ずれていないのに通知した")
end

-- C. 範囲外の先頭がずれている（2 スペース基準）→ 範囲内だけ直し，同じ関数の範囲外 3 行がズレると通知
do
  local out = run({
    "  local function a()",
    "    local x = 1",
    "    if x then",
    "        print(x)",
    "    end",
    "  end",
  }, 2, 3)
  local want = { "  local function a()", "\t\tlocal x = 1", "\t\tif x then", "        print(x)", "    end", "  end" }
  check(same(out, want), "C: 範囲内の結果が違う " .. show(out))
  check(has_notice("範囲外の 3 行", vim.log.levels.WARN), "C: ズレの行数が通知されない")
end

-- D. 全角スペースの本文も，元の幅 4 から 1 階層と判定して Tab にする
do
  local out = run({
    "function f()",
    "　　　　return 1",
    "end",
  }, 2, 2)
  check(same(out, { "function f()", "\treturn 1", "end" }), "D: 全角スペースが Tab にならない " .. show(out))
end

-- E. 複数行の文字列の中は，範囲内でも変えない（外の行は揃える）
do
  local out = run({
    "local s = [[",
    "    keep   this",
    "]]",
    "  local y = 1",
  }, 1, 4)
  check(out[2] == "    keep   this", "E: 文字列の中身が変わった " .. show(out))
  check(out[3] == "]]", "E: 文字列の閉じが変わった")
  check(out[4] == "local y = 1", "E: 範囲外でない行が揃わない " .. show(out))
  -- 文字列の中の 2 行（中身と閉じ "]]"）は変えない
  check(has_notice("文字列・コメント内の 2 行"), "E: 文字列内の行数が通知されない")
end

-- F. 外側の関数の中にある関数を揃える（親の先頭から階層を組む）
do
  local out = run({
    "local function outer()",
    "  local a = 1",
    "  local function inner()",
    "    return 1",
    "  end",
    "end",
  }, 3, 5)
  check(out[3] == "\tlocal function inner()", "F: 内側の先頭が揃わない " .. show(out))
  check(out[4] == "\t\treturn 1", "F: 内側の本文が揃わない " .. show(out))
  check(out[5] == "\tend", "F: 内側の end が揃わない " .. show(out))
  check(has_notice("範囲外の 1 行", vim.log.levels.WARN), "F: 範囲外の行のずれが通知されない")
end

-- G. 構文エラーのある範囲は書き換えない
do
  local input = { "local x = = 1", "  y = 2" }
  local out, ok = run(input, 1, 2)
  check(ok == false, "G: 構文エラーなのに成功扱い")
  check(same(out, input), "G: 構文エラーなのに書き換えた " .. show(out))
  check(has_notice("構文エラー", vim.log.levels.WARN), "G: 構文エラーの通知がない")
end

-- H. markdown は書き換えない
do
  local input = { "- item", "  - nested" }
  local out, ok = run(input, 1, 2, "markdown")
  check(ok == false and same(out, input), "H: markdown を書き換えた")
end

-- I. 構文インデントが無い filetype は書き換えない
do
  vim.cmd("enew!")
  vim.bo.filetype = "reindenttest"
  vim.bo.indentexpr = ""
  vim.bo.cindent = false
  vim.bo.lisp = false
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "  a", "b" })
  notices = {}
  check(reindent.reindent_range(1, 2) == false, "I: 構文インデントが無いのに実行された")
  check(vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == "  a", "I: 変更された")
  check(has_notice("構文ベースのインデント", vim.log.levels.WARN), "I: 通知がない")
end

-- J. 範囲に行が無い（範囲が行数を超える）場合は何もしない
do
  local input = { "local x = 1" }
  local out, ok = run(input, 5, 9)
  check(ok == false and same(out, input), "J: 範囲外の指定で書き換えた")
end

-- K. 一度揃えたものをもう一度揃えても変わらない（冪等）
do
  local once = run({
    "local function a()",
    "    local x = 1",
    "    if x then",
    "        print(x)",
    "    end",
    "end",
  }, 1, 6)
  local twice = run(once, 1, #once)
  check(same(once, twice), "K: 二回目で変わった " .. show(twice))
end

if #failures > 0 then
  io.stderr:write(("FAILED %d/%d\n"):format(#failures, checks))
  for _, message in ipairs(failures) do
    io.stderr:write("  - " .. message .. "\n")
  end
  os.exit(1)
end
print(("OK %d checks"):format(checks))
