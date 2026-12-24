-- swap ファイルが見つかったとき (E325) の画面を、短い日本語のダイアログに置き換える。
--
-- 標準の画面は英語の長い文章で、選択肢が右端で切れ、Enter は「読み取り専用」になっていた。
-- ここでは swapinfo() で swap の持ち主を調べ、状況ごとに Enter で選ばれる既定を変える。
--   古くて保存していない変更も無い → swap を消して開く
--   保存していない変更が残っている → 復元して開く
--   ほかの nvim が開いている・確かめられない → 読み取り専用で開く
-- 変更が消える選択肢（d / e）を既定にすることはない。
--
-- vim.g.swap_auto_delete_stale = true にすると、「古くて保存していない変更も無い」ときだけ
-- ダイアログを出さずに swap を消して開く（既定は false）。
local M = {}

local uv = vim.uv or vim.loop

-- ホスト名は「.local」の有無で揺れる（kumada4 / kumada4.local）ので、最初の . の前だけ比べる。
local function short_host(name)
  return ((name or ""):match("^[^.]*") or ""):lower()
end

-- そのプロセスが生きているか。true / false、確かめられなければ nil。
local function process_alive(pid)
  local ok, _, name = uv.kill(pid, 0)
  if ok == 0 or name == "EPERM" then
    return true
  end
  if name == "ESRCH" then
    return false
  end
  return nil
end

-- 生きているプロセスが vim 系か。PID は使い回されるので、別のプログラムなら swap は古いまま。
-- 確かめられなければ nil（Windows など）。
local function process_is_vim(pid)
  if vim.fn.has("win32") == 1 or vim.fn.executable("ps") ~= 1 then
    return nil
  end
  local out = vim.fn.system({ "ps", "-p", tostring(pid), "-o", "comm=" })
  if vim.v.shell_error ~= 0 then
    return nil
  end
  return out:lower():find("vim", 1, true) ~= nil
end

-- swap の状態を分ける。ctx は調べるものを差し替えられるようにしてある（テスト用）。
--   "unreadable"     swap の中身が読めない
--   "self"           この nvim 自身が開いている
--   "alive"          同じ PC のほかの nvim が開いている
--   "foreign"        別の PC の swap（生きているか確かめられない）
--   "stale_clean"    持ち主がいなくて、保存していない変更も無い
--   "stale_dirty"    持ち主がいなくて、保存していない変更が残っている
function M.classify(info, ctx)
  if not info or info.error or not info.pid then
    return "unreadable"
  end
  if info.pid ~= 0 and info.pid == ctx.pid and short_host(info.host) == short_host(ctx.host) then
    return "self"
  end
  if short_host(info.host) ~= short_host(ctx.host) then
    return "foreign"
  end
  -- pid 0 は、端末を閉じるなどで nvim が自分で swap を書いて終了したもの（持ち主はもういない）
  local alive = info.pid > 0 and ctx.alive(info.pid)
  if alive == nil then
    return "alive"
  end
  if alive and ctx.is_vim(info.pid) ~= false then
    return "alive"
  end
  return (info.dirty == 1 or info.dirty == true) and "stale_dirty" or "stale_clean"
end

local function system_context()
  return {
    pid = uv.os_getpid(),
    host = uv.os_gethostname(),
    alive = process_alive,
    is_vim = process_is_vim,
  }
end

local function stamp(time)
  return os.date("%m/%d %H:%M", time)
end

-- 状況ごとの説明と選択肢を作る。
-- 戻り値: { notes = { {text, hl} ... }, options = { {key, label, choice, caution} ... }, default = key }
function M.plan(state, info, file_newer)
  local o = { key = "o", label = "読み取り専用で開く", choice = "o" }
  local q = { key = "q", label = "開かずにやめる", choice = "q" }
  local function delete(label)
    return { key = "d", label = label, choice = "d", caution = true }
  end

  if state == "stale_clean" then
    return {
      notes = {
        { "前回の nvim が終了しないまま、swap が残っています。", nil },
        { "保存していない変更は無いので、消して大丈夫です。", nil },
      },
      options = { delete("swap を消して開く"), o, q },
      default = "d",
    }
  end

  if state == "stale_dirty" then
    local notes = {
      { "前回の nvim が終了しないまま、swap が残っています。", nil },
      { "保存していない変更が残っています。復元できます。", "WarningMsg" },
    }
    local recover = { key = "r", label = "復元して開く", choice = "r" }
    local drop = delete("swap を消して開く（保存していない変更は消えます）")
    if file_newer then
      -- 復元すると、swap の後に保存した内容を古い内容で上書きしてしまうかもしれない
      notes[#notes + 1] = { "ただしファイルのほうが新しいので、復元すると古い内容に戻るかも。", "WarningMsg" }
      recover.label = "復元して開く（古い内容に戻るかも）"
      return { notes = notes, options = { o, recover, drop, q }, default = "o" }
    end
    return { notes = notes, options = { recover, o, drop, q }, default = "r" }
  end

  if state == "alive" or state == "self" then
    local who = state == "self" and "この nvim が" or string.format("別の nvim (PID %s) が", info.pid)
    return {
      notes = {
        { who .. "このファイルを開いています。", "WarningMsg" },
        { "同時に編集すると、片方の変更が消えます。", nil },
      },
      options = {
        o,
        { key = "e", label = "そのまま編集する（同時編集になります）", choice = "e", caution = true },
        q,
      },
      default = "o",
    }
  end

  if state == "foreign" then
    return {
      notes = {
        { string.format("別の PC (%s) が開いているかもしれません。", info.host or "?"), "WarningMsg" },
        { "動いているか確かめられないので、読み取り専用を勧めます。", nil },
      },
      options = {
        o,
        { key = "r", label = "復元して開く", choice = "r" },
        { key = "e", label = "そのまま編集する（同時編集になります）", choice = "e", caution = true },
        delete("swap を消して開く"),
        q,
      },
      default = "o",
    }
  end

  return {
    notes = {
      { "swap ファイルの中身を読めませんでした。", "WarningMsg" },
    },
    options = { o, delete("swap を消して開く"), q },
    default = "o",
  }
end

local function fit(text, width)
  if vim.fn.strdisplaywidth(text) <= width then
    return text
  end
  -- 長いパスは先頭を … で省く
  while vim.fn.strchars(text) > 1 and vim.fn.strdisplaywidth("…" .. text) > width do
    text = vim.fn.strcharpart(text, 1)
  end
  return "…" .. text
end

-- ダイアログの行と色を作る。
function M.render(plan, file, info, swap_time, file_newer, max_width)
  local lines, marks = {}, {}
  local function add(text, hl)
    lines[#lines + 1] = " " .. text
    if hl then
      marks[#marks + 1] = { #lines - 1, 0, -1, hl }
    end
  end

  local inner = max_width - 2
  add(fit(vim.fn.fnamemodify(file, ":t"), inner), "Title")
  add(fit(vim.fn.fnamemodify(file, ":~:h"), inner), "Comment")
  add("")
  for _, note in ipairs(plan.notes) do
    add(fit(note[1], inner), note[2])
  end
  add("")
  if swap_time then
    local text = "swap の更新: " .. stamp(swap_time)
    if info.user and info.host then
      text = text .. "  (" .. info.user .. "@" .. info.host .. ")"
    end
    add(fit(text, inner), "Comment")
    if file_newer then
      add("ファイルの更新: swap より新しい", "Comment")
    end
  end
  add("")
  for _, option in ipairs(plan.options) do
    local is_default = option.key == plan.default
    local head = (is_default and "▸ " or "  ") .. option.key .. "  "
    local tail = is_default and "   ← Enter" or ""
    lines[#lines + 1] = " " .. head .. option.label .. tail
    local row = #lines - 1
    marks[#marks + 1] = { row, 1, 1 + #head, is_default and "Title" or "Special" }
    if option.caution then
      marks[#marks + 1] = { row, 1 + #head, -1, "WarningMsg" }
    end
  end
  return lines, marks
end

local ns = vim.api.nvim_create_namespace("swap_exists")

-- ダイアログを出して、押されたキーに対応する swapchoice を返す。
local function ask(plan, lines, marks)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for _, mark in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], {
      end_row = mark[3] == -1 and mark[1] + 1 or mark[1],
      end_col = mark[3] ~= -1 and mark[3] or nil,
      hl_group = mark[4],
      hl_eol = mark[3] == -1,
    })
  end
  local width = 0
  for _, text in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(text))
  end
  width = width + 1
  local height = #lines
  -- 現在のウィンドウは変えない（SwapExists の中ではバッファを切り替えられない）
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = " swap ファイルが見つかりました ",
    title_pos = "center",
    footer = " Esc 開かずにやめる ",
    footer_pos = "right",
    zindex = 250,
    focusable = false,
  })

  local keys = {}
  for _, option in ipairs(plan.options) do
    keys[option.key] = option.choice
  end
  local choice
  while not choice do
    vim.cmd("redraw")
    local ok, key = pcall(vim.fn.getcharstr)
    if not ok or key == "\27" or key == "\3" then
      choice = "q"
    elseif key == "\r" or key == "\n" then
      choice = keys[plan.default]
    else
      choice = keys[key:lower()]
    end
  end
  pcall(vim.api.nvim_win_close, win, true)
  vim.cmd("redraw")
  return choice
end

M.ask = ask

-- SwapExists の本体。v:swapchoice を決める。
function M.handle(swapname, file, ctx)
  ctx = ctx or system_context()
  local info = vim.fn.swapinfo(swapname)
  local state = M.classify(info, ctx)

  -- Vim の「NEWER than swap file!」と同じ比べ方（swap ファイル自体の更新時刻と比べる）
  local swap_time, file_newer
  local swap_stat, file_stat = uv.fs_stat(swapname), uv.fs_stat(file)
  if swap_stat then
    swap_time = swap_stat.mtime.sec
  end
  if swap_time and file_stat then
    file_newer = file_stat.mtime.sec > swap_time
  end

  if state == "stale_clean" and vim.g.swap_auto_delete_stale and file_newer ~= nil then
    vim.notify("古い swap ファイルを消しました: " .. vim.fn.fnamemodify(file, ":t"), vim.log.levels.INFO)
    return "d"
  end

  local plan = M.plan(state, info, file_newer)
  local width = math.min(vim.o.columns - 6, 78)
  local lines, marks = M.render(plan, file, info, swap_time, file_newer, width)
  return ask(plan, lines, marks)
end

-- 復元した内容を保存したら、古い swap は役目を終えている。残しておくと、次に開くたびにまたこの画面が出る。
local function remove_after_save(file, swapname)
  vim.api.nvim_create_autocmd("BufWritePost", {
    pattern = file,
    once = true,
    callback = function(args)
      local current = vim.api.nvim_buf_call(args.buf, function()
        return vim.fn.swapname("%")
      end)
      if current ~= swapname and uv.fs_stat(swapname) then
        os.remove(swapname)
        vim.notify("復元した内容を保存したので、古い swap ファイルを消しました", vim.log.levels.INFO)
      end
    end,
  })
end

function M.setup()
  vim.api.nvim_create_autocmd("SwapExists", {
    group = vim.api.nvim_create_augroup("swap_exists_ja", { clear = true }),
    desc = "swap ファイルが見つかったときの日本語ダイアログ",
    callback = function(args)
      -- UI が無い（--headless など）ときは、標準の動きに任せる
      if #vim.api.nvim_list_uis() == 0 then
        return
      end
      local file = vim.fn.fnamemodify(args.file, ":p")
      local ok, choice = pcall(M.handle, vim.v.swapname, file)
      if ok and choice then
        vim.v.swapchoice = choice
        if choice == "r" then
          remove_after_save(file, vim.v.swapname)
        end
      elseif not ok then
        -- 失敗したら標準の画面に任せる
        vim.notify("swap_exists: " .. tostring(choice), vim.log.levels.WARN)
      end
    end,
  })
end

return M
