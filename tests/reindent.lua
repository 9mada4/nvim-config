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

-- A. 範囲内に関数の先頭がある → 兄弟の先頭（範囲外・上）の列に縦に揃える。
--    単位は範囲外の a の 2 列（2 スペース）なので，本文も空白 2 列で組む（Tab にしない）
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
  local want = { "local function a()", "  return 1", "end", "", "local function b()", "  return 2", "end" }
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

-- C. 範囲内の 2 行が崩れている（幅 6・3 の空白）。範囲外の上下の行（2 列単位）と縦に揃える
do
  local out = run({
    "  local function a()",
    "      local x = 1",
    "  if x then",
    "      print(x)",
    "    end",
    "  end",
  }, 2, 3)
  local want = { "  local function a()", "    local x = 1", "    if x then", "      print(x)", "    end", "  end" }
  check(same(out, want), "C: 範囲内が縦に揃わない " .. show(out))
  check(not has_notice("ずれ", vim.log.levels.WARN), "C: ずれていないのに通知した")
end

-- C2. 範囲外の 1 行だけ，新しい列とずれている → 書き換えず，その 1 行を通知する
do
  local out = run({
    "  local function a()",
    "      local x = 1",
    "  if x then",
    "        print(x)",
    "    end",
    "  end",
  }, 2, 3)
  check(out[4] == "        print(x)", "C2: 範囲外の行を書き換えた")
  check(has_notice("範囲外の 1 行", vim.log.levels.WARN), "C2: ずれた 1 行が通知されない")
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

-- F. 外側の関数の中にある関数を揃える（親の本文の列から，2 列単位で組む）
do
  local out = run({
    "local function outer()",
    "  local a = 1",
    "      local function inner()",
    "        return 1",
    "      end",
    "end",
  }, 3, 5)
  local want = { "local function outer()", "  local a = 1", "  local function inner()", "    return 1", "  end", "end" }
  check(same(out, want), "F: 内側の関数が親の本文と縦に揃わない " .. show(out))
  check(not has_notice("ずれ", vim.log.levels.WARN), "F: ずれていないのに通知した")
end

-- F2. 1 階層の幅が 'tabstop' と同じ（4）なら Tab で揃える（範囲外の 2 行から単位 4 を判定）
do
  local out = run({
    "local function outer()",
    "    local a = 1",
    "        local function inner()",
    "            return 1",
    "        end",
    "end",
  }, 3, 5)
  local want = { "local function outer()", "    local a = 1", "\tlocal function inner()", "\t\treturn 1", "\tend", "end" }
  check(same(out, want), "F2: Tab で揃わない " .. show(out))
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

-- L. json（関数なし）: 範囲外の 2 列単位に縦に揃える。Tab にはしない
do
  local out = run({
    "{",
    '  "a": {',
    '      "b": 1,',
    '         "c": 2',
    "  }",
    "}",
  }, 3, 4, "json")
  local want = { "{", '  "a": {', '    "b": 1,', '    "c": 2', "  }", "}" }
  check(same(out, want), "L: json が縦に揃わない " .. show(out))
end

-- M. タブで書かれたコード: 空白だけの行は空にし，本文は Tab のまま
do
  local out = run({
    "local function a()",
    "\treturn 1",
    "   ",
    "end",
  }, 2, 3)
  check(same(out, { "local function a()", "\treturn 1", "", "end" }), "M: タブの本文・空行が崩れた " .. show(out))
end

-- N. 範囲の外に出ない（範囲の前後の行は一切変えない）
do
  local input = { "local function a()", "  x = 1", "      y = 2", "end" }
  local out = run(input, 2, 2)
  check(out[1] == input[1] and out[3] == input[3] and out[4] == input[4], "N: 範囲外の行が変わった " .. show(out))
end

-- O. bash: 4 スペースの本文は Tab になる
do
  local out = run({ "f() {", "    echo 1", "      echo 2", "}" }, 2, 3, "bash")
  check(same(out, { "f() {", "\techo 1", "\techo 2", "}" }), "O: bash の本文が Tab にならない " .. show(out))
end

-- P. bash のヒアドキュメント: 本文も終端の EOF も一切変えない（終端は行頭でないと終わらない）
do
  local input = { "f() {", "  cat <<EOF", "    raw   text", "EOF", "      echo done", "}" }
  local out = run(input, 2, 6, "bash")
  check(out[3] == "    raw   text", "P: ヒアドキュメントの本文が変わった " .. show(out))
  check(out[4] == "EOF", "P: ヒアドキュメントの終端が変わった " .. show(out))
  check(out[5] == "  echo done", "P: 本文の後の行が揃わない " .. show(out))
end

if #failures > 0 then
  io.stderr:write(("FAILED %d/%d\n"):format(#failures, checks))
  for _, message in ipairs(failures) do
    io.stderr:write("  - " .. message .. "\n")
  end
  os.exit(1)
end
print(("OK %d checks"):format(checks))
