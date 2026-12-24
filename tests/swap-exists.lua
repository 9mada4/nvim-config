-- Run with: nvim --clean --headless -i NONE -l tests/swap-exists.lua
-- swap ファイルが見つかったときの警告と入力欄（lua/config/swap_exists.lua）を確かめる。
-- 状況の分け方、おすすめ、キーの受け取り方を見る。本物の画面は手元の nvim で確かめる。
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

local STATES = { "unreadable", "alive", "foreign", "stale_clean", "stale_dirty" }

-- 調べるものを差し替えた ctx。alive と is_vim は true / false / nil（確かめられない）
local function ctx(alive, is_vim, own_swap)
  return {
    host = "kumada4",
    own_swap = own_swap or false,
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
local function expect(state, fields, context, message)
  local got = swap.classify(fields and info(fields), context)
  check(got == state, message .. ": " .. got)
end
expect("unreadable", { error = "Cannot open file" }, ctx(false), "unreadable swap")
expect("unreadable", nil, ctx(false), "no info")
expect("stale_clean", { pid = 0 }, ctx(true, true), "pid 0: the owner is gone")
expect("stale_dirty", { pid = 0, dirty = 1 }, ctx(true, true), "pid 0 with changes")
expect("alive", {}, ctx(true, true), "running nvim")
expect("alive", { dirty = 1 }, ctx(true, true), "running nvim with changes")
expect("alive", {}, ctx(true, nil), "running, cannot tell the program")
expect("alive", {}, ctx(nil, nil), "cannot tell if running")
expect("stale_clean", {}, ctx(false), "dead and unchanged")
expect("stale_dirty", { dirty = 1 }, ctx(false), "dead with changes")
expect("stale_dirty", { dirty = 1 }, ctx(true, false), "pid reused by another program")
-- 「.local」の有無や大文字小文字が違っても同じ PC
expect("stale_clean", { host = "kumada4.local" }, ctx(false), "kumada4.local is kumada4")
expect("stale_clean", { host = "KUMADA4" }, ctx(false), "host compare ignores case")
expect("foreign", { host = "Nlab28" }, ctx(false), "other host")
expect("foreign", { host = "Nlab28", pid = 0 }, ctx(false), "other host: pid means nothing here")
-- この PC の swap 置き場にあれば、ホスト名が変わっていても同じ PC（Mac はネットワークで変わる）
expect("stale_clean", { host = "MacBookAir", pid = 0 }, ctx(false, nil, true), "own swap dir, renamed host")
expect("stale_dirty", { host = "MacBookAir", pid = 0, dirty = 1 }, ctx(false, nil, true), "own swap dir with changes")
expect("alive", { host = "MacBookAir" }, ctx(true, true, true), "own swap dir, still running")

-- おすすめ
local function option_of(plan, key)
  for _, option in ipairs(plan.options) do
    if option.key == key then
      return option
    end
  end
end
local function default_of(state, newer)
  local plan = swap.plan(state, info(), newer)
  return option_of(plan, plan.default)
end
check(default_of("stale_clean", false).choice == "d", "unchanged stale swap: delete")
check(default_of("stale_clean", true).choice == "d", "unchanged stale swap, newer file: delete")
check(default_of("stale_dirty", false).choice == "r", "stale swap with changes: recover")
check(default_of("stale_dirty", true).choice == "o", "file newer than swap: read-only")
check(default_of("alive", false).choice == "o", "running nvim: read-only")
check(default_of("foreign", false).choice == "o", "other host: read-only")
check(default_of("unreadable", false).choice == "o", "unreadable: read-only")

for _, state in ipairs(STATES) do
  for _, newer in ipairs({ true, false }) do
    local plan = swap.plan(state, info(), newer)
    local name = state .. (newer and " (newer)" or "")
    local default = option_of(plan, plan.default)
    check(default ~= nil, name .. ": the recommendation is one of the choices")
    check(option_of(plan, "q") ~= nil, name .. ": can always quit")
    check(plan.advice:find(" " .. plan.default .. " でOKです", 1, true) ~= nil, name .. ": advice names the key")
  end
end
-- 保存していない変更が消えるときは、選択肢の文字で分かるようにする
local function delete_label(state, dirty)
  return option_of(swap.plan(state, info({ dirty = dirty }), false), "d").label
end
check(delete_label("stale_clean", 0) == "swap を消す", "nothing to lose")
check(delete_label("stale_dirty", 1) == "変更ごと消す", "deleting loses the changes")
check(delete_label("foreign", 1) == "変更ごと消す", "other host: deleting loses the changes")
check(not option_of(swap.plan("alive", info(), false), "d"), "running nvim: no delete")
check(not option_of(swap.plan("stale_dirty", info(), false), "e"), "stale: no edit-anyway")

-- 表示
local function text_of(lines)
  local texts, widest = {}, 0
  for i, line in ipairs(lines) do
    local text = ""
    for _, segment in ipairs(line) do
      text = text .. segment[1]
    end
    texts[i] = text
    widest = math.max(widest, vim.fn.strdisplaywidth(text))
  end
  return texts, widest
end
local function highlighted(lines, hl)
  local found = {}
  for _, line in ipairs(lines) do
    for _, segment in ipairs(line) do
      if segment[2] == hl then
        found[#found + 1] = vim.trim(segment[1])
      end
    end
  end
  return table.concat(found, ",")
end
local long_file = "/Users/Kuma/GitHub/報告書/とても長いディレクトリ名のフォルダ/とても長いディレクトリ名のフォルダ/本紙.tex"
for _, state in ipairs(STATES) do
  -- 選択肢がいちばん長くなるのは、保存していない変更があるとき
  local plan = swap.plan(state, info({ dirty = state == "stale_clean" and 0 or 1 }), true)
  local warning = swap.warning_lines(plan, long_file, info(), os.time(), true, 74)
  local texts, widest = text_of(warning)
  check(widest <= 76, state .. ": the warning fits in 80 columns (" .. widest .. ")")
  check(texts[1] == "本紙.tex", state .. ": shows the file name")
  check(vim.startswith(texts[2], "…"), state .. ": shortens a long directory from the left")
  check(highlighted(warning, "SwapExistsAdviceKey") == plan.default, state .. ": the warning marks the key green")
end

-- 入力欄に渡す文字。Neogit の確認と同じ形で、80 桁の画面に収まる
local original_input = vim.fn.input
local prompts, answers = {}, {}
vim.fn.input = function(opts)
  prompts[#prompts + 1] = opts.prompt
  local answer = table.remove(answers, 1)
  return answer == "<Esc>" and opts.cancelreturn or answer
end

-- warning_keys は警告で押すキー、... は入力欄で打つ文字（"" は何も打たずに Enter）
local function answer(state, dirty, warning_keys, ...)
  local plan = swap.plan(state, info({ dirty = dirty }), false)
  prompts, answers = {}, { ... }
  vim.api.nvim_feedkeys(vim.keycode(warning_keys), "t", false)
  local choice = swap.ask(plan, swap.warning_lines(plan, "/tmp/a.txt", info(), os.time(), false, 70))
  check(#answers == 0, state .. ": reads every answer")
  return choice, plan
end
for _, state in ipairs(STATES) do
  local choice, plan = answer(state, state == "stale_clean" and 0 or 1, "<CR>", "")
  check(choice == option_of(plan, plan.default).choice, state .. ": Enter on both takes the recommendation")
  local rows = vim.split(prompts[1], "\n")
  -- noice の枠と余白（4 桁）と、打つ 1 文字の分を引く
  check(#rows == 2 and vim.fn.strdisplaywidth(rows[2]) <= 75, state .. ": the choices fit in 80 columns")
  check(vim.endswith(rows[2], "[" .. plan.default .. "] "), state .. ": ends with the default key: " .. rows[2])
end

check(answer("stale_clean", 0, "<CR>", "") == "d", "safe case: Enter twice deletes")
check(prompts[1] == "どう開きますか？\n(d)swap を消す / (o)読み取り専用 / (q)やめる [d] ", "prompt: " .. prompts[1])
check(answer("stale_dirty", 1, "<CR>", "o") == "o", "type a key, then Enter")
check(answer("stale_dirty", 1, "<CR>", "D") == "d", "upper case is accepted")
check(answer("stale_dirty", 1, "<CR>", "x", "") == "r", "asks again for a key that is not offered")
check(answer("alive", 0, "<CR>", "d", "") == "o", "delete is not offered while another nvim runs")
check(answer("stale_clean", 0, "do<CR>", "") == "d", "other keys on the warning are ignored")
-- Esc はどちらの画面でも「開かずにやめる」。おすすめを選んだことにはしない
check(answer("stale_clean", 0, "<Esc>") == "q" and #prompts == 0, "Esc on the warning")
check(answer("stale_clean", 0, "<CR>", "<Esc>") == "q", "Esc on the input")
vim.fn.input = original_input

local floats = 0
for _, win in ipairs(vim.api.nvim_list_wins()) do
  if vim.api.nvim_win_get_config(win).relative ~= "" then
    floats = floats + 1
  end
end
check(floats == 0, "the warning closes after an answer")

-- 標準の「W325 を出してそのまま編集する」は外す
check(#vim.api.nvim_get_autocmds({ event = "SwapExists" }) > 0, "Neovim has a default SwapExists handler")
swap.setup()
local groups = {}
for _, autocmd in ipairs(vim.api.nvim_get_autocmds({ event = "SwapExists" })) do
  groups[#groups + 1] = autocmd.group_name
end
check(table.concat(groups, ",") == "swap_exists_ja", "only our handler stays: " .. table.concat(groups, ","))

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  os.exit(1)
end
print(string.format("swap-exists: %d checks passed", checks))
