-- Neovim 内の Claude Code の画面で，Claude の Vim モードと Neovim のモードをつなぐ．
--
-- Claude が INSERT → NORMAL になったら（jj / Esc），Neovim のノーマルモードへ出てチャットを操作する．
--   チャット：j/k・矢印・v で選択・y でコピー・/ で検索など，Neovim のキーがそのまま使える
--             i / a / I / A で入力欄へ戻り Claude を INSERT に，Enter で入力欄へ（Claude は NORMAL のまま）
--             Ctrl-C で Claude を中断
-- 入力欄で Claude が NORMAL のとき：Esc でチャットへ戻る．Space と Ctrl-W は Neovim のキーとして扱う
-- 入力欄で Claude が INSERT のとき：Space と Ctrl-W はそのまま Claude へ送る（待ち時間なし）
-- チャットをスクロールしても，入力欄はステータスラインのヒントの真上より上へ行かない
--
-- Claude の状態は画面下部の表示で判定する．入力欄の下に "-- INSERT --" があれば INSERT，
-- 入力欄があって "-- INSERT --" がなければ NORMAL とみなす．

local M = {}

local RULE = "─"
local PROMPT = "❯"
local SCAN_LINES = 15
local BLANK_CHUNK = 50

local settings_cache = { stamp = nil, vim = false }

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

-- "insert" / "normal" / nil（Vim モードでない，確認ダイアログ中などで判定できない）
function M.vim_mode(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not M.is_claude_buf(buf) or not claude_vim_enabled(buf) then
    return nil
  end

  -- ターミナルのバッファには画面下の空き行も入っている．会話が短いと入力欄が画面の上のほうにあり，
  -- 末尾の数行が空行だけになるので，空行を飛ばしてから SCAN_LINES 行を見る．
  local last = content_end(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, math.max(0, last - SCAN_LINES), last, false)

  -- 入力欄は「罫線 / ❯ で始まる行 / … / 罫線」の形をしている
  local prompt_at
  for i = #lines, 2, -1 do
    if lines[i]:sub(1, #PROMPT) == PROMPT and is_rule(lines[i - 1]) then
      prompt_at = i
      break
    end
  end
  if not prompt_at then
    return nil
  end

  local footer_at
  for i = prompt_at + 1, #lines do
    if is_rule(lines[i]) then
      footer_at = i
      break
    end
  end
  if not footer_at then
    return nil
  end

  for i = footer_at + 1, #lines do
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

  -- チャット（Neovim のノーマルモード）のキー
  for _, key in ipairs({ "i", "a", "I", "A" }) do
    vim.keymap.set("n", key, to_input(buf, key), { buffer = buf, desc = "Claude: 入力欄へ (INSERT)" })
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
          -- /clear などで表示が短くなっても，入力欄が上に浮かないようにする
          for _, win in ipairs(vim.fn.win_findbuf(buf)) do
            pin_input(win)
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
end

function M.setup()
  local group = vim.api.nvim_create_augroup("ClaudeTerminalKeys", { clear = true })
  vim.api.nvim_create_autocmd("TermOpen", {
    group = group,
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        attach(args.buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("TermEnter", {
    group = group,
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        map_esc(args.buf)
      end
    end,
  })
  -- スクロールしたとき（マウス，Ctrl-E，Ctrl-D など）と，jj / Esc でチャットへ出たとき
  vim.api.nvim_create_autocmd("WinScrolled", {
    group = group,
    callback = function()
      for id in pairs(vim.v.event) do
        if id ~= "all" then
          pin_input(tonumber(id))
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("TermLeave", {
    group = group,
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        vim.schedule(function()
          pin_input(vim.api.nvim_get_current_win())
        end)
      end
    end,
  })
end

return M
