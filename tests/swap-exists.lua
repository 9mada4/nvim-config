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

-- PID のプログラム名。本物のプロセスで確かめる（Mac は ps、Windows は Neovim の API を使う）
check(swap.process_is_vim(vim.fn.getpid()) == true, "this nvim is a vim")
local other = vim.system(vim.fn.has("win32") == 1 and { "cmd.exe" } or { "cat" }, { stdin = true })
check(swap.process_is_vim(other.pid) == false, "another program is not a vim")
other:kill(15)
other:wait()

-- おすすめ
local function key_of(state, newer)
  return swap.plan(state, info(), newer).key
end
check(key_of("stale_clean", false) == "d", "unchanged stale swap: delete")
check(key_of("stale_clean", true) == "d", "unchanged stale swap, newer file: delete")
check(key_of("stale_dirty", false) == "r", "stale swap with changes: recover")
check(key_of("stale_dirty", true) == "o", "file newer than swap: read-only")
check(key_of("alive", false) == "o", "running nvim: read-only")
check(key_of("foreign", false) == "o", "other host: read-only")
check(key_of("unreadable", false) == "o", "unreadable: read-only")

local function offers(state, key)
  for _, label in ipairs(swap.choices(state)) do
    if label:sub(1, 2):lower() == "&" .. key then
      return true
    end
  end
  return false
end
for _, state in ipairs(STATES) do
  for _, newer in ipairs({ true, false }) do
    local plan = swap.plan(state, info(), newer)
    local name = state .. (newer and " (newer)" or "")
    check(offers(state, plan.key), name .. ": the input offers the recommended key")
    check(plan.advice:find(" " .. plan.key .. " でOKです", 1, true) ~= nil, name .. ": advice names the key")
  end
end
check(not offers("alive", "d"), "running nvim: no delete, like Neovim")

-- 入力欄で緑にするところ。noice が出す行と同じ文字で確かめる
local ROW = " [O]pen Read-Only, (E)dit anyway, (R)ecover, (D)elete it, (Q)uit, (A)bort: "
local function green(line, state, key)
  local from, to = swap.key_range(line, swap.choices(state), key)
  return from and line:sub(from + 1, to)
end
check(green(ROW, "stale_clean", "d") == "(D)", "green: only the delete key")
check(green(ROW, "stale_dirty", "r") == "(R)", "green: only the recover key")
check(green(ROW, "foreign", "o") == "[O]", "green: only the read-only key")
check(green((ROW:gsub("%(D%)elete it, ", "")), "alive", "o") == "[O]", "green: running nvim")
check(green("local x = 1", "stale_clean", "d") == nil, "green: other lines stay as they are")

-- 入力欄の英語だけでは分からないので、d で変更が消えるときは警告に書く
local function warns_delete(state, dirty, newer)
  local notes = table.concat(swap.plan(state, info({ dirty = dirty }), newer).notes)
  return notes:find("変更は消えます", 1, true) ~= nil or notes:find("変更が消えます", 1, true) ~= nil
end
check(not warns_delete("stale_clean", 0, false), "nothing to lose")
check(warns_delete("stale_dirty", 1, false), "deleting loses the changes")
check(warns_delete("stale_dirty", 1, true), "newer file: deleting loses the changes")
check(warns_delete("foreign", 1, false), "other host: deleting loses the changes")
check(not warns_delete("foreign", 0, false), "other host, nothing to lose")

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
  local plan = swap.plan(state, info({ dirty = state == "stale_clean" and 0 or 1 }), true)
  local warning = swap.warning_lines(plan, long_file, info(), os.time(), true, 74)
  local texts, widest = text_of(warning)
  check(widest <= 76, state .. ": the warning fits in 80 columns (" .. widest .. ")")
  check(texts[1] == "本紙.tex", state .. ": shows the file name")
  check(vim.startswith(texts[2], "…"), state .. ": shortens a long directory from the left")
  check(highlighted(warning, "SwapExistsAdviceKey") == plan.key, state .. ": the warning marks the key green")
end

-- swap の持ち主。Windows ではユーザー名が 0 になるので、PC の名前だけを出す
local function owner_line(user)
  local plan = swap.plan("stale_clean", info(), false)
  local texts = text_of(swap.warning_lines(plan, "/tmp/a.txt", info({ user = user }), os.time(), false, 70))
  return texts[#texts]
end
check(vim.endswith(owner_line("Kuma"), "(Kuma@kumada4)"), "owner: " .. owner_line("Kuma"))
check(vim.endswith(owner_line("0"), "(kumada4)"), "owner without a name: " .. owner_line("0"))

-- 入力欄。標準の画面と同じ選択肢を confirm() に渡す
local original_confirm = vim.fn.confirm
local asked
local function answer(state, warning_keys, index)
  asked = nil
  vim.fn.confirm = function(msg, choices, default)
    asked = { msg = msg, choices = choices, default = default }
    return index
  end
  local plan = swap.plan(state, info({ dirty = state == "stale_clean" and 0 or 1 }), false)
  vim.api.nvim_feedkeys(vim.keycode(warning_keys), "t", false)
  local choice = swap.ask(state, plan, swap.warning_lines(plan, "/tmp/a.txt", info(), os.time(), false, 70))
  vim.fn.confirm = original_confirm
  return choice
end
local ALL = "&Open Read-Only\n&Edit anyway\n&Recover\n&Delete it\n&Quit\n&Abort"
for _, state in ipairs(STATES) do
  -- 番号から swapchoice への対応。alive は Delete it が抜けるので 1 つずれる
  local keys = state == "alive" and "oerqa" or "oerdqa"
  for i = 1, #keys do
    check(answer(state, "<CR>", i) == keys:sub(i, i), state .. ": choice " .. i .. " is " .. keys:sub(i, i))
  end
  check(asked.choices == (state == "alive" and ALL:gsub("&Delete it\n", "") or ALL), state .. ": same choices as Neovim")
  check(asked.default == 1, state .. ": Enter is read-only, like Neovim")
  check(asked.msg == "", state .. ": no message, so noice shows the yellow input")
end
check(answer("stale_clean", "do<CR>", 4) == "d", "other keys on the warning are ignored")
-- Esc はどちらの画面でも「開かずにやめる」
check(answer("stale_clean", "<Esc>", 4) == "q" and asked == nil, "Esc on the warning")
check(answer("stale_clean", "<CR>", 0) == "q", "Esc on the input")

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
