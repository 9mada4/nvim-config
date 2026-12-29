-- Run with: nvim --clean --headless -i NONE -l tests/completion.lua
-- 補完（blink.cmp と config/cmp_*.lua）を、別に立ち上げた nvim へ 1 打鍵ずつ送って確かめる。
-- プラグイン更新（:Lazy update）のあとに実行する。LSP はこのファイルの中の偽物を使う。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local lazy = vim.fn.stdpath("data") .. "/lazy/"
local plugins = { "nvim-autopairs", "blink.cmp", "LuaSnip" }
for _, plugin in ipairs(plugins) do
  assert(vim.uv.fs_stat(lazy .. plugin), plugin .. " is not installed in " .. lazy)
end

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end

local LINES, COLUMNS = 30, 100
local work_dir = vim.fn.tempname()
vim.fn.mkdir(work_dir, "p")
local child = vim.fn.jobstart({ "nvim", "--clean", "--embed", "-n", "-i", "NONE" }, {
  rpc = true,
  cwd = work_dir,
  env = { XDG_STATE_HOME = work_dir }, -- よく使う候補の記録を、普段の記録と混ぜない
})
vim.rpcrequest(child, "nvim_ui_attach", COLUMNS, LINES, {})
local function lua(code, ...)
  return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
end

lua(
  [[
  local root, lazy, plugins = ...
  package.path = root .. "/lua/?.lua;" .. package.path
  for _, plugin in ipairs(plugins) do
    vim.opt.runtimepath:prepend(lazy .. plugin)
  end
  vim.cmd("filetype plugin indent off")
  vim.o.laststatus, vim.o.cmdheight = 3, 1
  require("plugins.editor.autopairs")[1].config()
  require("plugins.coding.cmp")[1].config()

  -- 偽の LSP。シグネチャは resolve で初めて返す（pyright や ts_ls と同じ）
  local signatures = {
    bit_length = { kind = "markdown", value = "```python\ndef bit_length() -> int\n```\n---\nNumber of bits." },
    to_bytes = "def to_bytes(length: int) -> bytes",
  }
  local function items_for(params)
    local line = vim.api.nvim_buf_get_lines(vim.uri_to_bufnr(params.textDocument.uri), params.position.line, params.position.line + 1, false)[1]
    local before = line:sub(1, params.position.character)
    if before:match("%[$") then
      return { { label = '"key"', kind = 12 } }
    elseif before:match("many%.%w*$") then
      local items = {}
      for i = 1, 60 do
        items[i] = { label = ("candidate_%02d"):format(i), kind = 6 }
      end
      return items
    end
    return { { label = "bit_length", kind = 2 }, { label = "to_bytes", kind = 2 } }
  end
  _G.start_fake_lsp = function()
    vim.lsp.start({
      name = "fake",
      cmd = function()
        return {
          request = function(method, params, callback)
            local result
            if method == "initialize" then
              result = { capabilities = { completionProvider = { triggerCharacters = { ".", "[" }, resolveProvider = true } } }
            elseif method == "textDocument/completion" then
              result = { isIncomplete = false, items = items_for(params) }
            elseif method == "completionItem/resolve" then
              result = vim.tbl_extend("force", params, { documentation = signatures[params.label] })
            end
            vim.schedule(function()
              callback(nil, result)
            end)
            return true, 1
          end,
          notify = function() return true end,
          is_closing = function() return false end,
          terminate = function() end,
        }
      end,
    })
  end
]],
  root,
  lazy,
  plugins
)

local function state()
  return lua([[
    local blink = require("blink.cmp")
    local col = vim.api.nvim_win_get_cursor(0)[2]
    local line = vim.api.nvim_get_current_line()
    local out = {
      visible = blink.is_menu_visible(),
      labels = {},
      line = line:sub(1, col) .. "|" .. line:sub(col + 1),
      row = vim.api.nvim_win_get_cursor(0)[1],
      mode = vim.api.nvim_get_mode().mode,
    }
    if out.visible then
      for _, item in ipairs(blink.get_items()) do
        out.labels[#out.labels + 1] = item.label
      end
      out.selected = (blink.get_selected_item() or {}).label
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "blink-cmp-menu" then
          local footer = vim.api.nvim_win_get_config(win).footer
          out.footer = footer and footer[1] and footer[1][1]
          out.last_row = vim.fn.win_screenpos(win)[1] + vim.api.nvim_win_get_height(win) + 1
        elseif vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "blink-cmp-documentation" then
          out.documentation = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
        end
      end
    end
    return out
  ]])
end

local function sleep(ms)
  vim.wait(ms, function()
    return false
  end)
end

---1 打鍵ずつ送る。
local function press(keys)
  while #keys > 0 do
    local key = keys:match("^<[%w%-]+>") or keys:match("^[%z\1-\127\194-\244][\128-\191]*")
    keys = keys:sub(#key + 1)
    vim.rpcrequest(child, "nvim_input", key == "<" and "<lt>" or key)
    sleep(25)
  end
end

---メニューが開くのを待って様子を返す。opens = false なら、開かないことを見るために一定時間待つ。
local function look(opens)
  if opens == false then
    sleep(300)
    return state()
  end
  vim.wait(1000, function()
    return state().visible
  end, 20)
  sleep(60) -- 絞り込みが落ち着くまで
  return state()
end

---新しいバッファの末尾の行で、挿入モードで keys を打つ。
local function type_in(filetype, lines, keys, opens)
  vim.rpcrequest(child, "nvim_input", "<C-\\><C-n>")
  sleep(30)
  lua(
    [[
    local filetype, lines, commentstring = ...
    vim.cmd("enew!")
    vim.bo.filetype = filetype
    vim.bo.commentstring = commentstring
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, { #lines, 0 })
    vim.cmd("doautocmd BufEnter")
    if filetype == "fakelang" then
      vim.api.nvim_buf_set_name(0, "buffer" .. vim.api.nvim_get_current_buf())
      start_fake_lsp()
    end
  ]],
    filetype,
    lines,
    ({ python = "# %s", tex = "%% %s" })[filetype] or ""
  )
  press("A" .. keys)
  return look(opens)
end

---確定まで打ったあとの様子。
local function after(keys)
  press(keys)
  return look(false)
end

local function has(result, label)
  return vim.tbl_contains(result.labels, label)
end
local function count(result, label)
  return #vim.tbl_filter(function(l)
    return l == label
  end, result.labels)
end
local r

-- 文字列の中の補完（config/cmp_string_words.lua）
local python = {
  'FAMILY = {"A": 1.0, "Ea_J_mol": 2.0}',
  "def rate(family, temperature_K):",
  "    return family",
}
r = type_in("python", python, '["Ea')
check(r.line == '    return family["Ea|"]', "typing keeps autopairs: " .. r.line)
check(r.labels[1] == "Ea_J_mol", 'x["Ea → Ea_J_mol first, got ' .. vim.inspect(r.labels))
r = after("<Tab><CR>")
check(r.line == '    return family["Ea_J_mol|"]', "accept inside a string: " .. r.line)

r = type_in("python", python, '["')
check(has(r, "A") and has(r, "Ea_J_mol"), 'x[" opens the list, got ' .. vim.inspect(r.labels))
r = type_in("python", python, " + temp", false)
check(not has(r, "temperature_K"), "no buffer words outside strings, got " .. vim.inspect(r.labels))
r = type_in("python", python, '  # "Ea', false)
check(not r.visible, "nothing in comments, got " .. vim.inspect(r.labels))
r = type_in("python", { "x = 1", "def f():", "    " }, '"""Ea', false)
check(not r.visible, "nothing in docstrings, got " .. vim.inspect(r.labels))
r = type_in("python", python, '; print("value is too hi', false)
check(not r.visible, "nothing in sentence-like strings, got " .. vim.inspect(r.labels))
r = type_in("python", python, '; print("', false)
check(not r.visible, "no list right after an ordinary opening quote")
r = type_in("python", { "import pandas as pd", "df = pd.read_csv(p, " }, 'encoding="')
check(r.labels[1] == "utf-8" and has(r, "cp932"), 'encoding=" lists encodings, got ' .. vim.inspect(r.labels))
r = type_in("python", { "f = open(p, " }, 'encoding="utf')
check(r.labels[1] == "utf-8" and has(r, "utf-8-sig"), 'encoding="utf → utf-8 first, got ' .. vim.inspect(r.labels))
r = type_in("lua", { 'local a = "config.cmp_x"', "" }, 'require("config.cm')
check(r.labels[1] == "config.cmp_x", "dotted words are completed as a whole, got " .. vim.inspect(r.labels))

-- TeX（config/cmp_tex_commands.lua と config/cmp_buffer_words.lua）
local tex = {
  "実験データをUnetで解析した。temperature を測る。",
  "\\begin{figure}\\label{fig:setup}\\end{figure}",
  "\\section{結果}\\label{sec:結果}",
  "",
}
r = type_in("tex", tex, "\\sec")
check(has(r, "\\section"), "\\sec lists \\section, got " .. vim.inspect(r.labels))
r = type_in("tex", tex, "日本語tem")
check(r.labels[1] == "temperature", "words right after Japanese, got " .. vim.inspect(r.labels))
r = after("<Tab><CR>")
check(r.line == "日本語temperature|", "accept keeps the Japanese before the word: " .. r.line)
r = type_in("tex", tex, "図\\ref{")
check(has(r, "fig:setup") and has(r, "sec:結果"), "\\ref{ opens the labels, got " .. vim.inspect(r.labels))
r = type_in("tex", tex, "\\ref{sec:結")
check(#r.labels == 1 and r.labels[1] == "sec:結果", "Japanese labels, got " .. vim.inspect(r.labels))
r = after("<Tab><CR>")
check(r.line == "\\ref{sec:結果|}", "accept a Japanese label: " .. r.line)
r = type_in("tex", tex, "\\begin{fig")
check(count(r, "figure") == 1, "an environment is listed once, got " .. vim.inspect(r.labels))
r = type_in("tex", tex, "温度$")
r = after("<Tab><CR>")
check(r.line == "温度$\\mathrm{|}$", "$ offers \\mathrm: " .. r.line)
r = type_in("tex", tex, "\\frac")
r = after("<Tab><CR>")
check(r.line == "\\frac{|numerator}{denominator}" and not r.visible, "snippet, and no menu after it: " .. r.line)

-- HTML / Markdown のタグ（config/cmp_html_tag_pairs.lua）
r = type_in("markdown", { "" }, "文<di")
check(r.labels[1] == "div /div", "tag pairs come first, got " .. vim.inspect(vim.list_slice(r.labels, 1, 5)))
r = after("<Tab><CR>")
check(r.line == "文<div>|</div>", "accept a tag pair: " .. r.line)

-- LSP と、引数なし関数の括弧（config/cmp_call_parens.lua）
r = type_in("fakelang", { "" }, "x.bit")
check(r.labels[1] == "bit_length", "LSP items, got " .. vim.inspect(r.labels))
r = after("<Tab>")
check(
  vim.deep_equal(r.documentation, { "def bit_length() -> int", "---", "Number of bits." }),
  "documentation without code fences, got " .. vim.inspect(r.documentation)
)
r = after("<CR>(")
check(r.line == "x.bit_length()|", "no-arg method: cursor after (): " .. r.line)
r = type_in("fakelang", { "" }, "x.to")
r = after("<Tab><CR>(")
check(r.line == "x.to_bytes(|)", "method with args: cursor inside (): " .. r.line)
r = type_in("fakelang", { "" }, "x.bit")
press("<Tab>")
vim.rpcrequest(child, "nvim_input", "<CR>(.") -- 間を空けずに送る
r = look(false)
check(r.line == "x.bit_length().|", "keys typed right after accept are kept: " .. r.line)
r = type_in("fakelang", { "" }, "x[")
check(r.labels[1] == '"key"' and r.line == "x[|]", "a trigger character closed by autopairs, got " .. vim.inspect(r.labels))

-- メニューの操作と見た目（plugins/coding/cmp.lua と config/cmp_menu_window.lua）
r = type_in("fakelang", { "" }, "many.")
check(#r.labels == 60 and r.selected == nil, "nothing is selected at first, got " .. tostring(r.selected))
check(type(r.footer) == "string" and r.footer:find("Tab", 1, true) ~= nil, "footer hint shown, got " .. tostring(r.footer))
check(r.last_row ~= nil and r.last_row <= LINES - 2, "menu does not cover the statusline, last row " .. tostring(r.last_row))
press("<Tab>")
check(state().selected == "candidate_01", "Tab selects the first item, got " .. tostring(state().selected))
press("<S-Tab>")
check(state().selected == nil, "S-Tab goes back, got " .. tostring(state().selected))
press("<C-e>")
r = look(false)
check(not r.visible and r.line == "many.|", "C-e closes the menu and changes nothing: " .. r.line)
press("<C-Space>")
check(look().visible, "C-Space opens the menu")
press("<CR>")
r = look(false)
check(r.row == 2 and not r.visible, "CR without a selection is a line break, row " .. r.row)
r = type_in("python", { "" }, "<Tab>x", false)
check(r.line:match("^%s+x|$") ~= nil, "Tab without the menu inserts indent: " .. r.line)
press("<Esc>qq")
r = type_in("fakelang", { "" }, "x.bit", false)
check(not r.visible, "no menu while recording a macro")

vim.fn.jobstop(child)
vim.fn.delete(work_dir, "rf")

if #failures > 0 then
  io.stderr:write(table.concat(failures, "\n") .. "\n")
  io.stderr:write(string.format("%d/%d checks failed\n", #failures, checks))
  vim.cmd("cquit 1")
end
io.stdout:write(string.format("completion: %d checks passed\n", checks))
