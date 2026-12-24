-- Run with: nvim --clean --headless -i NONE -l tests/swap-exists.lua
-- swap ファイルが見つかったときのダイアログ（lua/config/swap_exists.lua）を確かめる。
-- 状況の分け方、Enter の既定、キーの受け取り方を見る。本物の画面は手元の nvim で確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path

local swap = require("config.swap_exists")

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

-- 調べるものを差し替えた ctx。alive は pid → true/false/nil、is_vim は pid → true/false/nil
local function ctx(alive, is_vim)
  return {
    pid = 100,
    host = "kumada4",
    alive = function()
      return alive
    end,
    is_vim = function()
      return is_vim
    end,
  }
end

local function info(fields)
  return vim.tbl_extend("force", { pid = 200, user = "Kuma", host = "kumada4", dirty = 0 }, fields or {})
end

-- 状況の分け方
check(swap.classify({ error = "Cannot open file" }, ctx(false)) == "unreadable", "unreadable swap")
check(swap.classify(nil, ctx(false)) == "unreadable", "no info")
check(swap.classify(info({ pid = 100 }), ctx(true, true)) == "self", "own pid is self")
check(swap.classify(info({ pid = 0 }), ctx(true, true)) == "stale_clean", "pid 0 is an exited nvim")
check(swap.classify(info({ pid = 0, dirty = 1 }), ctx(true, true)) == "stale_dirty", "pid 0 with changes")
check(swap.classify(info(), ctx(true, true)) == "alive", "running nvim")
check(swap.classify(info(), ctx(true, nil)) == "alive", "running, cannot tell the program")
check(swap.classify(info(), ctx(nil)) == "alive", "cannot tell if running => treated as alive")
check(swap.classify(info(), ctx(false)) == "stale_clean", "dead and unchanged")
check(swap.classify(info({ dirty = 1 }), ctx(false)) == "stale_dirty", "dead with changes")
check(swap.classify(info({ dirty = 1 }), ctx(true, false)) == "stale_dirty", "pid reused by another program")
-- 「.local」の有無でホスト名が揺れても同じ PC として扱う
check(swap.classify(info({ host = "kumada4.local" }), ctx(false)) == "stale_clean", "kumada4.local is kumada4")
check(swap.classify(info({ host = "KUMADA4" }), ctx(false)) == "stale_clean", "host compare ignores case")
check(swap.classify(info({ host = "Nlab28" }), ctx(false)) == "foreign", "other host")
check(swap.classify(info({ host = "Nlab28", pid = 100 }), ctx(false)) == "foreign", "same pid on another host")

-- Enter の既定: 変更が消える d / e は、どの状況でも既定にしない
local function default_of(state, newer)
  local plan = swap.plan(state, info(), newer)
  for _, option in ipairs(plan.options) do
    if option.key == plan.default then
      return option
    end
  end
end
for _, state in ipairs({ "unreadable", "self", "alive", "foreign", "stale_clean", "stale_dirty" }) do
  for _, newer in ipairs({ true, false }) do
    local default = default_of(state, newer)
    check(default ~= nil, state .. ": default is one of the options")
    if state ~= "stale_clean" then
      check(default and default.choice ~= "d" and default.choice ~= "e", state .. ": default never loses changes")
    end
  end
end
check(default_of("stale_clean", false).choice == "d", "unchanged stale swap: Enter deletes it")
check(default_of("stale_dirty", false).choice == "r", "stale swap with changes: Enter recovers")
check(default_of("stale_dirty", true).choice == "o", "file newer than swap: Enter opens read-only")
check(default_of("alive", false).choice == "o", "running nvim: Enter opens read-only")
check(default_of("foreign", false).choice == "o", "other host: Enter opens read-only")
check(default_of("unreadable", nil).choice == "o", "unreadable: Enter opens read-only")

-- 同時編集になる e は、動いている nvim があるときと別 PC のときだけ。消す d は動いている nvim のときは出さない
local function has(state, key)
  for _, option in ipairs(swap.plan(state, info(), false).options) do
    if option.key == key then
      return true
    end
  end
  return false
end
check(has("alive", "e") and not has("alive", "d"), "running nvim: no delete")
check(has("self", "e") and not has("self", "d"), "own nvim: no delete")
check(not has("stale_clean", "e") and not has("stale_dirty", "e"), "stale: no edit-anyway")
for _, state in ipairs({ "unreadable", "self", "alive", "foreign", "stale_clean", "stale_dirty" }) do
  check(has(state, "q"), state .. ": can always quit")
end

-- 表示: 最も長い行でも、画面の幅 (80 桁) に収まる
local long_file = "/Users/Kuma/GitHub/報告書/pe-pp-pyrolysis-tio2/とても長いディレクトリ名/とても長いファイル名のレポート.tex"
for _, state in ipairs({ "unreadable", "self", "alive", "foreign", "stale_clean", "stale_dirty" }) do
  local plan = swap.plan(state, info({ host = "とても長いホスト名.example.com" }), true)
  local lines = swap.render(plan, long_file, info(), os.time(), true, 74)
  local widest = 0
  for _, line in ipairs(lines) do
    widest = math.max(widest, vim.fn.strdisplaywidth(line))
  end
  check(widest <= 76, state .. ": dialog fits in 80 columns (" .. widest .. ")")
  local text = table.concat(lines, "\n")
  check(text:find("Enter", 1, true) ~= nil, state .. ": shows which choice Enter takes")
  check(text:find("とても長いファイル名のレポート.tex", 1, true) ~= nil, state .. ": shows the file name")
end

-- キーの受け取り: 選択肢にないキーは無視、Enter は既定、Esc は q、大文字も受け付ける
local function answer(plan, keys)
  local lines, marks = swap.render(plan, "/tmp/a.txt", info(), os.time(), false, 70)
  vim.api.nvim_feedkeys(vim.keycode(keys), "t", false)
  local choice = swap.ask(plan, lines, marks)
  return choice
end
local stale = swap.plan("stale_dirty", info(), false)
check(answer(stale, "<CR>") == "r", "Enter takes the default")
check(answer(stale, "o") == "o", "o")
check(answer(stale, "D") == "d", "upper case d")
check(answer(stale, "<Esc>") == "q", "Esc quits")
check(answer(stale, "e<CR>") == "r", "a key that is not offered is ignored")
check(answer(swap.plan("alive", info(), false), "d<CR>") == "o", "delete is not offered while another nvim runs")
local floats = 0
for _, win in ipairs(vim.api.nvim_list_wins()) do
  if vim.api.nvim_win_get_config(win).relative ~= "" then
    floats = floats + 1
  end
end
check(floats == 0, "the dialog closes after an answer")

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  os.exit(1)
end
print(string.format("swap-exists: %d checks passed", checks))
