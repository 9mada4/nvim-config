-- Neovim 内の Claude Code の画面で，Claude の Vim モードに合わせてキーを振り分ける．
--
-- Claude が INSERT のとき：Space と Ctrl-W はそのまま Claude へ送る（待ち時間なし）
-- Claude が NORMAL のとき：Space と Ctrl-W を Neovim のキーとして扱う
--   Space cc で Claude を閉じる，Ctrl-W h/j/k/l で移動，Ctrl-W L で右へ寄せる など
--
-- Claude の状態は画面下部の表示で判定する．入力欄の下に "-- INSERT --" があれば INSERT，
-- 入力欄があって "-- INSERT --" がなければ NORMAL とみなす．

local M = {}

local RULE = "─"
local PROMPT = "❯"
local SCAN_LINES = 15

local settings_cache = { stamp = nil, vim = false }

-- Neovim から Claude を開くときに --settings で渡す設定（Vim モード，jj で NORMAL へ）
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

-- "insert" / "normal" / nil（Vim モードでない，確認ダイアログ中などで判定できない）
function M.vim_mode(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not M.is_claude_buf(buf) or not claude_vim_enabled(buf) then
    return nil
  end

  local count = vim.api.nvim_buf_line_count(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, math.max(0, count - SCAN_LINES), count, false)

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

local function attach(buf)
  local opts = { buffer = buf, nowait = true, expr = true, remap = true }
  vim.keymap.set("t", "<Space>", route(buf, "<Space>"),
    vim.tbl_extend("force", opts, { desc = "Claude: Space (NORMAL では Neovim のキー)" }))
  vim.keymap.set("t", "<C-w>", route(buf, "<C-w>"),
    vim.tbl_extend("force", opts, { desc = "Claude: Ctrl-W (NORMAL ではウィンドウ操作)" }))

  -- Claude の表示が変わったらステータスラインのヒントを更新する（まとめて 1 回）
  local pending = false
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if pending then
        return
      end
      pending = true
      vim.defer_fn(function()
        pending = false
        local ok, lualine = pcall(require, "lualine")
        if ok then
          lualine.refresh({ place = { "statusline" } })
        end
      end, 50)
    end,
  })
end

function M.setup()
  vim.api.nvim_create_autocmd("TermOpen", {
    group = vim.api.nvim_create_augroup("ClaudeTerminalKeys", { clear = true }),
    callback = function(args)
      if M.is_claude_buf(args.buf) then
        attach(args.buf)
      end
    end,
  })
end

return M
