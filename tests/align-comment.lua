-- Run with: nvim --clean --headless -i NONE -l tests/align-comment.lua
-- config/align_comment.lua が，上の行末コメントへの揃え・基準が無いときの最長揃え・
-- 文字列内の記号の無視・コメントだけの行のスキップ・空白だけで詰めること・1 回の undo を満たすかを確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site")
vim.o.showmode = false

local align = require("config.align_comment")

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

local function show(lines)
  return "{" .. table.concat(vim.tbl_map(function(l) return ("%q"):format(l) end, lines), ", ") .. "}"
end

---lines を開き，first..last を揃える。結果の行と揃えた行数を返す。
local function run(lines, first, last, filetype, commentstring)
  vim.cmd("enew!")
  vim.bo.filetype = filetype
  if filetype ~= "text" then
    pcall(vim.treesitter.start, 0, filetype)
  end
  if commentstring then
    vim.bo.commentstring = commentstring
  end
  vim.bo.expandtab = true
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.cmd("let &undolevels = &undolevels") -- ここまでを undo の 1 単位にして区切る
  notices = {}
  local changed = align.align_range(first, last)
  return vim.api.nvim_buf_get_lines(0, 0, -1, false), changed
end

-- 1: 上の行末コメントの列に揃う（コード部分が短い・長い行，複数行）
do
  local input = {
    "local a = 1        -- 基準",
    "local b = 2 -- 近い",
    "local ccc = 3  -- 少し空きすぎ",
    "local very_long_name_exceeding_the_reference = 4 -- 長い",
  }
  local out, changed = run(input, 2, 4, "lua")
  check(out[2] == "local b = 2        -- 近い", "1: 短い行が基準に揃わない " .. show(out))
  check(out[3] == "local ccc = 3      -- 少し空きすぎ", "1: 空きすぎの行が基準に揃わない " .. show(out))
  check(out[4] == "local very_long_name_exceeding_the_reference = 4 -- 長い", "1: 長い行は空白 1 つのはず " .. show(out))
  check(out[1] == input[1], "1: 範囲外の行が変わった " .. show(out))
  check(changed == 2, "1: 揃えた行数が違う " .. tostring(changed))
end

-- 2: 基準が無いときは，選択範囲の最長のコード + 1 に揃う
do
  local out = run({ "x = 1 -- a", "yyyyyy = 2 -- b", "z = 3" }, 1, 3, "lua")
  check(out[1] == "x = 1      -- a", "2: 最長に揃わない(1) " .. show(out))
  check(out[2] == "yyyyyy = 2 -- b", "2: 最長に揃わない(2) " .. show(out))
  check(out[3] == "z = 3", "2: コメントの無い行が変わった " .. show(out))
end

-- 3: 上へ向かって最初の行末コメントを基準にする（間のコメントなし行・コメントだけの行は飛ばす）
do
  local input = {
    "a = 1    -- 遠い基準",
    "b = 2  -- 近い基準",
    "-- コメントだけ",
    "c = 3",
    "d = 4 -- 対象",
  }
  local out = run(input, 5, 5, "lua")
  check(out[5] == "d = 4  -- 対象", "3: 最も近い基準に揃わない " .. show(out))
end

-- 4: 文字列の中の記号は行末コメントではない。コメントだけの行は触らない
do
  local input = {
    "local s = \"a -- b\" -- 本物",
    "local t = 1 -- 対象",
    "  -- コメントだけ",
    "local u = \"-- 文字列だけ\"",
  }
  local out = run(input, 2, 4, "lua")
  check(out[2] == "local t = 1        -- 対象", "4: 文字列の記号を基準にした/揃わない " .. show(out))
  check(out[3] == input[3], "4: コメントだけの行が変わった " .. show(out))
  check(out[4] == input[4], "4: 文字列の記号の行が変わった " .. show(out))
end

-- 5: Python（# 記号）。Tab 文字は使わない
do
  local input = { "x = 1        # 基準", "y = 22 # 対象" }
  local out = run(input, 2, 2, "python")
  check(out[2] == "y = 22       # 対象", "5: python で揃わない " .. show(out))
  check(not out[2]:find("\t"), "5: Tab 文字が入った")
end

-- 6: パーサーが無いとき（パターン）。引用符の中の記号は無視する
do
  local input = { "foo = 1    # 基準", "bar = \"a # b\" # 対象", "baz # 短い" }
  local out = run(input, 2, 3, "text", "# %s")
  check(out[2] == "bar = \"a # b\" # 対象", "6: 長い行は空白 1 つのはず " .. show(out))
  check(out[3] == "baz        # 短い", "6: 短い行が揃わない " .. show(out))
end

-- 7: 1 回の undo で全部戻る
do
  run({ "a = 1 -- x", "bbbb = 2 -- y", "cc = 3 -- z" }, 1, 3, "lua")
  vim.cmd("normal! u")
  local back = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  check(back[1] == "a = 1 -- x" and back[2] == "bbbb = 2 -- y" and back[3] == "cc = 3 -- z",
    "7: 1 回の undo で戻らない " .. show(back))
end

-- 8: 行末コメントが無い／commentstring が無いときは何もしない
do
  local out, changed = run({ "a = 1", "b = 2" }, 1, 2, "lua")
  check(changed == 0 and out[1] == "a = 1" and out[2] == "b = 2", "8: 何もしないはずが変わった " .. show(out))
  local out2, changed2 = run({ "a   // x" }, 1, 1, "text", "")
  check(changed2 == 0 and out2[1] == "a   // x", "8: commentstring が空なのに変わった")
end

if #failures > 0 then
  io.stderr:write(("FAILED %d/%d\n"):format(#failures, checks))
  for _, message in ipairs(failures) do
    io.stderr:write("  - " .. message .. "\n")
  end
  os.exit(1)
end
print(("OK %d checks"):format(checks))
