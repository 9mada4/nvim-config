-- Run with: nvim --clean --headless -i NONE -l tests/editing-pairs.lua
-- プラグイン更新（:Lazy update）のあとに実行して、quote_wrap / cmp_call_parens /
-- cmp_footer_hint / Tab 選択が nvim-autopairs・nvim-cmp と噛み合っているか確かめる。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path
local lazy = vim.fn.stdpath("data") .. "/lazy/"
for _, plugin in ipairs({ "nvim-autopairs", "nvim-cmp", "LuaSnip" }) do
  assert(vim.uv.fs_stat(lazy .. plugin), plugin .. " is not installed in " .. lazy)
  vim.opt.runtimepath:prepend(lazy .. plugin)
end
vim.cmd("runtime! plugin/cmp.lua") -- -l では plugin/ が読まれないので cmp のイベント登録を手で読む

vim.o.showmode = false
local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

require("plugins.editor.autopairs")[1].config()
-- cmp.lua の依存（cmp-nvim-lsp など）は読み込まずに、設定関数だけ動かす
for _, name in ipairs({ "config.cmp_html_tag_pairs", "config.cmp_tex_commands" }) do
  package.loaded[name] = { register = function() end, is_reference_context = function() return false end }
end
require("plugins.coding.cmp")[1].config()
local cmp = require("cmp")

local function termcodes(keys)
  return vim.api.nvim_replace_termcodes(keys, true, false, true)
end

local captured
_G.editing_pairs_capture = function()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local line = vim.api.nvim_get_current_line()
  captured = line:sub(1, col) .. "|" .. line:sub(col + 1)
end

---line の | の位置で挿入モードに入り keys を打った結果（カーソル位置を | で表す）。
local function type_keys(filetype, line, keys)
  vim.cmd("enew!")
  vim.bo.filetype = filetype
  local col = line:find("|", 1, true) - 1
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { (line:gsub("|", "", 1)) })
  vim.cmd("doautocmd BufEnter")
  local start = "i"
  if col >= #vim.api.nvim_get_current_line() then
    start = "A"
  else
    vim.api.nvim_win_set_cursor(0, { 1, col })
  end
  captured = nil
  vim.api.nvim_feedkeys(termcodes(start .. keys .. "<Cmd>lua editing_pairs_capture()<CR><Esc>"), "mtx", false)
  return captured
end

local quote_cases = {
  { "python", "x = |hello", '"', 'x = "|hello"' },
  { "python", "x = |hello", '""', 'x = ""|hello""' },
  { "python", "x = |hello", '"""', 'x = """|hello"""' },
  { "python", "x = |hello", '""""', 'x = """"|hello"""' },
  { "python", "print(|hello world)", '"', 'print("|hello world")' },
  { "python", "foo(|a, b)", '"', 'foo("|a, b")' },
  { "python", "foo(|bar(1), x) + 2", '"', 'foo("|bar(1), x") + 2' },
  { "python", "if x == |abc:", '"', 'if x == "|abc":' },
  { "python", "x = f|abc", '"', 'x = f"|abc"' },
  { "python", "x = |hello", '"<BS>', "x = |hello" },
  { "python", "x = |hello", '""<BS>', 'x = "|hello"' },
  { "python", "x = |hello", '"a', 'x = "a|hello"' },
  -- 包まないとき（autopairs の通常動作）
  { "python", "x = |", '"', 'x = "|"' },
  { "python", "x = |", '"""', 'x = """|"""' },
  { "python", "foo(|)", '"', 'foo("|")' },
  { "python", "he|llo", '"', 'he"|llo' },
  { "python", 'x = "ab |cd"', '"', 'x = "ab "|cd"' },
  { "python", 'x = |""', '"', 'x = "|""' },
  { "javascript", "f(|hello);", '"', 'f("|hello");' },
  -- バッククォート
  { "markdown", "run |npm install now", "`", "run `|npm install now`" },
  { "markdown", "|code", "```", "```|code```" },
  { "markdown", "|", "```", "```|```" },
  -- 「 『
  { "markdown", "彼は|こんにちはと言った。", "「", "彼は「|こんにちはと言った」。" },
  { "markdown", "|本当？", "『", "『|本当？』" },
  { "markdown", "彼は|こんにちは", "「<BS>", "彼は|こんにちは" },
  { "markdown", "彼は|", "「", "彼は「|" },
  { "markdown", "|」", "「", "「|」" },
  -- 括弧は通常どおり
  { "python", "x = |", "(", "x = (|)" },
}
for _, case in ipairs(quote_cases) do
  local actual = type_keys(case[1], case[2], case[3])
  check(actual == case[4], string.format("%s %q + %q: expected %q, got %q", case[1], case[2], case[3], case[4], tostring(actual)))
end

-- 引数なし関数の判定
local call_parens = require("config.cmp_call_parens")
local signature_cases = {
  { { documentation = { value = "```python\ndef bit_length() -> int\n```" } }, "bit_length", true },
  { { documentation = "def keys(self) -> list" }, "keys", true },
  { { documentation = "def split(sep: str | None = None) -> list" }, "split", false },
  { { detail = "(method) Number.toFixed(fractionDigits?: number): string" }, "toFixed", false },
  { { detail = "(method) Number.valueOf(): number" }, "valueOf", true },
  { { detail = "function foo<T>(): T" }, "foo", true },
  { { labelDetails = { detail = "()" } }, "f", true },
  { { labelDetails = { detail = "(a)" } }, "f", false },
  { {}, "foo", nil },
}
for _, case in ipairs(signature_cases) do
  check(call_parens.takes_no_args(case[1], case[2]) == case[3], "takes_no_args " .. vim.inspect(case[1]))
end

-- 補完確定の直後の (
local function confirm_then(item, line, keys)
  vim.cmd("enew!")
  vim.bo.filetype = "python"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })
  vim.cmd("doautocmd BufEnter")
  captured = nil
  _G.editing_pairs_confirm = function()
    call_parens.on_confirm_done({
      entry = {
        get_completion_item = function() return item end,
        resolve = function(_, callback) callback() end,
      },
    })
  end
  vim.api.nvim_feedkeys(
    termcodes("A<Cmd>lua editing_pairs_confirm()<CR>" .. keys .. "<Cmd>lua editing_pairs_capture()<CR><Esc>"),
    "mtx",
    false
  )
  return captured
end
local bit_length = { kind = 2, label = "bit_length", documentation = "def bit_length() -> int" }
local to_bytes = { kind = 2, label = "to_bytes", documentation = "def to_bytes(length: int) -> bytes" }
check(confirm_then(bit_length, "x.bit_length", "(") == "x.bit_length()|", "no-arg method: cursor after ()")
check(confirm_then(bit_length, "x.bit_length", "(.") == "x.bit_length().|", "no-arg method: keep typing")
check(confirm_then(to_bytes, "x.to_bytes", "(") == "x.to_bytes(|)", "method with args: cursor inside ()")
check(confirm_then(bit_length, "x.bit_length", "a(") == "x.bit_lengtha(|)", "only right after confirm")

-- 補完メニュー: Tab で選択でき、枠の下辺にヒントが出る
local footer = require("config.cmp_footer_hint")
check(footer.pick(80) == footer.hints[1], "footer: widest hint on a wide menu")
check(footer.pick(12) == " Tab/C-n ", "footer: shortest hint on a narrow menu")
check(footer.pick(3) == nil, "footer: nothing when it does not fit")

cmp.register_source("editing_pairs_test", {
  complete = function(_, _, callback)
    callback({ { label = "alpha_long_candidate_name" }, { label = "alpha_beta_long_candidate" } })
  end,
})
cmp.setup.buffer({ sources = { { name = "editing_pairs_test" } } })
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "alp" })
-- headless では挿入モードを 1 回の feedkeys の中で続ける（途中の確認は <Cmd> で行う）
local menu = {}
_G.editing_pairs_menu = function(step)
  if step == "open" then
    require("cmp").complete()
    vim.wait(3000, cmp.visible)
    menu.visible = cmp.visible()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      local config = vim.api.nvim_win_get_config(win)
      if config.relative ~= "" and config.footer then
        menu.footer = config.footer[1] and config.footer[1][1]
      end
    end
  else
    -- cmp のキーマップは入力が途切れた後に張られるので、設定した関数を直接呼ぶ
    local key = step == "tab" and "<Tab>" or "<S-Tab>"
    cmp.get_config().mapping[key].i(function()
      menu[step .. "_fallback"] = true
    end)
    vim.wait(300)
    local entry = cmp.get_selected_entry()
    menu[step] = entry and entry:get_completion_item().label or false
  end
end
vim.api.nvim_feedkeys(
  termcodes(
    "A<Cmd>lua editing_pairs_menu('open')<CR>"
      .. "<Cmd>lua editing_pairs_menu('tab')<CR>"
      .. "<Cmd>lua editing_pairs_menu('shift_tab')<CR>"
      .. "<C-e><Esc>"
  ),
  "mtx",
  false
)
check(menu.visible == true, "cmp: menu opens")
check(type(menu.footer) == "string" and menu.footer:find("Tab", 1, true) ~= nil, "cmp: footer hint shown, got " .. tostring(menu.footer))
check(menu.tab == "alpha_long_candidate_name", "cmp: Tab selects first item, got " .. tostring(menu.tab))
check(menu.shift_tab == false, "cmp: S-Tab goes back, got " .. tostring(menu.shift_tab))
check(not menu.tab_fallback and not menu.shift_tab_fallback, "cmp: Tab is not passed through while the menu is open")
local plain_tab = type_keys("python", "|", "<Tab>x")
check(plain_tab ~= nil and plain_tab:match("^%s+x|$") ~= nil, "Tab without menu inserts indent, got " .. tostring(plain_tab))

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  vim.cmd("cquit 1")
end
io.stdout:write(string.format("editing-pairs: %d checks passed\n", checks))
