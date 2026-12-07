-- for のループ変数や関数の引数・local 変数の名前を書き換えたら、
-- 同じスコープに残っている古い名前もまとめて変えるか小さなポップアップで聞く。
--
-- いつ聞くか:
--   編集を始める直前（c などの操作待ち・ビジュアル・挿入に入った瞬間）に、
--   カーソル下が宣言なら「古い名前」と「同じスコープの使用箇所」を extmark で覚えておく。
--   挿入モードを抜けた時点で宣言の名前だけ変わっていて、使用箇所が古いままなら聞く。
-- 対象の判定は Tree-sitter の locals クエリ（@local.scope / definition / reference）を使う。
-- パーサーかクエリがない言語では何もしない。
local M = {}

local ns = vim.api.nvim_create_namespace("scope_rename_hint")
local state_path = vim.fn.stdpath("state") .. "/scope_rename_hint.json"

-- 宣言として扱う @local.definition の種類（関数名・フィールド・import などは除く）
local declaration_kinds = {
  ["local.definition"] = true,
  ["local.definition.var"] = true,
  ["local.definition.variable"] = true,
  ["local.definition.parameter"] = true,
  ["local.definition.constant"] = true,
}

-- a.b の b や {b = 1} の b のように、変数ではない位置の識別子（親の種類 → フィールド名）
local member_fields = {
  dot_index_expression = "field", -- Lua: a.b（a[b] の b は変数なので含めない）
  method_index_expression = "method", -- Lua: a:b()
  field = "name", -- Lua: { b = 1 }
  attribute = "attribute", -- Python: a.b
  keyword_argument = "name", -- Python: f(b=1)
}

local function is_member_position(node)
  local parent = node:parent()
  local field_name = parent and member_fields[parent:type()]
  if not field_name then
    return false
  end
  for _, child in ipairs(parent:field(field_name)) do
    if child:equal(node) then
      return true
    end
  end
  return false
end

-- Lua の `x = 1`（local なし）は locals クエリでは定義扱いだが、実際はただの代入
local function is_declaration(node, lang)
  if lang ~= "lua" then
    return true
  end
  local current = node:parent()
  while current do
    local t = current:type()
    if t == "assignment_statement" then
      local parent = current:parent()
      return parent ~= nil and parent:type() == "variable_declaration"
    end
    if t:find("statement$") or t == "block" or t == "chunk" then
      return true
    end
    current = current:parent()
  end
  return true
end

local function contains(outer, inner)
  local osr, osc, oer, oec = outer:range()
  local isr, isc, ier, iec = inner:range()
  local starts_before = osr < isr or (osr == isr and osc <= isc)
  local ends_after = oer > ier or (oer == ier and oec >= iec)
  return starts_before and ends_after
end

local function innermost(scopes, node)
  local best
  for _, scope in ipairs(scopes) do
    if contains(scope, node) and (not best or contains(best, scope)) then
      best = scope
    end
  end
  return best
end

local function before(a, b)
  local ar, ac = a:start()
  local br, bc = b:start()
  return ar < br or (ar == br and ac < bc)
end

-- (row, col) にある宣言と、そのスコープ内で同じ名前を指している箇所を集める
local function analyze(buf, row, col)
  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  if not parser then
    return
  end
  local ok = pcall(parser.parse, parser, { row, row + 1 })
  if not ok then
    return
  end
  local range = { row, col, row, col }
  local tree_owner = parser:language_for_range(range)
  local tree = tree_owner:tree_for_range(range, { ignore_injections = false })
  local lang = tree_owner:lang()
  local query = tree and vim.treesitter.query.get(lang, "locals")
  if not query then
    return
  end
  local root = tree:root()

  -- カーソル位置の宣言を探す（a で入ったときは直前の文字にも当たる）
  local target, scopes = nil, {}
  for id, node in query:iter_captures(root, buf, row, row + 1) do
    local capture = query.captures[id]
    if capture == "local.scope" then
      scopes[#scopes + 1] = node
    elseif not target and declaration_kinds[capture] then
      local sr, sc, er, ec = node:range()
      if sr == row and er == row and sc <= col and col <= ec and is_declaration(node, lang) then
        target = node
      end
    end
  end
  if not target then
    return
  end
  local scope = innermost(scopes, target) or root
  local old = vim.treesitter.get_node_text(target, buf)
  if old == "" or old:find("%s") then
    return
  end

  local inner_scopes, declarations, uses, names = {}, {}, {}, {}
  local seen = {}
  local ssr, _, ser = scope:range()
  for id, node in query:iter_captures(scope, buf, ssr, ser + 1) do
    if contains(scope, node) then
      local capture = query.captures[id]
      local key = table.concat({ node:range() }, ":")
      if capture == "local.scope" then
        inner_scopes[#inner_scopes + 1] = node
      else
        local text = vim.treesitter.get_node_text(node, buf)
        if not node:equal(target) and not is_member_position(node) then
          names[text] = true
        end
        if text == old and not node:equal(target) then
          if declaration_kinds[capture] and is_declaration(node, lang) then
            declarations[#declarations + 1] = node
          end
          if not seen[key] and not is_member_position(node) then
            seen[key] = true
            uses[#uses + 1] = node
          end
        end
      end
    end
  end

  -- 同じスコープで先に同じ名前が宣言されているなら、これは再宣言なので聞かない
  local shadow_scopes = {}
  for _, declaration in ipairs(declarations) do
    local own = innermost(inner_scopes, declaration) or scope
    if own:equal(scope) then
      if before(declaration, target) then
        return
      end
    else
      shadow_scopes[#shadow_scopes + 1] = own
    end
  end

  -- 内側のスコープで同名の変数が宣言し直されている部分は別の変数なので外す
  local occurrences = {}
  for _, node in ipairs(uses) do
    local shadowed = false
    for _, shadow in ipairs(shadow_scopes) do
      if contains(shadow, node) then
        shadowed = true
        break
      end
    end
    if not shadowed then
      occurrences[#occurrences + 1] = node
    end
  end
  if #occurrences == 0 then
    return
  end
  return { target = target, old = old, occurrences = occurrences, names = names }
end

------------------------------------------------------------------------------
-- 一時オフ（全 Neovim で共有するので state ファイルに保存する）

local function read_muted_until()
  local file = io.open(state_path, "r")
  if not file then
    return 0
  end
  local ok, data = pcall(vim.json.decode, file:read("*a"))
  file:close()
  return ok and type(data) == "table" and tonumber(data.muted_until) or 0
end

local function write_muted_until(value)
  vim.fn.mkdir(vim.fn.fnamemodify(state_path, ":h"), "p")
  local file = io.open(state_path, "w")
  if file then
    file:write(vim.json.encode({ muted_until = value }))
    file:close()
  end
end

function M.is_muted()
  return os.time() < read_muted_until()
end

local function end_of_today()
  local now = os.date("*t")
  return os.time({ year = now.year, month = now.month, day = now.day + 1, hour = 0, min = 0, sec = 0 })
end

function M.mute(seconds, label)
  local deadline = seconds == "today" and end_of_today() or os.time() + seconds
  write_muted_until(deadline)
  vim.notify(
    string.format("名前変更の提案を%s（%s まで）。:RenameHint on で再開", label, os.date("%m/%d %H:%M", deadline)),
    vim.log.levels.INFO
  )
end

function M.unmute()
  write_muted_until(0)
  vim.notify("名前変更の提案を再開しました", vim.log.levels.INFO)
end

------------------------------------------------------------------------------
-- 編集前のスナップショット

local snapshot -- { buf, old, target_mark, marks, names }

local function delete_marks(buf, ids)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  for _, id in ipairs(ids) do
    vim.api.nvim_buf_del_extmark(buf, ns, id)
  end
end

local function clear_snapshot()
  if snapshot then
    delete_marks(snapshot.buf, vim.list_extend({ snapshot.target_mark }, snapshot.marks))
  end
  snapshot = nil
end

local function take_snapshot()
  clear_snapshot()
  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= "" or not vim.bo[buf].modifiable then
    return
  end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  row = row - 1
  local ok, found = pcall(analyze, buf, row, col)
  if not ok or not found then
    return
  end
  local sr, sc, er, ec = found.target:range()
  -- 宣言は消してから打ち直しても追えるように、両端とも打った文字を取り込む向きにする
  local target_mark = vim.api.nvim_buf_set_extmark(buf, ns, sr, sc, {
    end_row = er,
    end_col = ec,
    right_gravity = false,
    end_right_gravity = true,
  })
  local marks = {}
  for _, node in ipairs(found.occurrences) do
    local nsr, nsc, ner, nec = node:range()
    -- 置き換えても u で戻しても、その語を囲んだままになる向き
    marks[#marks + 1] = vim.api.nvim_buf_set_extmark(buf, ns, nsr, nsc, {
      end_row = ner,
      end_col = nec,
      right_gravity = false,
      end_right_gravity = true,
    })
  end
  snapshot = { buf = buf, old = found.old, target_mark = target_mark, marks = marks, names = found.names }
end

local function mark_text(buf, id)
  local mark = vim.api.nvim_buf_get_extmark_by_id(buf, ns, id, { details = true })
  if not mark[1] then
    return nil
  end
  local details = mark[3]
  local ok, lines = pcall(vim.api.nvim_buf_get_text, buf, mark[1], mark[2], details.end_row, details.end_col, {})
  if not ok then
    return nil
  end
  return table.concat(lines, "\n"), mark[1], mark[2], details.end_row, details.end_col
end

------------------------------------------------------------------------------
-- ポップアップ

local hint -- 表示中のヒント

local function restore_keymaps(h)
  if not vim.api.nvim_buf_is_valid(h.buf) then
    return
  end
  for lhs, saved in pairs(h.saved_maps) do
    pcall(vim.keymap.del, "n", lhs, { buffer = h.buf })
    if saved.buffer == 1 then
      vim.fn.mapset("n", false, saved)
    end
  end
end

local function close_hint()
  local h = hint
  if not h then
    return
  end
  hint = nil
  pcall(vim.api.nvim_del_augroup_by_id, h.group)
  restore_keymaps(h)
  local was_in_menu = vim.api.nvim_get_current_win() == h.win
  if vim.api.nvim_win_is_valid(h.win) then
    vim.api.nvim_win_close(h.win, true)
  end
  delete_marks(h.buf, vim.list_extend({ h.target_mark }, vim.list_extend(vim.list_slice(h.marks), h.hl_marks)))
  if was_in_menu and vim.api.nvim_win_is_valid(h.source_win) then
    pcall(vim.api.nvim_set_current_win, h.source_win)
  end
end

-- まだ古い名前のまま残っている箇所
local function remaining(h)
  local list = {}
  for _, id in ipairs(h.marks) do
    local text, sr, sc, er, ec = mark_text(h.buf, id)
    if text == h.old then
      list[#list + 1] = { id = id, sr = sr, sc = sc, er = er, ec = ec }
    end
  end
  return list
end

local function apply(h)
  local list = remaining(h)
  if not vim.bo[h.buf].modifiable then
    vim.notify("このバッファは編集できません", vim.log.levels.WARN)
    return
  end
  local h_buf, new, count = h.buf, h.new, #list
  close_hint() -- 書き換え前に閉じる（TextChanged で閉じる処理と競合しないように）
  -- 後ろから置き換えて、同じ行の前の位置がずれないようにする
  table.sort(list, function(a, b)
    return a.sr > b.sr or (a.sr == b.sr and a.sc > b.sc)
  end)
  for _, item in ipairs(list) do
    vim.api.nvim_buf_set_text(h_buf, item.sr, item.sc, item.er, item.ec, { new })
  end
  vim.notify(string.format("%d 箇所を %s に変更しました（u で戻せます）", count, new), vim.log.levels.INFO)
end

-- 置換ポップアップ（config.replace_popup）を、この変数の位置だけを候補にして開く
local function choose_one_by_one(h)
  local buf, old, marks = h.buf, h.old, h.marks
  h.marks = {} -- 置換ポップアップを閉じるまで位置の印を残す
  close_hint()
  require("config.replace_popup").open({
    search = old,
    replace = h.new,
    scope = {
      word = old,
      label = "同じスコープの変数 " .. old .. " だけ",
      ranges = function()
        local ranges = {}
        for _, item in ipairs(remaining({ buf = buf, old = old, marks = marks })) do
          if item.sr == item.er then
            ranges[#ranges + 1] = { row = item.sr, first = item.sc, last = item.ec }
          end
        end
        return ranges
      end,
      on_close = function()
        delete_marks(buf, marks)
      end,
    },
  })
end

local menu_items = {
  { key = "y", label = function(h) return string.format("あと %d 箇所も %s に変更", h.count, h.new) end, run = apply },
  { key = "s", label = function() return "ひとつずつ選んで変更（置換ポップアップ）" end, run = choose_one_by_one },
  { key = "n", label = function() return "今回は変更しない" end, run = close_hint },
  { key = "1", label = function() return "1時間オフ" end, run = function() close_hint(); M.mute(3600, "1時間オフにしました") end },
  { key = "3", label = function() return "3時間オフ" end, run = function() close_hint(); M.mute(3 * 3600, "3時間オフにしました") end },
  { key = "t", label = function() return "今日はオフ" end, run = function() close_hint(); M.mute("today", "今日はオフにしました") end },
}

local function set_lines(buf, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

local function width_of(lines, extra)
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  for _, text in ipairs(extra) do
    width = math.max(width, vim.fn.strdisplaywidth(text))
  end
  return math.min(width, vim.o.columns - 4)
end

-- Tab で入るメニュー
local function open_menu(h)
  if not hint or hint ~= h or not vim.api.nvim_win_is_valid(h.win) then
    return
  end
  h.count = #remaining(h)
  if h.count == 0 then
    close_hint()
    return
  end
  local lines = {}
  for _, item in ipairs(menu_items) do
    lines[#lines + 1] = string.format(" %s  %s ", item.key, item.label(h))
  end
  if h.collision then
    lines[1] = lines[1]:gsub(" $", "") .. "（" .. h.new .. " は使用中） "
  end
  local title = string.format(" %s → %s ", h.old, h.new)
  local footer = " j/k Enter 決定  q 閉じる "
  set_lines(h.menu_buf, lines)
  h.menu_open = true
  vim.api.nvim_win_set_config(h.win, {
    width = width_of(lines, { title, footer }),
    height = #lines,
    title = title,
    title_pos = "left",
    footer = footer,
    footer_pos = "right",
    focusable = true,
  })
  vim.wo[h.win].cursorline = true
  vim.api.nvim_set_current_win(h.win)
  vim.api.nvim_win_set_cursor(h.win, { 1, 0 })

  local opts = { buffer = h.menu_buf, nowait = true, silent = true }
  for _, item in ipairs(menu_items) do
    vim.keymap.set("n", item.key, function() item.run(h) end, opts)
  end
  vim.keymap.set("n", "<CR>", function()
    local line = vim.api.nvim_win_get_cursor(h.win)[1]
    menu_items[line].run(h)
  end, opts)
  for _, lhs in ipairs({ "q", "<Esc>", "<Tab>" }) do
    vim.keymap.set("n", lhs, close_hint, opts)
  end
  vim.api.nvim_create_autocmd("WinLeave", {
    group = h.group,
    buffer = h.menu_buf,
    callback = function()
      vim.schedule(function()
        if hint == h then
          close_hint()
        end
      end)
    end,
  })
end

local function show_hint(buf, old, new, marks, names, target_mark)
  close_hint()
  local source_win = vim.api.nvim_get_current_win()
  local h = {
    buf = buf,
    old = old,
    new = new,
    marks = marks,
    target_mark = target_mark,
    source_win = source_win,
    collision = names[new] == true,
    saved_maps = {},
    hl_marks = {},
    tick = vim.api.nvim_buf_get_changedtick(buf),
  }
  local list = remaining(h)
  h.count = #list
  for _, item in ipairs(list) do
    h.hl_marks[#h.hl_marks + 1] = vim.api.nvim_buf_set_extmark(buf, ns, item.sr, item.sc, {
      end_row = item.er,
      end_col = item.ec,
      hl_group = "ScopeRenameHintTarget",
      priority = 150,
    })
  end

  local line = string.format(" %s → %s：同じスコープのあと %d 箇所も変える？ ", old, new, h.count)
  if h.collision then
    line = line .. "（" .. new .. " は使用中） "
  end
  local footer = " Tab 選ぶ  Esc 閉じる "
  h.menu_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[h.menu_buf].bufhidden = "wipe"
  set_lines(h.menu_buf, { line })
  local _, trow, tcol = mark_text(buf, target_mark)
  h.win = vim.api.nvim_open_win(h.menu_buf, false, {
    relative = "win",
    win = source_win,
    bufpos = { trow or 0, tcol or 0 },
    row = 1,
    col = 0,
    width = width_of({ line }, { footer }),
    height = 1,
    style = "minimal",
    border = "rounded",
    footer = footer,
    footer_pos = "right",
    focusable = false,
    noautocmd = true,
    zindex = 45,
  })
  vim.wo[h.win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder"
  hint = h

  -- 表示中だけ、元のバッファの Tab / Esc をヒント用にする（元の割り当ては閉じるときに戻す）
  for _, lhs in ipairs({ "<Tab>", "<Esc>" }) do
    h.saved_maps[lhs] = vim.fn.maparg(lhs, "n", false, true)
  end
  vim.keymap.set("n", "<Tab>", function() open_menu(h) end, { buffer = buf, nowait = true, desc = "名前変更の提案を選ぶ" })
  vim.keymap.set("n", "<Esc>", close_hint, { buffer = buf, nowait = true, desc = "名前変更の提案を閉じる" })

  -- 編集を続けた・バッファを離れた・使用箇所の範囲から出たら消す
  h.group = vim.api.nvim_create_augroup("ScopeRenameHint", { clear = true })
  vim.api.nvim_create_autocmd({ "TextChanged", "InsertEnter", "BufLeave" }, {
    group = h.group,
    buffer = buf,
    callback = function(event)
      -- 挿入を抜けた直後に遅れて来る TextChanged（名前を打ち直した分）では消さない
      if event.event == "TextChanged" and vim.api.nvim_buf_get_changedtick(buf) == h.tick then
        return
      end
      if hint == h and not h.menu_open then
        close_hint()
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinLeave", {
    group = h.group,
    callback = function()
      if hint == h and not h.menu_open and vim.api.nvim_get_current_win() == h.source_win then
        close_hint()
      end
    end,
  })
  vim.api.nvim_create_autocmd("CursorMoved", {
    group = h.group,
    buffer = buf,
    callback = function()
      if hint ~= h or h.menu_open then
        return
      end
      local cursor = vim.api.nvim_win_get_cursor(0)[1] - 1
      local first, last = trow or cursor, trow or cursor
      for _, item in ipairs(remaining(h)) do
        first, last = math.min(first, item.sr), math.max(last, item.er)
      end
      if cursor < first or cursor > last then
        close_hint()
      end
    end,
  })
end

local function evaluate()
  local s = snapshot
  snapshot = nil
  if not s or not vim.api.nvim_buf_is_valid(s.buf) or s.buf ~= vim.api.nvim_get_current_buf() then
    clear_snapshot()
    return
  end
  local new = mark_text(s.buf, s.target_mark)
  local valid = new and new ~= s.old and new:match("^[%a_$][%w_$]*$")
  if not valid or M.is_muted() or #remaining({ buf = s.buf, old = s.old, marks = s.marks }) == 0 then
    delete_marks(s.buf, vim.list_extend({ s.target_mark }, s.marks))
    return
  end
  show_hint(s.buf, s.old, new, s.marks, s.names, s.target_mark)
end

------------------------------------------------------------------------------

local function is_visual(mode)
  return mode == "v" or mode == "V" or mode == "\22"
end

function M.setup()
  vim.api.nvim_set_hl(0, "ScopeRenameHintTarget", { link = "Substitute", default = true })

  local group = vim.api.nvim_create_augroup("ScopeRenameHintWatch", { clear = true })
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function()
      local from, to = vim.v.event.old_mode, vim.v.event.new_mode
      if to:sub(1, 2) == "no" or (is_visual(to) and not is_visual(from)) then
        -- c / d などの操作待ちやビジュアルに入った時点（まだ消される前）の状態を覚える
        take_snapshot()
      elseif to == "i" or to == "R" then
        -- c・ビジュアル経由なら覚えた状態を使い、i / a などで直接入ったときはここで覚える
        if from:sub(1, 2) ~= "no" and not is_visual(from) then
          take_snapshot()
        end
      elseif to == "n" and (from:sub(1, 2) == "no" or is_visual(from)) then
        clear_snapshot()
      end
    end,
  })
  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    callback = function()
      if snapshot then
        vim.schedule(evaluate)
      end
    end,
  })

  vim.api.nvim_create_user_command("RenameHint", function(opts)
    local arg = opts.args
    if arg == "on" then
      M.unmute()
    elseif arg == "1h" then
      M.mute(3600, "1時間オフにしました")
    elseif arg == "3h" then
      M.mute(3 * 3600, "3時間オフにしました")
    elseif arg == "today" or arg == "off" then
      M.mute("today", "今日はオフにしました")
    else
      local deadline = read_muted_until()
      if os.time() < deadline then
        vim.notify("名前変更の提案は " .. os.date("%m/%d %H:%M", deadline) .. " までオフです", vim.log.levels.INFO)
      else
        vim.notify("名前変更の提案はオンです", vim.log.levels.INFO)
      end
    end
  end, {
    nargs = "?",
    complete = function()
      return { "on", "1h", "3h", "today", "status" }
    end,
    desc = "変数名変更の提案ポップアップのオン・オフ",
  })
end

M._state_path = function(path)
  state_path = path
end

return M
