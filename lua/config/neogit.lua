local M = {}
local active_commits = {}
local hint_namespace = vim.api.nvim_create_namespace("nvim-config-neogit-hints")
-- ヒントの行数。コンフリクト中は3行目が増えるので、update_hints が #lines に合わせて更新する。
M.hint_rows = 2

-- Popup actions already run in Neogit's async context. Reject index changes
-- during generation, and always ask Git to open Neogit's normal editor (-e).
function M.commit(mode)
  local async = require("neogit.lib.async")
  local repository = require("neogit.lib.git.repository")
  local repo = repository.instance(vim.fn.getcwd())
  local root = repo.worktree_root
  local edit_path = vim.fs.normalize(vim.fs.joinpath(repo.worktree_git_dir, "COMMIT_EDITMSG"))
  if active_commits[edit_path] then
    vim.notify("コミットメッセージを生成・編集中です", vim.log.levels.INFO)
    return
  end
  active_commits[edit_path] = true

  local cleanup
  local ok, err = pcall(function()
    local system = async.wrap(function(argv, callback)
      vim.system(argv, { cwd = root, text = true }, vim.schedule_wrap(callback))
    end, 2)
    local function index_tree()
      local result = system({ "git", "write-tree" })
      if result.code ~= 0 or result.signal ~= 0 then
        error("ステージ済みの変更を読み込めませんでした: " .. (result.stderr or ""))
      end
      return result.stdout
    end
    local tree = index_tree()
    local commit_message = require("config.commit_message")
    local message, supplement = async.wrap(commit_message.prepare, 3)(mode, root)
    if not message then
      return
    end
    repository.instance(root)
    async.wrap(function(callback)
      repo:dispatch_refresh { source = "generated_commit", callback = callback }
    end, 1)()
    if index_tree() ~= tree then
      vim.notify("生成中にステージ内容が変わりました。もう一度生成してください", vim.log.levels.WARN)
      return
    end
    cleanup = commit_message.generated_editor(edit_path, supplement)
    repository.instance(root)
    -- Deliberately omit popup flags (especially --all and --reuse-message).
    require("neogit.client").wrap(require("neogit.lib.git").cli.commit.edit.message(message), {
      autocmd = "NeogitCommitComplete",
      msg = { success = "Committed", fail = "Commit failed" },
      interactive = true,
      show_diff = require("neogit.config").values.commit_editor.show_staged_diff,
    })
  end)
  if cleanup then
    cleanup()
  end
  active_commits[edit_path] = nil
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

-- コンフリクト中の状態を返す。rebase / merge / cherry-pick 中で unmerged があるときだけ値を返す。
-- files: unmerged のファイル名（ソート済み）、oid: 今適用しようとしているコミットの短縮ハッシュ。
function M.conflict_state()
  local ok, repo = pcall(function()
    return require("neogit.lib.git.repository").instance()
  end)
  if not ok or not repo or repo.worktree_root == "" then
    return nil
  end
  local function read(...)
    local f = io.open(vim.fs.joinpath(repo.worktree_git_dir, ...), "r")
    if not f then
      return nil
    end
    local text = f:read("*l")
    f:close()
    return text and text:match("^%s*(%x+)")
  end
  -- 「最新」のコミット。rebase は REBASE_HEAD を最優先にする。
  -- REBASE_HEAD は rebase-merge / rebase-apply のどちらの方式でも、コンフリクトで止まったときに git が書く。
  -- stopped-sha は rebase-merge にしか無く、Neogit の Rebasing の現在行（done の最終行）は最後の手段。
  local oid = read("REBASE_HEAD") or read("rebase-merge", "stopped-sha")
  local rebase = repo.state.rebase
  if not oid and rebase.status ~= "none" and rebase.current then
    oid = rebase.items[rebase.current].oid
  end
  oid = oid or read("MERGE_HEAD") or read("CHERRY_PICK_HEAD")
  -- どの操作の途中でもなければ、通常時に git を呼ばずに終わる。
  if not oid then
    return nil
  end

  local root = repo.worktree_root
  local status = require("neogit.lib.git.status")
  local files = {}
  for _, item in ipairs(repo.state.unstaged.items or {}) do
    if status.is_unmerged(item.mode) then
      files[#files + 1] = item.name
    end
  end
  -- Neogit の状態から取れないとき（初回更新前など）は git に直接聞く。
  if #files == 0 then
    local result = vim.system({ "git", "diff", "--name-only", "--diff-filter=U" }, { cwd = root, text = true }):wait()
    if result.code == 0 then
      files = vim.split(vim.trim(result.stdout or ""), "\n", { trimempty = true })
    end
  end
  if #files == 0 then
    return nil
  end
  table.sort(files)
  -- 短縮の長さは git の設定（core.abbrev）に合わせる。
  local result = vim.system({ "git", "rev-parse", "--short", oid }, { cwd = root, text = true }):wait()
  return { files = files, oid = result.code == 0 and vim.trim(result.stdout) or oid:sub(1, 7) }
end

-- Neogit exposes disable_hint, but no builder for the status hint. Virtual
-- lines use only Neovim APIs and leave Neogit's buffer rows/selection intact.
function M.update_hints(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= "NeogitStatus" then
    return
  end
  local mappings = require("neogit.config").values.mappings
  local function entry(set, action, label)
    local keys = {}
    for key, value in pairs(mappings[set]) do
      local override = set == "popup" and mappings.status[key]
      if value == action and not override then
        keys[#keys + 1] = key:gsub("<[Tt][Aa][Bb]>", "Tab")
      end
    end
    table.sort(keys)
    -- 項目ごとの色は tokyonight.lua の on_highlights で NeogitHint<Label>(Key) として設定する。
    -- 他のテーマでも表示が崩れないよう、未定義なら従来のグループにリンクしておく。
    local group = "NeogitHint" .. label
    vim.api.nvim_set_hl(0, group .. "Key", { link = "NeogitPopupActionKey", default = true })
    vim.api.nvim_set_hl(0, group, { link = "NeogitSubtleText", default = true })
    return {
      { keys[1] or "<unmapped>", group .. "Key" },
      { " " .. label, group },
    }
  end
  local function line(entries)
    local chunks = {}
    for i, spec in ipairs(entries) do
      if i > 1 then
        chunks[#chunks + 1] = { " | ", "NeogitSubtleText" }
      end
      vim.list_extend(chunks, entry(unpack(spec)))
    end
    return chunks
  end
  local function key_of(set, action)
    local keys = {}
    for key, value in pairs(mappings[set]) do
      if value == action then
        keys[#keys + 1] = key:gsub("<[Tt][Aa][Bb]>", "Tab"):gsub("<[Cc][Rr]>", "Enter")
      end
    end
    table.sort(keys)
    return keys[1] or "<unmapped>"
  end
  local lines = {
    line({
      { "status", "Toggle", "Diff" },
      { "status", "Stage", "Stage" },
      { "status", "Unstage", "Unstage" },
      { "popup", "CommitPopup", "Commit" },
      { "status", "Discard", "Discard" },
    }),
    line({
      { "popup", "PullPopup", "Pull" },
      { "popup", "PushPopup", "Push" },
      { "popup", "StashPopup", "Stash" },
      { "popup", "HelpPopup", "Help" },
      { "status", "Close", "Close" },
    }),
  }
  -- rebase / merge / cherry-pick でコンフリクトしている間だけ、3行目に手順を出す。
  -- Enter（GoToFile）でファイルを開いて解消する。diffview は入れていないので、
  -- 差分の確認は Neogit の Tab（Toggle）でその場に展開する。
  local conflict = M.conflict_state()
  if conflict then
    vim.api.nvim_set_hl(0, "NeogitHintConflict", { link = "DiagnosticWarn", default = true })
    vim.api.nvim_set_hl(0, "NeogitHintConflictFile", { link = "NeogitPopupActionKey", default = true })
    vim.api.nvim_set_hl(0, "NeogitHintConflictHash", { link = "NeogitPopupActionKey", default = true })
    local text = "NeogitSubtleText"
    local chunks = { { "Conflict!", "NeogitHintConflict" }, { " ", text } }
    for i, file in ipairs(conflict.files) do
      if i > 1 then
        chunks[#chunks + 1] = { ", ", text }
      end
      chunks[#chunks + 1] = { file, "NeogitHintConflictFile" }
    end
    chunks[#chunks + 1] = {
      string.format("%sを選択して%s→Diffで確認、%s→編集してください。",
        #conflict.files > 1 and "のいずれか" or "", key_of("status", "Toggle"), key_of("status", "GoToFile")),
      text,
    }
    vim.list_extend(chunks, { { "最新は", text }, { conflict.oid, "NeogitHintConflictHash" }, { "です。", text } })
    lines[#lines + 1] = chunks
  end
  M.hint_rows = #lines
  vim.api.nvim_buf_set_extmark(buf, hint_namespace, 0, 0, {
    id = 1,
    right_gravity = false,
    virt_lines = lines,
    virt_lines_above = true,
  })
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    vim.api.nvim_win_call(win, function()
      local view = vim.fn.winsaveview()
      -- 行数が減ったときも余分な filler を残さないよう、常に #lines に合わせる。
      if view.topline == 1 and view.topfill ~= #lines then
        view.topfill = #lines
        vim.fn.winrestview(view)
      end
    end)
  end
end

-- 開いた直後は Unstaged changes の見出しにカーソルを置く（s → c g → :wq → P p の流れをすぐ始められる）。
-- Unstaged changes が無ければ Untracked files、どちらも無ければ Neogit の位置のまま。
-- 見出しで s を押すとそのセクション全体がステージされる。
-- 返り値は移動先の行番号（動かさなかったときは nil）。
M.initial_cursor_titles = { "Unstaged changes", "Untracked files" }

function M.focus_initial_section(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= "NeogitStatus" then
    return nil
  end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for _, title in ipairs(M.initial_cursor_titles) do
    for row, text in ipairs(lines) do
      -- 見出しは「Unstaged changes (2)」の形。ファイル名などと取り違えないよう行頭で見る。
      if text:sub(1, #title) == title then
        for _, win in ipairs(vim.fn.win_findbuf(buf)) do
          vim.api.nvim_win_set_cursor(win, { row, 0 })
        end
        return row
      end
    end
  end
  return nil
end

function M.setup_hints()
  local group = vim.api.nvim_create_augroup("NvimConfigNeogitHints", { clear = true })
  -- カーソルを移すのは開いた直後の最初の更新だけ。バッファを作った時（FileType は一度だけ）に印を付け、
  -- 最初の NeogitStatusRefreshed で移して印を消す。以降の更新ではカーソル位置に触らない。
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "NeogitStatus",
    callback = function(args)
      vim.b[args.buf].nvim_config_neogit_initial_cursor = true
    end,
  })
  vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
    group = group,
    callback = function(args)
      if vim.bo[args.buf].filetype == "NeogitStatus" then
        vim.schedule(function()
          M.update_hints(args.buf)
        end)
      end
    end,
  })
  -- Filler rows above line 1 are only shown while topfill > 0. Cursor motions
  -- such as k/gg reset it to 0, so restore it whenever line 1 is at the top.
  vim.api.nvim_create_autocmd({ "WinScrolled", "CursorMoved" }, {
    group = group,
    callback = function()
      local buf = vim.api.nvim_get_current_buf()
      if vim.bo[buf].filetype ~= "NeogitStatus" then
        return
      end
      local view = vim.fn.winsaveview()
      if view.topline == 1 and view.topfill < M.hint_rows then
        view.topfill = M.hint_rows
        vim.fn.winrestview(view)
      end
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "NeogitStatusRefreshed",
    callback = function()
      vim.schedule(function()
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          M.update_hints(buf)
          if vim.api.nvim_buf_is_valid(buf) and vim.b[buf].nvim_config_neogit_initial_cursor then
            vim.b[buf].nvim_config_neogit_initial_cursor = nil
            M.focus_initial_section(buf)
          end
        end
      end)
    end,
  })
end

-- Neogit のコミット画面は現在のブランチ名（main など）を matchadd で強調する。
-- 単語の区切りを見ないので main.py や test_main の一部まで緑になり、本文が読みにくい。
-- コメント行の "On branch main" は gitcommit の構文ハイライトでも色が付くので、この強調は消す。
M.commit_editor_match_groups = { NeogitBranch = true, NeogitRemote = true }

function M.clear_commit_editor_matches(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    for _, match in ipairs(vim.fn.getmatches(win)) do
      if M.commit_editor_match_groups[match.group] then
        pcall(vim.fn.matchdelete, match.id, win)
      end
    end
  end
end

function M.setup_commit_editor()
  local group = vim.api.nvim_create_augroup("NvimConfigNeogitCommitEditor", { clear = true })
  -- Neogit は FileType のあとに matchadd するので、次のループで消す。
  vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
    group = group,
    callback = function(args)
      if vim.bo[args.buf].filetype == "gitcommit" then
        vim.schedule(function()
          M.clear_commit_editor_matches(args.buf)
        end)
      end
    end,
  })
end

return M
