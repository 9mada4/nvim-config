-- Run with: nvim --clean --headless -i NONE -l tests/string-words.lua
-- 文字列の中の補完（config/cmp_string_words.lua）を、nvim-autopairs・nvim-cmp と一緒に確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
local lazy = vim.fn.stdpath("data") .. "/lazy/"
for _, plugin in ipairs({ "nvim-autopairs", "nvim-cmp", "LuaSnip" }) do
  assert(vim.uv.fs_stat(lazy .. plugin), plugin .. " is not installed in " .. lazy)
  vim.opt.runtimepath:prepend(lazy .. plugin)
end
vim.cmd("runtime! plugin/cmp.lua")
vim.cmd("filetype on")

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

local words = require("config.cmp_string_words")

-- 文字列の中かどうか
local context_cases = {
  { 'family["Ea', "python", "# %s", "Ea" },
  { "family['", "python", "# %s", "" },
  { 'x = "a\\"b', "python", "# %s", 'a\\"b' },
  { 'x = "done" + y', "python", "# %s", nil },
  { '"""docstring', "python", "# %s", nil },
  { '"""one""" + "tw', "python", "# %s", "tw" },
  { "# don't", "python", "# %s", nil },
  { 'x = 1  # "comment', "python", "# %s", nil },
  { 'local s = "a" -- "c', "lua", "-- %s", nil },
  { 'require("config.cm', "lua", "-- %s", "config.cm" },
  { "fn f<'a>(x: &'a str", "rust", "// %s", nil },
  { 'He said "hel', "markdown", "<!-- %s -->", nil },
  { "run `npm ins", "markdown", "<!-- %s -->", "npm ins" },
  { "const s = `${na", "javascript", "// %s", "${na" },
}
for _, case in ipairs(context_cases) do
  local context = words.context(case[1], case[2], case[3])
  local content = context and context.content or nil
  check(content == case[4], string.format("context %s %q: expected %s, got %s", case[2], case[1], tostring(case[4]), tostring(content)))
end

-- 引用符を開いた直後に一覧を出す位置
local function opens(before)
  local context = assert(words.context(before, "python", "# %s"))
  return words.wants_list_on_open(before, context, "python")
end
check(opens('family["') == true, 'list on open: x["')
check(opens("d.get('") == true, "list on open: d.get('")
check(opens('print("') == false, 'no list on open: print("')
check(opens('pd.read_csv(p, encoding="') == true, 'list on open: encoding="')
check(opens("open(p, encoding = '") == true, "list on open: encoding = '")
check(opens('f(myencoding="') == false, 'no list on open: myencoding="')

-- 候補の集め方
vim.cmd("enew!")
vim.bo.filetype = "python"
vim.bo.commentstring = "# %s"
vim.api.nvim_buf_set_lines(0, 0, -1, false, {
  'FAMILY = {"A": 1.0, "Ea_J_mol": 2.0, "note": "has space here"}',
  '"""docstring_word_only"""',
  "def rate(family, temperature_K):",
  '    return family["Ea"]',
})
local strings, identifiers = words.candidates(0, 4, #'    return family["Ea')
local set = {}
for _, w in ipairs(strings) do
  set[w] = "string"
end
for _, w in ipairs(identifiers) do
  set[w] = set[w] or "word"
end
check(set["A"] == "string", "candidate: single-char key A")
check(set["Ea_J_mol"] == "string", "candidate: Ea_J_mol")
check(set["note"] == "string", "candidate: note")
check(set["has space here"] == nil, "no candidate: string with spaces")
check(set["docstring_word_only"] == "word", "triple-quoted contents are not string candidates")
check(set["temperature_K"] == "word", "candidate: identifier temperature_K")
check(set["Ea"] == nil, "the string being typed is not a candidate")

-- 実際に打ったとき（autopairs + cmp）
require("plugins.editor.autopairs")[1].config()
for _, name in ipairs({ "config.cmp_html_tag_pairs", "config.cmp_tex_commands" }) do
  package.loaded[name] = { register = function() end, is_reference_context = function() return false end }
end
require("plugins.coding.cmp")[1].config()
local cmp = require("cmp")

local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, false, true)
end

local result
-- headless の feedkeys では TextChangedI が飛ばないので、打ち終わりで手で起こす（cmp の自動表示の経路）
-- cmp は「前回の TextChangedI から 1 列だけ進んだ」ときに自動で開くので、1 列手前でも 1 回起こしておく
_G.string_words_open = function()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  vim.api.nvim_win_set_cursor(0, { row, col - 1 })
  vim.api.nvim_exec_autocmds("TextChangedI", {})
  vim.api.nvim_win_set_cursor(0, { row, col })
  vim.api.nvim_exec_autocmds("TextChangedI", {})
  vim.wait(1500, function()
    return cmp.visible()
  end, 20)
end
_G.string_words_confirm = function()
  cmp.confirm({ select = true })
end
_G.string_words_capture = function()
  vim.wait(1500, function()
    return cmp.visible()
  end, 20)
  local labels = {}
  if cmp.visible() then
    for _, entry in ipairs(cmp.get_entries()) do
      labels[#labels + 1] = entry:get_completion_item().label
    end
  end
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local line = vim.api.nvim_get_current_line()
  result = { visible = cmp.visible(), labels = labels, line = line:sub(1, col) .. "|" .. line:sub(col + 1) }
end

local function type_in(filetype, lines, keys)
  vim.cmd("enew!")
  vim.bo.filetype = filetype
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { #lines, 0 })
  vim.cmd("doautocmd BufEnter")
  result = nil
  vim.api.nvim_feedkeys(termcodes("A" .. keys:gsub("<Open>", "<Cmd>lua string_words_open()<CR>") .. "<Cmd>lua string_words_capture()<CR><C-e><Esc>"), "mtx", false)
  return result
end

local python = {
  'FAMILY = {"A": 1.0, "Ea_J_mol": 2.0}',
  "def rate(family, temperature_K):",
  "    return family",
}

local r = type_in("python", python, '["Ea<Open>')
check(r.line == '    return family["Ea|"]', "typing keeps autopairs: " .. r.line)
check(r.visible and r.labels[1] == "Ea_J_mol", "x[\"Ea → Ea_J_mol first, got " .. vim.inspect(r.labels))

r = type_in("python", python, '["<Open>')
check(r.visible and vim.tbl_contains(r.labels, "A") and vim.tbl_contains(r.labels, "Ea_J_mol"), 'x[" opens the list, got ' .. vim.inspect(r.labels))

-- 確定（<CR>）は cmp が feedkeys で入れるため headless の 1 回の feedkeys では順序が崩れるので、ここでは見ない
r = type_in("python", python, ' + temp<Open>')
check(not vim.tbl_contains(r.labels, "temperature_K"), "no buffer words outside strings, got " .. vim.inspect(r.labels))

r = type_in("python", python, '  # "Ea<Open>')
check(not r.visible, "nothing in comments, got " .. vim.inspect(r.labels))

r = type_in("python", { "x = 1", 'def f():', "    " }, '"""Ea<Open>')
check(not r.visible, "nothing in docstrings, got " .. vim.inspect(r.labels))

r = type_in("python", python, '; print("value is too hi<Open>')
check(not r.visible, "nothing in sentence-like strings, got " .. vim.inspect(r.labels))

r = type_in("python", python, '; print("<Open>')
check(not r.visible, "no list right after an ordinary opening quote")

r = type_in("python", { "import pandas as pd", "df = pd.read_csv(p, " }, 'encoding="<Open>')
check(r.visible and r.labels[1] == "utf-8" and vim.tbl_contains(r.labels, "cp932"), 'encoding=" lists encodings, got ' .. vim.inspect(r.labels))

r = type_in("python", { "f = open(p, " }, 'encoding="utf<Open>')
check(r.visible and r.labels[1] == "utf-8" and vim.tbl_contains(r.labels, "utf-8-sig"), 'encoding="utf → utf-8 first, got ' .. vim.inspect(r.labels))

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  vim.cmd("cquit 1")
end
io.stdout:write(string.format("string-words: %d checks passed\n", checks))
