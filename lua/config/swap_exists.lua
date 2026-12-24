-- swap ファイルが見つかったとき (E325) の画面を、短い日本語の 2 画面に置き換える。
--
--   1. 警告     何が起きたかと、おすすめのキーを出す（橙の枠）
--   2. 入力画面 選択肢を横に並べ、キーを 1 文字打って Enter で決める（黄色の枠。Neogit の確認と同じ見た目と操作）
--
-- 標準の画面は英語の長い文章で、選択肢が右端で切れ、Enter は「読み取り専用」になっていた。
-- ここでは swapinfo() で swap の持ち主を調べ、状況ごとにおすすめを変える。
-- おすすめは緑で表示し、入力画面で何も打たずに Enter を押したときもそれを選ぶ。
-- 保存していない変更が消えるもの（d）や同時編集になるもの（e）は、おすすめにしない。
-- d をおすすめにするのは、保存していない変更が無いと分かっているときだけ。
--
-- 入力画面に vim.fn.input()（noice.nvim の黄色の入力欄）を使わないのは、
-- `nvim ファイル名` で開いたときはまだ noice が読み込まれていないため。
-- キーごとに色を変えることもできない。
local M = {}

local uv = vim.uv or vim.loop

-- ホスト名は「.local」の有無で揺れる（kumada4 / kumada4.local）ので、最初の . の前だけ比べる。
local function short_host(name)
  return ((name or ""):match("^[^.]*") or ""):lower()
end

-- この PC の swap 置き場（stdpath("state")/swap）にあるか。
-- Mac のホスト名はつないだネットワークで変わる（kumada4.local → MacBookAir など）ので、
-- ホスト名だけで比べると、自分の swap を別の PC のものと間違える。
-- Linux はホームを複数の PC で共有することがあるので、ホスト名だけで見る。
local function in_own_swap_dir(swapname)
  if require("config.os").is_linux then
    return false
  end
  local dir = vim.fs.normalize(vim.fn.stdpath("state") .. "/swap") .. "/"
  return vim.startswith(vim.fs.normalize(swapname), dir)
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
--   "alive"          この PC の nvim が開いている（確かめられないときも、安全側でこれにする）
--   "foreign"        別の PC の swap（まだ開いているか確かめられない）
--   "stale_clean"    持ち主がもういなくて、保存していない変更も無い
--   "stale_dirty"    持ち主がもういなくて、保存していない変更が残っている
function M.classify(info, ctx)
  if not info or info.error or not info.pid then
    return "unreadable"
  end
  if not ctx.own_swap and short_host(info.host) ~= short_host(ctx.host) then
    return "foreign"
  end
  -- 持ち主のプロセスがもういないとき、swapinfo() の pid は 0 になる
  if info.pid > 0 and ctx.alive(info.pid) ~= false and ctx.is_vim(info.pid) ~= false then
    return "alive"
  end
  return info.dirty == 0 and "stale_clean" or "stale_dirty"
end

local function system_context(swapname)
  return {
    host = uv.os_gethostname(),
    own_swap = in_own_swap_dir(swapname),
    alive = process_alive,
    is_vim = process_is_vim,
  }
end

local function stamp(time)
  return os.date("%m/%d %H:%M", time)
end

-- 状況ごとの説明と選択肢を作る。
-- title: 警告の見出し（省くと「swap ファイルが残っています」）/ notes: 警告の説明
-- advice: おすすめの説明（最初の「 key 」がおすすめのキー）/ hint: 補足
-- options: 入力画面の選択肢。横に並べるので label は短くする（80 桁に収める）
-- default: おすすめのキー（何も打たずに Enter でも選ばれる）
function M.plan(state, info, file_newer)
  local o = { key = "o", label = "読み取り専用", choice = "o" }
  local q = { key = "q", label = "やめる", choice = "q" }
  local r = { key = "r", label = "復元", choice = "r" }
  local d = { key = "d", label = "swap を消す", choice = "d" }
  local e = { key = "e", label = "編集", choice = "e" }
  -- 保存していない変更が残っている swap を消すと、その変更も消える
  if state ~= "unreadable" and info.dirty ~= 0 then
    d.label = "変更ごと消す"
  end
  local crashed = "前回の nvim が正常に終了しなかったので、swap が残っています。"

  if state == "stale_clean" then
    return {
      notes = { crashed, "保存していない変更はありません。" },
      advice = "安全なので、基本は d でOKです。swap を消して普通に開きます。",
      options = { d, o, q },
      default = "d",
    }
  end

  if state == "stale_dirty" then
    if file_newer then
      -- 復元すると、swap の後に保存した内容を古い内容で上書きしてしまうかもしれない
      return {
        notes = {
          crashed,
          "保存していない変更が残っていますが、ファイルはそのあとに更新されています。",
          "復元すると、古い内容に戻るかもしれません。",
        },
        advice = "まずは o でOKです。読み取り専用で開くだけなので、何も消えません。",
        hint = "中身を見てから開き直して、r（復元）か d（消す）を選べます。",
        options = { o, r, d, q },
        default = "o",
      }
    end
    return {
      notes = { crashed, "保存していない変更が残っています。" },
      advice = "基本は r でOKです。保存していない変更を復元して開きます。",
      hint = "途中で英語の画面が出たら Enter。内容を確かめて :w で保存すれば完了です。",
      options = { r, o, d, q },
      default = "r",
    }
  end

  if state == "alive" then
    return {
      title = "別の nvim で開いています",
      notes = {
        ("別の nvim (PID %s) が、このファイルを開いています。"):format(info.pid),
        "両方で編集すると、片方の変更が消えます。",
      },
      advice = "見るだけなら o でOKです。読み取り専用で開きます。",
      hint = "編集したいときは q でやめて、開いているほうの nvim で続けてください。",
      options = { o, e, q },
      default = "o",
    }
  end

  if state == "foreign" then
    return {
      title = "別の PC で開いているかもしれません",
      notes = {
        ("別の PC (%s) が、このファイルを開いているかもしれません。"):format(info.host or "?"),
        "この PC からは、まだ開いているか確かめられません。",
      },
      advice = "基本は o でOKです。読み取り専用で開くだけなので、何も消えません。",
      hint = "編集したいときは q でやめて、その PC の nvim を閉じてから開いてください。",
      options = { o, r, e, d, q },
      default = "o",
    }
  end

  return {
    notes = {
      "swap ファイルが壊れているなどで、中身を読めません。",
      "保存していない変更があったかどうかは分かりません。",
    },
    advice = "まずは o でOKです。読み取り専用で開くだけなので、何も消えません。",
    hint = "ファイルの中身に問題が無ければ、開き直して d（消す）を選べます。",
    options = { o, d, q },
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

-- 画面の 1 行は { {文字, 色}, ... } で表す。

-- 1 画面目: 警告
function M.warning_lines(plan, file, info, swap_time, file_newer, max_width)
  local lines = {
    { { fit(vim.fn.fnamemodify(file, ":t"), max_width), "SwapExistsFile" } },
    { { fit(vim.fn.fnamemodify(file, ":~:h"), max_width), "SwapExistsNote" } },
    {},
  }
  for _, note in ipairs(plan.notes) do
    lines[#lines + 1] = { { note } }
  end
  lines[#lines + 1] = {}

  -- おすすめのキーだけ、入力画面と同じ目立つ緑にする
  local from, to = plan.advice:find(" " .. plan.default .. " ", 1, true)
  lines[#lines + 1] = {
    { "→ " .. plan.advice:sub(1, from - 1), "SwapExistsAdvice" },
    { plan.advice:sub(from, to), "SwapExistsAdviceKey" },
    { plan.advice:sub(to + 1), "SwapExistsAdvice" },
  }
  if plan.hint then
    lines[#lines + 1] = { { "  " .. plan.hint, "SwapExistsNote" } }
  end

  if swap_time then
    lines[#lines + 1] = {}
    local text = "swap の更新: " .. stamp(swap_time)
    if info.user and info.host then
      text = ("%s  (%s@%s)"):format(text, info.user, info.host)
    end
    lines[#lines + 1] = { { fit(text, max_width), "SwapExistsNote" } }
    if file_newer then
      lines[#lines + 1] = { { "ファイルの更新: swap より新しい", "SwapExistsNote" } }
    end
  end
  return lines
end

-- 2 画面目: 入力画面。「(d)swap を消す / (o)読み取り専用 / (q)やめる [d] 」のように横に並べる。
-- 緑にするのは、おすすめのキーだけ。max_width に入らなければ、選択肢の切れ目で次の行に送る。
-- typed は打った文字（まだなら ""）
function M.input_lines(plan, typed, max_width)
  local text_hl, key_hl = "SwapExistsInputText", "SwapExistsAdvice"
  local lines = { { { "どう開きますか？", text_hl } }, {} }
  local used = 0
  local function add(width, segments)
    if used > 0 and used + width > max_width then
      lines[#lines + 1] = {}
      used = 0
    end
    vim.list_extend(lines[#lines], segments)
    used = used + width
  end
  for i, option in ipairs(plan.options) do
    local key = "(" .. option.key .. ")"
    local rest = option.label .. (i < #plan.options and " / " or " ")
    add(vim.fn.strdisplaywidth(key .. rest), {
      { key, option.key == plan.default and key_hl or text_hl },
      { rest, text_hl },
    })
  end
  -- 最後の空白は、入力位置にカーソルを置くため
  add(6, { { "[", text_hl }, { plan.default, key_hl }, { "] ", text_hl }, { typed, text_hl }, { " " } })
  return lines
end

-- テーマに SwapExists* がないときの色（tokyonight では tokyonight.lua で上書きされる）
local FALLBACK_LINKS = {
  Normal = "NormalFloat",
  WarnBorder = "DiagnosticWarn",
  WarnTitle = "DiagnosticWarn",
  InputBorder = "DiagnosticWarn",
  InputTitle = "DiagnosticWarn",
  File = "Title",
  Note = "Comment",
  InputText = "Title",
  Advice = "DiagnosticOk",
  AdviceKey = "DiagnosticOk",
}

local ns = vim.api.nvim_create_namespace("swap_exists")

-- 浮動ウィンドウを開く（window があれば描き直す）。
-- 現在のウィンドウは変えない。SwapExists の中ではバッファを切り替えられないため。
local function draw(window, lines, opts)
  local buf = window and window.buf or vim.api.nvim_create_buf(false, true)
  local texts, marks, width = {}, {}, 0
  for row, line in ipairs(lines) do
    local text = " "
    for _, segment in ipairs(line) do
      if segment[2] and segment[1] ~= "" then
        marks[#marks + 1] = { row - 1, #text, #text + #segment[1], segment[2] }
      end
      text = text .. segment[1]
    end
    texts[row] = text
    width = math.max(width, vim.fn.strdisplaywidth(text) + 1)
  end
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, texts)
  for _, mark in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4] })
  end
  if window then
    return window
  end

  vim.bo[buf].bufhidden = "wipe"
  -- 枠の文字も切れない幅にする。画面が狭いときは折り返す
  width = math.max(width, vim.fn.strdisplaywidth(opts.title) + 2, vim.fn.strdisplaywidth(opts.footer or "") + 2, opts.min_width or 0)
  width = math.max(1, math.min(width, vim.o.columns - 4))
  local height = 0
  for _, text in ipairs(texts) do
    height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(text) / width))
  end
  height = math.max(1, math.min(height, vim.o.lines - 4))
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 2),
    col = math.max(0, math.floor((vim.o.columns - width - 2) / 2)),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = opts.title,
    title_pos = "center",
    footer = opts.footer,
    footer_pos = opts.footer and "right" or nil,
    zindex = 250,
    focusable = false,
    noautocmd = true,
  })
  vim.wo[win].wrap = true
  vim.wo[win].winhighlight = ("Normal:SwapExistsNormal,NormalFloat:SwapExistsNormal,FloatBorder:%s,FloatTitle:%s,FloatFooter:%s"):format(
    opts.border_hl,
    opts.title_hl,
    opts.title_hl
  )
  return { buf = buf, win = win }
end

-- キーを 1 つ待つ。取り消し（Esc / Ctrl-C）は nil。
local function read_key()
  vim.cmd("redraw")
  local ok, key = pcall(vim.fn.getcharstr)
  if not ok or key == "\27" or key == "\3" then
    return nil
  end
  return key
end

local function close(window)
  pcall(vim.api.nvim_win_close, window.win, true)
end

-- 警告を出す。Enter なら ""、選択肢のキーならその文字を返す（入力画面に打った状態で進む）。
local function show_warning(plan, lines, keys)
  local window = draw(nil, lines, {
    title = (" ⚠ %s "):format(plan.title or "swap ファイルが残っています"),
    footer = " Enter 次へ（選ぶ画面）  Esc 開かずにやめる ",
    border_hl = "SwapExistsWarnBorder",
    title_hl = "SwapExistsWarnTitle",
  })
  local answer
  repeat
    local key = read_key()
    if key == "\r" or key == "\n" then
      answer = ""
    elseif key and keys[key:lower()] then
      answer = key:lower()
    end
  until answer or not key
  close(window)
  return answer
end

-- 入力画面を出す。1 文字打って Enter で決める。何も打たずに Enter ならおすすめ。
local function show_input(plan, keys, typed)
  local window
  local choice
  repeat
    -- 枠と左右の余白の分を引く。タイトルと最小の幅は noice.nvim の入力欄に合わせる
    window = draw(window, M.input_lines(plan, typed, vim.o.columns - 5), {
      title = " Input ",
      min_width = 60,
      border_hl = "SwapExistsInputBorder",
      title_hl = "SwapExistsInputTitle",
    })
    -- 入力位置にカーソルを出す（noice.nvim の入力欄と同じ方法）
    local last = vim.api.nvim_buf_line_count(window.buf)
    pcall(vim.api.nvim_win_set_cursor, window.win, { last, #vim.fn.getbufoneline(window.buf, last) - 1 })
    vim.cmd("redraw")
    pcall(vim.api.nvim__redraw, { win = window.win, cursor = true, flush = true })
    local ok, key = pcall(vim.fn.getcharstr)
    if not ok or key == "\27" or key == "\3" then
      choice = "q"
    elseif key == "\r" or key == "\n" then
      choice = keys[typed ~= "" and typed or plan.default]
    elseif key == vim.keycode("<BS>") or key == "\8" or key == "\127" or key == "\21" then
      typed = ""
    elseif keys[key:lower()] then
      typed = key:lower()
    end
  until choice
  close(window)
  return choice
end

-- 警告 → 入力画面の順に出し、選ばれた swapchoice を返す。
function M.ask(plan, warning)
  for name, link in pairs(FALLBACK_LINKS) do
    vim.api.nvim_set_hl(0, "SwapExists" .. name, { default = true, link = link })
  end
  local keys = {}
  for _, option in ipairs(plan.options) do
    keys[option.key] = option.choice
  end
  local typed = show_warning(plan, warning, keys)
  local choice = typed and show_input(plan, keys, typed) or "q"
  vim.cmd("redraw")
  return choice
end

-- SwapExists の本体。選ばれた swapchoice と、swap の状態を返す。
function M.handle(swapname, file)
  local info = vim.fn.swapinfo(swapname)
  local state = M.classify(info, system_context(swapname))

  -- Vim の「NEWER than swap file!」と同じ比べ方（swap ファイル自体の更新時刻と比べる）
  local swap_stat, file_stat = uv.fs_stat(swapname), uv.fs_stat(file)
  local swap_time = swap_stat and swap_stat.mtime.sec
  local file_newer = swap_time and file_stat and file_stat.mtime.sec > swap_time or false

  local plan = M.plan(state, info, file_newer)
  local width = math.min(vim.o.columns - 6, 78)
  return M.ask(plan, M.warning_lines(plan, file, info, swap_time, file_newer, width)), state
end

-- 復元した内容を保存したら、古い swap は役目を終えている。残しておくと、次に開くたびにまたこの画面が出る。
local function remove_after_save(file, swapname)
  vim.api.nvim_create_autocmd("BufWritePost", {
    callback = function(args)
      if vim.fn.fnamemodify(args.file, ":p") ~= file then
        return
      end
      local current = vim.api.nvim_buf_call(args.buf, function()
        return vim.fn.swapname("%")
      end)
      if current ~= swapname and uv.fs_stat(swapname) and os.remove(swapname) then
        vim.notify("復元した内容を保存したので、古い swap ファイルを消しました", vim.log.levels.INFO)
      end
      return true -- 1 回だけ
    end,
  })
end

function M.setup()
  -- Neovim 標準の SwapExists は、別の nvim が開いているファイルを W325 の通知だけで
  -- そのまま編集できる状態で開く。同時編集になるので、こちらの警告に任せる。
  pcall(vim.api.nvim_del_augroup_by_name, "nvim.swapfile")

  vim.api.nvim_create_autocmd("SwapExists", {
    group = vim.api.nvim_create_augroup("swap_exists_ja", { clear = true }),
    desc = "swap ファイルが見つかったときの日本語の警告と入力画面",
    callback = function(args)
      -- UI が無い（--headless など）ときは、標準の動きに任せる
      if #vim.api.nvim_list_uis() == 0 then
        return
      end
      local swapname = vim.v.swapname
      local file = vim.fn.fnamemodify(args.file, ":p")
      local ok, choice, state = pcall(M.handle, swapname, file)
      if not ok then
        -- 失敗したら標準の画面に任せる
        vim.notify("swap_exists: " .. tostring(choice), vim.log.levels.WARN)
        return
      end
      vim.v.swapchoice = choice
      -- 別の PC の swap は、まだ使われているかもしれないので消さない
      if choice == "r" and state == "stale_dirty" then
        remove_after_save(file, swapname)
      end
    end,
  })
end

return M
