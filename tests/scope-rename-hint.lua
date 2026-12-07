-- Run with: nvim --clean --headless -i NONE -l tests/scope-rename-hint.lua
-- 宣言の名前を打ち直したときに、同じスコープの残りを変える提案が出るかを確かめる。
-- nvim-treesitter（locals クエリ）と lua パーサーが入っている必要がある。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site")
vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/lazy/nvim-treesitter/runtime")
assert(vim.treesitter.query.get("lua", "locals"), "lua locals query / parser not found")

local hint = require("config.scope_rename_hint")
local state = vim.fn.tempname()
hint._state_path(state)
hint.setup()

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

local buf = vim.api.nvim_get_current_buf()
vim.bo[buf].filetype = "lua"

local function reset(lines)
  vim.cmd("silent! %bwipeout!")
  buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].filetype = "lua"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
end

local function keys(seq)
  vim.api.nvim_feedkeys(vim.keycode(seq), "x", false)
  vim.wait(30, function() return false end)
end

local function popup()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      return win, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
    end
  end
end

local function lines()
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

-- 1. for のループ変数を ciw で変える → 提案 → Tab → y で残りを変える
reset({
  "local function f(t, n)",
  "  for i = 1, n do",
  "    print(t[i], t.i, { i = i })",
  "    for i = 1, 2 do print(i) end",
  "  end",
  "  return i",
  "end",
})
vim.api.nvim_win_set_cursor(0, { 2, 6 })
keys("ciwidx<Esc>")
local win, text = popup()
check(win ~= nil, "hint appears after renaming the loop variable")
check(text and text[1]:find("i → idx", 1, true) and text[1]:find("2 箇所", 1, true),
  "hint counts only same-scope uses (not t.i, {i=}, shadowed inner loop, outside): " .. vim.inspect(text))
check(vim.api.nvim_get_current_win() ~= win, "hint does not steal focus")
keys("<Tab>")
check(vim.api.nvim_get_current_win() == win, "Tab focuses the menu")
keys("y")
check(vim.deep_equal(lines(), {
  "local function f(t, n)",
  "  for idx = 1, n do",
  "    print(t[idx], t.i, { i = idx })",
  "    for i = 1, 2 do print(i) end",
  "  end",
  "  return i",
  "end",
}), "y renames only the remaining uses: " .. vim.inspect(lines()))
check(popup() == nil, "menu closes after applying")
keys("u")
check(lines()[3] == "    print(t[i], t.i, { i = i })" and lines()[2] == "  for idx = 1, n do",
  "u undoes the follow-up rename separately: " .. vim.inspect(lines()))

-- 2. 引数を a で付け足して変える → Esc で閉じると何も変わらない
reset({ "local function g(name)", "  return name .. name", "end" })
vim.api.nvim_win_set_cursor(0, { 1, 20 })
keys("a_s<Esc>")
win, text = popup()
check(win ~= nil and text[1]:find("name → name_s", 1, true), "appending to a parameter triggers: " .. vim.inspect(text))
keys("<Esc>")
check(popup() == nil, "Esc closes the hint")
check(lines()[2] == "  return name .. name", "Esc leaves the uses unchanged")
check(vim.fn.maparg("<Tab>", "n") == "", "temporary Tab mapping is removed")

-- 3. 使用箇所（宣言でない）を変えても出ない
reset({ "local x = 1", "print(x)", "print(x)" })
vim.api.nvim_win_set_cursor(0, { 2, 6 })
keys("ciwy<Esc>")
check(popup() == nil, "renaming a use does not trigger")

-- 4. viw → c でも出る。カーソルが範囲外に出ると消える
reset({ "local count = 0", "count = count + 1", "", "", "print(count)", "local z = 1", "print(z)" })
vim.api.nvim_win_set_cursor(0, { 1, 7 })
keys("viwctotal<Esc>")
win, text = popup()
check(win ~= nil and text[1]:find("3 箇所", 1, true), "visual change triggers and counts plain assignments: " .. vim.inspect(text))
keys("j")
check(popup() ~= nil, "moving inside the range keeps the hint")
vim.api.nvim_win_set_cursor(0, { 7, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
check(popup() == nil, "leaving the range closes the hint")

-- 5. 既にある名前に変えると注意が出る
reset({ "local function h(a, b)", "  return a + b", "end" })
vim.api.nvim_win_set_cursor(0, { 1, 17 })
keys("ciwb<Esc>")
win, text = popup()
check(win ~= nil and text[1]:find("b は使用中", 1, true), "collision warning: " .. vim.inspect(text))
keys("<Esc>")

-- 6. メニューから 1時間オフ → 次は出ない → :RenameHint on で再開
reset({ "for k, v in pairs({}) do", "  print(k, v)", "end" })
vim.api.nvim_win_set_cursor(0, { 1, 4 })
keys("ciwkey<Esc>")
check(popup() ~= nil, "hint before muting")
keys("<Tab>1")
check(popup() == nil, "mute closes the menu")
check(hint.is_muted(), "1 mutes")
vim.api.nvim_win_set_cursor(0, { 1, 9 })
keys("ciwvalue<Esc>")
check(popup() == nil, "no hint while muted")
local saved = vim.json.decode(table.concat(vim.fn.readfile(state), ""))
check(math.abs(saved.muted_until - (os.time() + 3600)) <= 5, "mute lasts one hour")
vim.cmd("RenameHint on")
check(not hint.is_muted(), ":RenameHint on resumes")
vim.cmd("RenameHint today")
local now = os.date("*t")
check(hint.is_muted(), "today mutes")
saved = vim.json.decode(table.concat(vim.fn.readfile(state), ""))
check(os.date("*t", saved.muted_until).hour == 0 and saved.muted_until > os.time()
  and saved.muted_until - os.time() <= 86400 and os.date("*t", saved.muted_until - 1).day == now.day,
  "today lasts until midnight")
vim.cmd("RenameHint on")

-- 7. 同じスコープで既に宣言済みの名前の再宣言は対象外
reset({ "local x = 1", "local x = 2", "print(x)" })
vim.api.nvim_win_set_cursor(0, { 2, 6 })
keys("ciwy<Esc>")
check(popup() == nil, "redeclaration does not trigger")

-- 8. パーサーのないバッファでは何もしない
reset({ "foo bar foo" })
vim.bo[buf].filetype = "text"
vim.api.nvim_win_set_cursor(0, { 1, 0 })
keys("ciwbaz<Esc>")
check(popup() == nil, "no parser, no hint")

-- 9. s で置換ポップアップを開き、ひとつずつ選ぶ（スコープ外・フィールドは候補に出ない）
reset({
  "local function f(t, n)",
  "  for i = 1, n do",
  "    print(t[i], t.i, { i = i })",
  "  end",
  "  return i",
  "end",
})
vim.api.nvim_win_set_cursor(0, { 2, 6 })
keys("ciwidx<Esc>")
keys("<Tab>s")
local preview_win
for _, w in ipairs(vim.api.nvim_list_wins()) do
  local title = vim.api.nvim_win_get_config(w).title
  if type(title) == "table" and title[1][1] == " 変更プレビュー " then
    preview_win = w
  end
end
check(preview_win ~= nil and vim.api.nvim_get_current_win() == preview_win, "s opens the replace popup focused on the preview")
local preview = preview_win and vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(preview_win), 0, -1, false) or {}
check(preview[1] and preview[1]:find("2 件一致", 1, true) and preview[1]:find("同じスコープ", 1, true),
  "replace popup lists only the scoped uses: " .. vim.inspect(preview[1]))
keys("ny")
check(lines()[3] == "    print(t[i], t.i, { i = idx })", "n skips, y replaces one: " .. vim.inspect(lines()[3]))
keys("u")
check(lines()[3] == "    print(t[i], t.i, { i = i })", "u in the popup restores it")
keys("ka")
check(lines()[3] == "    print(t[idx], t.i, { i = idx })" and lines()[5] == "  return i",
  "a replaces the rest of the scope only: " .. vim.inspect(lines()))
keys("q")
local scope_ns = vim.api.nvim_get_namespaces().scope_rename_hint
check(#vim.api.nvim_buf_get_extmarks(buf, scope_ns, 0, -1, {}) == 0, "marks are cleaned up after closing")

os.remove(state)
if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  os.exit(1)
end
print(string.format("scope-rename-hint: %d checks passed", checks))
