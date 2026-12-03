-- Neovim 内の Claude Code の画面で，Claude の Vim モードと Neovim のモードをつなぐ．
--
-- Claude が INSERT → NORMAL になったら（jj / Esc），Neovim のノーマルモードへ出てチャットを操作する．
--   チャット：j/k・矢印・v で選択・y でコピー・/ で検索など，Neovim のキーがそのまま使える
--             i / a / I / A で入力欄へ戻り Claude を INSERT に，Enter で入力欄へ（Claude は NORMAL のまま）
--             Ctrl-C で Claude を中断
-- 入力欄で Claude が NORMAL のとき：Esc でチャットへ戻る．Space と Ctrl-W は Neovim のキーとして扱う
-- 入力欄で Claude が INSERT のとき：Space と Ctrl-W はそのまま Claude へ送る（待ち時間なし）
-- チャットをスクロールしても，入力欄はステータスラインのヒントの真上より上へ行かない
-- チャットを上へスクロールして入力欄が見えなくなったら，ヒントの真上に入力欄を重ねて表示する
--
-- Claude の状態は画面下部の表示で判定する．入力欄の下の罫線（とその下の行）に "-- INSERT --" があれば INSERT，
-- 入力欄があって "-- INSERT --" がなければ NORMAL とみなす．

local M = {}

local RULE = "─"
local PROMPT = "❯"
local BLANK_CHUNK = 50
local INPUT_SCAN = 80
local WRAP_MARGIN = 4

local settings_cache = { stamp = nil, vim = false }

local group = vim.api.nvim_create_augroup("ClaudeTerminalKeys", { clear = true })
local floats = {} -- [Claude のウィンドウ] = 入力欄を重ねて表示するフロート
local is_float = {} -- [フロート] = true
local toplines = {} -- [Claude のウィンドウ] = 前回見たときの topline

-- Neovim から Claude を開くときに --settings で渡す設定（Vim モード，jj で NORMAL へ，描画は default（全画面オフ））
function M.settings_path()
  return vim.fs.joinpath(vim.fn.stdpath("config"), "claude", "settings.json")
end

-- ~/.claude/settings.json の editorMode が "vim" か（変更時だけ読み直す）
local function user_vim_enabled()
  local path = vim.fn.expand("~/.claude/settings.json")
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return false
  end

  local stamp = stat.mtime.sec .. ":" .. stat.mtime.nsec
  if settings_cache.stamp ~= stamp then
    settings_cache.stamp = stamp
    local ok, data = pcall(function()
      return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
    end)
    settings_cache.vim = ok and type(data) == "table" and data.editorMode == "vim"
  end
  return settings_cache.vim
end

local function is_rule(line)
  return line:sub(1, #RULE) == RULE
end

-- 入力欄の 1 行目．ふだんは ❯，! で始めたシェルモードでは !（後ろの空白はノーブレークスペース）で始まる
local function is_prompt(line)
  return line:sub(1, #PROMPT) == PROMPT or line:sub(1, 1) == "!"
end

function M.is_claude_buf(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "terminal" then
    return false
  end

  -- ターミナル名は term://<cwd>//<pid>:<cmd> なので，cwd ではなく cmd 部分で判定する
  local cmd = vim.api.nvim_buf_get_name(buf):match("^term://.*//%d+:(.*)$") or ""
  return cmd:lower():find("claude", 1, true) ~= nil
end

-- Spc cc（claudecode.nvim）で開いた Claude は settings_path() を渡しているので必ず Vim モード．
-- 自分で :terminal claude と打った場合などは ~/.claude/settings.json を見る．
local function claude_vim_enabled(buf)
  local ok, terminal = pcall(require, "claudecode.terminal")
  if ok and terminal.get_active_terminal_bufnr and terminal.get_active_terminal_bufnr() == buf then
    return true
  end
  return user_vim_enabled()
end

-- 空行でない最後の行の行番号（Claude の入力欄の下の表示．画面下の空き行は含めない）
local function content_end(buf)
  local last = vim.api.nvim_buf_line_count(buf)
  while last > 0 do
    local from = math.max(0, last - BLANK_CHUNK)
    local chunk = vim.api.nvim_buf_get_lines(buf, from, last, false)
    local i = #chunk
    while i > 0 and not chunk[i]:match("%S") do
      i = i - 1
    end
    if i > 0 then
      return from + i
    end
    last = from
  end
  return 0
end

-- 画面下部の行と，その中の入力欄の ❯ の行・下の罫線の行の位置（見つからなければ nil）
local function input_box(buf)
  -- ターミナルのバッファには画面下の空き行も入っている．会話が短いと入力欄が画面の上のほうにあり，
  -- 末尾の数行が空行だけになるので，空行を飛ばしてから見る．
  -- 入力が何行にもなると入力欄の上端が上へ伸びるので，INPUT_SCAN 行まで見る．
  local last = content_end(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, math.max(0, last - INPUT_SCAN), last, false)

  -- 入力欄は「罫線 / ❯ で始まる行 / … / 罫線」の形をしている
  local prompt_at
  for i = #lines, 2, -1 do
    if is_prompt(lines[i]) and is_rule(lines[i - 1]) then
      prompt_at = i
      break
    end
  end
  if not prompt_at then
    return nil
  end

  for i = prompt_at + 1, #lines do
    if is_rule(lines[i]) then
      return lines, prompt_at, i
    end
  end
end

-- "insert" / "normal" / nil（Vim モードでない，確認ダイアログ中などで判定できない）
function M.vim_mode(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not M.is_claude_buf(buf) or not claude_vim_enabled(buf) then
    return nil
  end

  local lines, _, footer_at = input_box(buf)
  if not lines then
    return nil
  end

  -- "-- INSERT --" は入力欄の下の罫線に載ることもある（"──-- INSERT -- ▶▶ auto mode on──" のように
  -- ヒントと並ぶ）ので，罫線の行も見る．ここを見落とすと INSERT を NORMAL と誤判定し，i / a が入力欄に文字として入る．
  for i = footer_at, #lines do
    if lines[i]:find("-- INSERT --", 1, true) then
      return "insert"
    end
  end

  -- / や @ の候補一覧が出ている間は，下部の表示が一覧に置き換わり "-- INSERT --" が消える．
  -- これを NORMAL とみなすと，/r と打った r が Neovim の r（1 文字置換）になり E21 になるので，判定しない．
  -- 一覧の行は "    /recap …"（4 文字字下げ）か，選択中なら "  ❯ /run …" の形をしている．
  for i = footer_at + 1, #lines do
    local line = lines[i]
    if line:match("%S") then
      if line:match("^    %S") or line:sub(1, 2 + #PROMPT + 1) == "  " .. PROMPT .. " " then
        return nil
      end
      break
    end
  end
  return "normal"
end

-- 入力欄に改行が入っているか．
-- 改行が入ると Claude は入力欄の下に "ctrl+g to edit in …" を出すが，"ctrl+y to paste deleted text" など
-- ほかのヒントに置き換わることもあるので，行の長さでも確かめる．
-- 折り返しも改行も，続きの行は 2 文字字下げの同じ形になる．続きの行の最初の語（語でなければ 1 文字）が
-- 前の行の後ろに余裕をもって収まるのに次の行へ回っているなら，折り返しではなく改行とみなす．
-- 右端の空きは Claude の描画しだいなので WRAP_MARGIN 列の余裕をとる．
function M.input_multiline(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local lines, prompt_at, footer_at = input_box(buf)
  if not lines then
    return false
  end

  for i = footer_at, #lines do
    if lines[i]:find("ctrl+g to edit in", 1, true) then
      return true
    end
  end

  local width = vim.fn.strdisplaywidth(lines[prompt_at - 1])
  for i = prompt_at + 1, footer_at - 1 do
    local body = lines[i]:gsub("^  ", "", 1)
    local head = body:match("^[%w%p]+") or vim.fn.strcharpart(body, 0, 1)
    local prev = vim.fn.strdisplaywidth((lines[i - 1]:gsub("%s+$", "")))
    if prev + 1 + vim.fn.strdisplaywidth(head) <= width - WRAP_MARGIN then
      return true
    end
  end
  return false
end

-- Claude が NORMAL なら Neovim のノーマルモードに出てからキーを渡し，そうでなければ Claude へ送る．
-- 返したキーは入力の先頭に入るので，続けて打ったキーより先に処理される．
-- （lhs と同じキーで始まる戻り値は再マップされないので，INSERT のときはそのまま Claude に届く）
local function route(buf, key)
  return function()
    if M.vim_mode(buf) == "normal" then
      return [[<C-\><C-n>]] .. key
    end
    return key
  end
end

-- Claude の入力へキーをそのまま送る
local function send(buf, keys)
  local chan = vim.bo[buf].channel
  if chan and chan > 0 then
    vim.api.nvim_chan_send(chan, keys)
  end
end

-- チャットをスクロールしても，入力欄（その下の Claude の表示）がウィンドウの一番下
-- ＝ステータスラインのヒントの真上より上へ行かないようにする．
-- 入力欄で打っている間（ターミナルモード）は Neovim が Claude の画面をそのまま映すので触らない．
-- 別のウィンドウにいるときは，Claude の出力を追いかける表示を崩さないよう，バッファの末尾までにとどめる．
local function pin_input(win)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if not M.is_claude_buf(buf) then
    return
  end
  local current = win == vim.api.nvim_get_current_win()
  if current and vim.api.nvim_get_mode().mode == "t" then
    return
  end

  local height = vim.api.nvim_win_get_height(win)
  local last = current and content_end(buf) or vim.api.nvim_buf_line_count(buf)
  local max_top = math.max(1, last - height + 1)
  vim.api.nvim_win_call(win, function()
    local view = vim.fn.winsaveview()
    if view.topline <= max_top then
      return
    end
    local so = vim.wo.scrolloff >= 0 and vim.wo.scrolloff or vim.o.scrolloff
    local max_lnum = math.max(max_top, max_top + height - 1 - math.min(so, math.floor((height - 1) / 2)))
    vim.fn.winrestview({ topline = max_top, lnum = math.min(view.lnum, max_lnum) })
  end)
end

-- 入力欄の一番上の罫線の行番号（last は content_end() の値）
local function input_top(buf, last)
  local from = math.max(0, last - INPUT_SCAN)
  local lines = vim.api.nvim_buf_get_lines(buf, from, last, false)
  for i = #lines, 2, -1 do
    if is_prompt(lines[i]) and is_rule(lines[i - 1]) then
      return from + i - 1
    end
  end
end

local function close_float(win)
  local fwin = floats[win]
  floats[win] = nil
  if fwin then
    is_float[fwin] = nil
    if vim.api.nvim_win_is_valid(fwin) then
      vim.api.nvim_win_close(fwin, true)
    end
  end
end

-- フロートの背景を Claude のウィンドウと同じ色にする
local function float_winhl(win)
  local map = {}
  for from, to in vim.wo[win].winhighlight:gmatch("([^:,]+):([^,]+)") do
    map[from] = to
  end
  local hl = map.Normal or "Normal"
  if win ~= vim.api.nvim_get_current_win() then
    local nc = map.NormalNC or "NormalNC"
    if next(vim.api.nvim_get_hl(0, { name = nc, link = false })) then
      hl = nc
    end
  end
  return ("Normal:%s,NormalNC:%s,NormalFloat:%s"):format(hl, hl, hl)
end

-- 入力欄（罫線から Claude の表示の最終行まで）が画面の下に隠れていたら，ウィンドウの一番下
-- ＝ヒントの真上にフロートを重ね，同じバッファの入力欄の部分を映す．本物と同じ色と形で見える．
-- （同じターミナルを小さいウィンドウでも映しても，Claude の画面サイズは縮まない）
-- フロートの高さを返す（出していなければ 0）
local function place_float(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local current = win == vim.api.nvim_get_current_win()
  if not M.is_claude_buf(buf) or (current and vim.api.nvim_get_mode().mode == "t") then
    close_float(win)
    return 0
  end

  local last = content_end(buf)
  local top = last > 0 and input_top(buf, last)
  local height = vim.api.nvim_win_get_height(win)
  local topline = vim.fn.line("w0", win)
  local h = top and last - top + 1 or 0
  if not top or h >= height or topline + height - 1 >= last then
    close_float(win)
    return 0
  end

  local info = vim.fn.getwininfo(win)[1]
  local config = {
    relative = "win",
    win = win,
    row = height - h,
    col = info.textoff,
    width = math.max(1, info.width - info.textoff),
    height = h,
    focusable = false,
    mouse = false,
  }
  local fwin = floats[win]
  if fwin and vim.api.nvim_win_is_valid(fwin) then
    vim.api.nvim_win_set_config(fwin, config)
  else
    fwin = vim.api.nvim_open_win(buf, false, vim.tbl_extend("force", config, {
      style = "minimal",
      noautocmd = true,
    }))
    floats[win] = fwin
    is_float[fwin] = true
    -- scrolloff があると，入力欄の罫線を一番上に置けず数行上から映ってしまう
    vim.wo[fwin].scrolloff = 0
  end
  vim.wo[fwin].winhighlight = float_winhl(win)
  vim.api.nvim_win_call(fwin, function()
    vim.fn.winrestview({ topline = top, lnum = top, col = 0, leftcol = 0 })
  end)
  return h
end

-- フロートを出している間は，チャットのカーソルがフロートの下に隠れないようにする．
-- 上へスクロールした（マウス，Ctrl-Y など）ならカーソルをフロートの上へ動かし，
-- カーソルを下へ動かした（j，検索など）なら，カーソルがフロートの上に来るまでチャットを下へスクロールする．
-- チャットをスクロールしたら true を返す
local function fit_cursor(win, h)
  local prev = toplines[win]
  if h == 0 or win ~= vim.api.nvim_get_current_win() or vim.api.nvim_get_mode().mode == "t" then
    return false
  end

  local visible = vim.api.nvim_win_get_height(win) - h
  local so = vim.wo[win].scrolloff >= 0 and vim.wo[win].scrolloff or vim.o.scrolloff
  so = math.min(so, math.floor((visible - 1) / 2))
  local topline = vim.fn.line("w0", win)
  local cursor = vim.api.nvim_win_get_cursor(win)
  local limit = topline + visible - 1 - so
  if cursor[1] <= limit then
    return false
  end

  if prev and topline < prev then
    vim.api.nvim_win_set_cursor(win, { math.max(topline, limit), cursor[2] })
    return false
  end
  vim.api.nvim_win_call(win, function()
    vim.fn.winrestview({ topline = cursor[1] - (visible - 1 - so) })
  end)
  return true
end

local function refresh(win)
  if is_float[win] or not vim.api.nvim_win_is_valid(win) then
    return
  end
  pin_input(win)
  if fit_cursor(win, place_float(win)) then
    pin_input(win)
    place_float(win)
  end
  toplines[win] = vim.fn.line("w0", win)
end

-- 入力欄の Esc：INSERT なら Claude を NORMAL にしてチャットへ，NORMAL ならそのままチャットへ．
-- 確認ダイアログなどではそのまま Claude へ送る．
-- snacks.nvim の Esc（2 回でノーマルへ）より後に設定するため，ターミナルモードに入るたびに付け直す．
local function map_esc(buf)
  vim.keymap.set("t", "<Esc>", function()
    local mode = M.vim_mode(buf)
    if mode == "insert" then
      return [[<Esc><C-\><C-n>]]
    elseif mode == "normal" then
      return [[<C-\><C-n>]]
    end
    return "<Esc>"
  end, { buffer = buf, nowait = true, expr = true, desc = "Claude: Esc (NORMAL ではチャットへ)" })
end

-- チャットから入力欄へ戻る．key を渡すと，Claude が NORMAL のときにそのキーも送る（i なら INSERT へ）
local function to_input(buf, key)
  return function()
    if key and M.vim_mode(buf) == "normal" then
      send(buf, key)
    end
    vim.cmd.startinsert()
  end
end

local function attach(buf)
  local opts = { buffer = buf, nowait = true, expr = true, remap = true }
  vim.keymap.set("t", "<Space>", route(buf, "<Space>"),
    vim.tbl_extend("force", opts, { desc = "Claude: Space (NORMAL では Neovim のキー)" }))
  vim.keymap.set("t", "<C-w>", route(buf, "<C-w>"),
    vim.tbl_extend("force", opts, { desc = "Claude: Ctrl-W (NORMAL ではウィンドウ操作)" }))
  map_esc(buf)

  -- Enter：入力が 1 行なら送信，複数行なら改行．Shift+Enter はその逆（1 行なら改行して複数行にし，複数行なら送信）．
  -- 振り分けるのは Claude が INSERT のときだけ．NORMAL や / の候補一覧では Claude の既定どおり
  -- （Enter は送信・決定，Shift+Enter は改行）にする．改行は Claude の改行キー Ctrl-J（\n）で送る．
  local function enter(shift)
    return function()
      local multi = M.vim_mode(buf) == "insert" and M.input_multiline(buf)
      send(buf, (multi ~= shift) and "\n" or "\r")
    end
  end
  vim.keymap.set("t", "<CR>", enter(false), { buffer = buf, desc = "Claude: 1 行なら送信，複数行なら改行" })
  vim.keymap.set("t", "<S-CR>", enter(true), { buffer = buf, desc = "Claude: 1 行なら改行，複数行なら送信" })

  -- チャット（Neovim のノーマルモード）のキー
  for _, key in ipairs({ "i", "a", "I", "A" }) do
    vim.keymap.set("n", key, to_input(buf, key), { buffer = buf, desc = "Claude: 入力欄へ (INSERT)" })
  end
  -- v / V はカーソルの位置で振り分ける．入力欄（入力の罫線より下）にあれば Claude の Visual へ渡し，
  -- チャットの上にあれば Neovim の Visual でチャットの文字を選べるようにする．
  for _, key in ipairs({ "v", "V" }) do
    vim.keymap.set("n", key, function()
      local last = content_end(buf)
      local top = last > 0 and input_top(buf, last)
      if top and vim.api.nvim_win_get_cursor(0)[1] >= top then
        to_input(buf, key)()
      else
        vim.api.nvim_feedkeys(key, "n", false)
      end
    end, { buffer = buf, desc = "Claude: 入力欄なら Visual，チャットなら Neovim の Visual" })
  end
  vim.keymap.set("n", "<CR>", to_input(buf), { buffer = buf, desc = "Claude: 入力欄へ (NORMAL のまま)" })
  vim.keymap.set("n", "<C-c>", function()
    send(buf, "\3")
  end, { buffer = buf, desc = "Claude: 中断" })

  -- Claude が INSERT → NORMAL になったら（jj など）チャットへ出る．
  -- 表示が変わるたびに 1 回だけ判定し，ステータスラインのヒントもまとめて更新する．
  local last_mode
  local checking, refreshing = false, false
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if not checking then
        checking = true
        vim.schedule(function()
          checking = false
          if not vim.api.nvim_buf_is_valid(buf) then
            return
          end
          local mode = M.vim_mode(buf)
          if last_mode == "insert" and mode == "normal"
            and vim.api.nvim_get_current_buf() == buf
            and vim.api.nvim_get_mode().mode == "t" then
            vim.cmd.stopinsert()
          end
          last_mode = mode
          -- /clear などで表示が短くなっても，入力欄が上に浮かないようにする．
          -- 入力欄の高さが変わったら（改行，/ の候補一覧など），重ねている入力欄も合わせる
          for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            refresh(win)
          end
        end)
      end

      if refreshing then
        return
      end
      refreshing = true
      vim.defer_fn(function()
        refreshing = false
        local ok, lualine = pcall(require, "lualine")
        if ok then
          lualine.refresh({ place = { "statusline" } })
        end
      end, 50)
    end,
  })

  -- チャットでカーソルを動かしたとき，重ねた入力欄の下にカーソルが隠れないようにする
  vim.api.nvim_create_autocmd("CursorMoved", {
    group = group,
    buffer = buf,
    callback = function()
      refresh(vim.api.nvim_get_current_win())
    end,
  })
end

function M.setup()
  vim.api.nvim_create_autocmd("TermOpen", {
    group = group,
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        attach(args.buf)
        -- 開いた直後だけ入力欄（INSERT）へ．あとで戻ってきたときは，チャットで見ていた位置のまま
        -- 通常モードで開く（claudecode.nvim の auto_insert = false と合わせる）
        local buf = args.buf
        vim.schedule(function()
          if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_get_current_buf() == buf then
            vim.cmd.startinsert()
          end
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd("TermEnter", {
    group = group,
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        map_esc(args.buf)
        close_float(vim.api.nvim_get_current_win())
      end
    end,
  })
  -- スクロールしたとき（マウス，Ctrl-E，Ctrl-D など）と，jj / Esc でチャットへ出たとき
  vim.api.nvim_create_autocmd("WinScrolled", {
    group = group,
    callback = function()
      for id in pairs(vim.v.event) do
        if id ~= "all" then
          refresh(tonumber(id))
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("TermLeave", {
    group = group,
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        vim.schedule(function()
          refresh(vim.api.nvim_get_current_win())
        end)
      end
    end,
  })
  -- Spc cc で隠したときなど，Claude のウィンドウが閉じたら重ねた入力欄も閉じる
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(args)
      local win = tonumber(args.match)
      if not win then
        return
      end
      toplines[win] = nil
      if is_float[win] then
        is_float[win] = nil
        for parent, fwin in pairs(floats) do
          if fwin == win then
            floats[parent] = nil
          end
        end
      elseif floats[win] then
        vim.schedule(function()
          close_float(win)
        end)
      end
    end,
  })
end

return M
