-- Run with: nvim --clean --headless -i NONE -l tests/string-words.lua
-- 文字列の中の補完（config/cmp_string_words.lua）の判定と、候補の集め方を確かめる。
-- 実際に打ったときの動きは tests/completion.lua で見る。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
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

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  vim.cmd("cquit 1")
end
io.stdout:write(string.format("string-words: %d checks passed\n", checks))
