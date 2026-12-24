-- swap ファイルが見つかったとき (E325) の画面を、短い日本語の 2 画面に置き換える。
--
--   1. 警告     何が起きたかと、おすすめのキーを出す（橙の枠）
--   2. 入力欄   標準と同じ英語の 1 行（[O]pen Read-Only, (E)dit anyway, ...）を黄色の枠に出す
--
-- 標準の画面は英語の長い文章で、何を選べばよいか分からなかった。
-- ここでは swapinfo() で swap の持ち主を調べ、状況ごとにおすすめを変える。
-- 入力欄の並び・キー・既定は標準のままで、おすすめのキーだけを緑にする。
-- Enter は標準と同じ [O]（読み取り専用）で、おすすめとは限らない。
-- 保存していない変更が消えるもの（d）や同時編集になるもの（e）は、おすすめにしない。
-- d をおすすめにするのは、保存していない変更が無いと分かっているときだけ。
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
-- 確かめられなければ nil。
function M.process_is_vim(pid)
  if vim.fn.has("win32") == 1 then
    -- Windows には ps が無いので、Neovim の API でプログラム名（nvim.exe など）を調べる
    local ok, process = pcall(vim.api.nvim_get_proc, pid)
    if not ok or type(process) ~= "table" or not process.name then
      return nil
    end
    return process.name:lower():find("vim", 1, true) ~= nil
  end
  if vim.fn.executable("ps") ~= 1 then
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
    is_vim = M.process_is_vim,
  }
end

local function stamp(time)
  return os.date("%m/%d %H:%M", time)
end

-- 状況ごとの説明を作る。
-- title: 警告の見出し（省くと「swap ファイルが残っています」）/ notes: 警告の説明
-- key: おすすめのキー / advice: おすすめの説明（最初の「 key 」を緑にする）/ hint: 補足
function M.plan(state, info, file_newer)
  local crashed = "前回の nvim が正常に終了しなかったので、swap が残っています。"

  if state == "stale_clean" then
    return {
      notes = { crashed, "保存していない変更はありません。" },
      key = "d",
      advice = "安全なので、基本は d でOKです。swap を消して普通に開きます。",
    }
  end

  if state == "stale_dirty" then
    if file_newer then
      -- 復元すると、swap の後に保存した内容を古い内容で上書きしてしまうかもしれない
      return {
        notes = {
          crashed,
          "保存していない変更が残っていますが、ファイルはそのあとに更新されています。",
          "r（復元）だと古い内容に戻るかもしれず、d だと残っている変更が消えます。",
        },
        key = "o",
        advice = "まずは o でOKです。読み取り専用で開くだけなので、何も消えません。",
        hint = "中身を見てから開き直して、r（復元）か d（消す）を選べます。",
      }
    end
    return {
      notes = { crashed, "保存していない変更が残っています。d を選ぶと、その変更は消えます。" },
      key = "r",
      advice = "基本は r でOKです。保存していない変更を復元して開きます。",
      hint = "途中で英語の画面が出たら Enter。内容を確かめて :w で保存すれば完了です。",
    }
  end

  if state == "alive" then
    return {
      title = "別の nvim で開いています",
      notes = {
        ("別の nvim (PID %s) が、このファイルを開いています。"):format(info.pid),
        "両方で編集すると、片方の変更が消えます。",
      },
      key = "o",
      advice = "見るだけなら o でOKです。読み取り専用で開きます。",
      hint = "編集したいときは q でやめて、開いているほうの nvim で続けてください。",
    }
  end

  if state == "foreign" then
    local notes = {
      ("別の PC (%s) が、このファイルを開いているかもしれません。"):format(info.host or "?"),
      "この PC からは、まだ開いているか確かめられません。",
    }
    if info.dirty ~= 0 then
      notes[#notes + 1] = "保存していない変更があります。d を選ぶと、その変更は消えます。"
    end
    return {
      title = "別の PC で開いているかもしれません",
      notes = notes,
      key = "o",
      advice = "基本は o でOKです。読み取り専用で開くだけなので、何も消えません。",
      hint = "編集したいときは q でやめて、その PC の nvim を閉じてから開いてください。",
    }
  end

  return {
    notes = {
      "swap ファイルが壊れているなどで、中身を読めません。",
      "保存していない変更があったかどうかは分かりません。",
    },
    key = "o",
    advice = "まずは o でOKです。読み取り専用で開くだけなので、何も消えません。",
    hint = "ファイルの中身に問題が無ければ、開き直して d（消す）を選べます。",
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

-- 警告の行を作る。1 行は { {文字, 色}, ... } で表す。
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

  -- おすすめのキーは、背景も塗って目立たせる
  local from, to = plan.advice:find(" " .. plan.key .. " ", 1, true)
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
      -- Windows の Neovim はユーザー名の代わりに 0 を書くので、PC の名前だけを出す
      local owner = info.user:find("^%d+$") and info.host or (info.user .. "@" .. info.host)
      text = ("%s  (%s)"):format(text, owner)
    end
    lines[#lines + 1] = { { fit(text, max_width), "SwapExistsNote" } }
    if file_newer then
      lines[#lines + 1] = { { "ファイルの更新: swap より新しい", "SwapExistsNote" } }
    end
  end
  return lines
end

-- テーマに SwapExists* がないときの色（tokyonight では tokyonight.lua で上書きされる）
local FALLBACK_LINKS = {
  Normal = "NormalFloat",
  WarnBorder = "DiagnosticWarn",
  WarnTitle = "DiagnosticWarn",
  File = "Title",
  Note = "Comment",
  Advice = "DiagnosticOk",
  AdviceKey = "DiagnosticOk",
}

local ns = vim.api.nvim_create_namespace("swap_exists")

-- 警告を出して、Enter なら true、Esc なら false を返す。
-- 現在のウィンドウは変えない。SwapExists の中ではバッファを切り替えられないため。
local function show_warning(plan, lines)
  for name, link in pairs(FALLBACK_LINKS) do
    vim.api.nvim_set_hl(0, "SwapExists" .. name, { default = true, link = link })
  end
  local title = (" ⚠ %s "):format(plan.title or "swap ファイルが残っています")
  local footer = " Enter 次へ（選ぶ画面）  Esc 開かずにやめる "

  local texts, marks = {}, {}
  -- 枠の文字も切れない幅にする。画面が狭いときは折り返す
  local width = math.max(vim.fn.strdisplaywidth(title), vim.fn.strdisplaywidth(footer)) + 2
  for row, line in ipairs(lines) do
    local text = " "
    for _, segment in ipairs(line) do
      if segment[2] then
        marks[#marks + 1] = { row - 1, #text, #text + #segment[1], segment[2] }
      end
      text = text .. segment[1]
    end
    texts[row] = text
    width = math.max(width, vim.fn.strdisplaywidth(text) + 1)
  end
  width = math.max(1, math.min(width, vim.o.columns - 4))
  local height = 0
  for _, text in ipairs(texts) do
    height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(text) / width))
  end
  height = math.max(1, math.min(height, vim.o.lines - 4))

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, texts)
  for _, mark in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4] })
  end
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 2),
    col = math.max(0, math.floor((vim.o.columns - width - 2) / 2)),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    title = title,
    title_pos = "center",
    footer = footer,
    footer_pos = "right",
    zindex = 250,
    focusable = false,
    noautocmd = true,
  })
  vim.wo[win].wrap = true
  vim.wo[win].winhighlight = table.concat({
    "Normal:SwapExistsNormal",
    "NormalFloat:SwapExistsNormal",
    "FloatBorder:SwapExistsWarnBorder",
    "FloatTitle:SwapExistsWarnTitle",
    "FloatFooter:SwapExistsWarnTitle",
  }, ",")

  local answer
  while answer == nil do
    vim.cmd("redraw")
    local ok, key = pcall(vim.fn.getcharstr)
    if not ok or key == "\27" or key == "\3" then
      answer = false
    elseif key == "\r" or key == "\n" then
      answer = true
    end
  end
  pcall(vim.api.nvim_win_close, win, true)
  vim.cmd("redraw")
  return answer
end

-- `nvim ファイル名` で起動したときは、ファイルを開く時点で noice.nvim がまだ動いていない。
-- そのままだと入力欄が黄色の枠にならず、画面下のコマンドラインに出るので、先に動かす。
-- noice は起動の途中だと準備を VimEnter まで遅らせるので、登録された処理をここで呼ぶ。
-- うまくいかなくても、画面下のコマンドラインで同じように選べる。
local function start_noice()
  if vim.v.vim_did_enter == 1 or package.loaded["noice"] then
    return
  end
  local ok, lazy = pcall(require, "lazy")
  if not ok then
    return
  end
  local known = {}
  for _, autocmd in ipairs(vim.api.nvim_get_autocmds({ event = "VimEnter" })) do
    known[autocmd.id or 0] = true
  end
  lazy.load({ plugins = { "noice.nvim" } })
  for _, autocmd in ipairs(vim.api.nvim_get_autocmds({ event = "VimEnter" })) do
    if autocmd.id and not known[autocmd.id] and type(autocmd.callback) == "function" then
      vim.api.nvim_del_autocmd(autocmd.id)
      autocmd.callback()
    end
  end
end

-- 標準の画面と同じ選択肢（Neovim の memline.c と同じ文字と順番）。
-- 別の nvim が開いているあいだは、標準と同じく「Delete it」を出さない。
function M.choices(state)
  local labels = { "&Open Read-Only", "&Edit anyway", "&Recover", "&Delete it", "&Quit", "&Abort" }
  if state == "alive" then
    table.remove(labels, 4)
  end
  return labels
end

-- 入力欄の行の中で、おすすめのキー（"(D)" や "[O]"）がある桁を返す。無ければ nil。
function M.key_range(line, labels, key)
  for i, label in ipairs(labels) do
    if label:sub(2, 2):lower() == key then
      -- confirm() は、既定（1 番目）のキーを [ ]、ほかを ( ) で囲む
      local shown = (i == 1 and "[%s]%s" or "(%s)%s"):format(label:sub(2, 2), label:sub(3))
      local from = line:find(shown, 1, true)
      return from and from - 1, from and from + 2
    end
  end
end

-- 入力欄は noice が描くので、文字の色を直接は選べない。
-- 画面を描くたびに呼ばれる処理を登録して、noice の枠の中のおすすめのキーにだけ緑を重ねる。
-- 戻り値の関数を呼ぶと、登録を外す。noice が無いときは色が付かないだけで、同じように選べる。
local function highlight_key(labels, key)
  local input_ns = vim.api.nvim_create_namespace("swap_exists_input")
  vim.api.nvim_set_decoration_provider(input_ns, {
    on_win = function(_, _, buf)
      if vim.bo[buf].filetype ~= "noice" then
        return false
      end
      for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        local from, to = M.key_range(line, labels, key)
        if from then
          vim.api.nvim_buf_set_extmark(buf, input_ns, row - 1, from, {
            end_col = to,
            hl_group = "SwapExistsAdvice",
            priority = 5000, -- noice の文字色より上
            ephemeral = true,
          })
        end
      end
      return false
    end,
  })
  return function()
    vim.api.nvim_set_decoration_provider(input_ns, {})
  end
end

-- 警告 → 入力欄の順に出し、選ばれた swapchoice を返す。どちらも Esc なら開かずにやめる。
-- メッセージを付けて confirm() を呼ぶと、noice は水色の Confirm の枠に出す。
-- 空にすると、標準の画面のあとに出ていたものと同じ黄色の枠に、選択肢の 1 行だけが出る。
function M.ask(state, plan, warning)
  if not show_warning(plan, warning) then
    return "q"
  end
  pcall(start_noice)
  local labels = M.choices(state)
  local clear_highlight = highlight_key(labels, plan.key)
  local ok, index = pcall(vim.fn.confirm, "", table.concat(labels, "\n"), 1)
  clear_highlight()
  -- 標準の画面では Esc を押すとそのまま編集が始まるので、ここでは「やめる」にする
  local label = ok and labels[index]
  return label and label:sub(2, 2):lower() or "q"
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
  return M.ask(state, plan, M.warning_lines(plan, file, info, swap_time, file_newer, width)), state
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
    desc = "swap ファイルが見つかったときの日本語の警告と入力欄",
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
      -- 別の nvim や別の PC の swap は、まだ使われているかもしれないので消さない
      if choice == "r" and (state == "stale_dirty" or state == "stale_clean") then
        remove_after_save(file, swapname)
      end
    end,
  })
end

return M
