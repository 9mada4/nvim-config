-- コンフリクトしたファイルを開くと、VS Code のように各コンフリクトで残す側を選ぶモードに入る。
--   ↑ / ↓  Current（<<<<<<< 側）/ Incoming（>>>>>>> 側）を選ぶ
--   Enter   決定して次のコンフリクトへ。最後まで終わったら保存してファイルを閉じる
-- それ以外のキーは普段どおり。モードに入るのは git が unmerged と判定したファイルだけ。
local M = {}
M.namespace = vim.api.nvim_create_namespace("nvim-config-conflict-pick")

local START, BASE, MID, FINISH = "^<<<<<<<", "^|||||||", "^=======$", "^>>>>>>>"

-- バッファ内のコンフリクトを上から順に返す。行番号は 1 始まり。
-- diff3 形式（||||||| の共通祖先）は選択肢に含めない。
function M.conflicts(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local list, current = {}, nil
  for row, line in ipairs(lines) do
    if line:find(START) then
      current = { start = row, ours_label = vim.trim(line:sub(8)) }
    elseif current and line:find(BASE) and not current.base then
      current.base = row
    elseif current and line:find(MID) and not current.mid then
      current.mid = row
    elseif current and current.mid and line:find(FINISH) then
      current.finish = row
      current.theirs_label = vim.trim(line:sub(8))
      local ours_end = (current.base or current.mid) - 1
      current.ours = vim.list_slice(lines, current.start + 1, ours_end)
      current.theirs = vim.list_slice(lines, current.mid + 1, row - 1)
      list[#list + 1] = current
      current = nil
    end
  end
  return list
end

-- カーソルのあるコンフリクト。カーソルが外にあれば、その下で最初のもの（なければ先頭）。
local function active(buf, list)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  for _, conflict in ipairs(list) do
    if row >= conflict.start and row <= conflict.finish then
      return conflict
    end
  end
  for _, conflict in ipairs(list) do
    if conflict.start > row then
      return conflict
    end
  end
  return list[1]
end

local function set_highlights()
  vim.api.nvim_set_hl(0, "ConflictPickChosen", { link = "DiffAdd", default = true })
  vim.api.nvim_set_hl(0, "ConflictPickOther", { link = "Comment", default = true })
  vim.api.nvim_set_hl(0, "ConflictPickHint", { link = "DiagnosticInfo", default = true })
  vim.api.nvim_set_hl(0, "ConflictPickKey", { link = "Special", default = true })
end

-- 選んでいる側を色付けし、残す側の見出しと操作の案内を出す。
function M.render(buf)
  vim.api.nvim_buf_clear_namespace(buf, M.namespace, 0, -1)
  local state = vim.b[buf].conflict_pick
  if not state then
    return
  end
  local list = M.conflicts(buf)
  local conflict = active(buf, list)
  if not conflict then
    return
  end
  set_highlights()
  local ours = state.side == "ours"
  local function paint(first, last, group)
    for row = first, last do
      vim.api.nvim_buf_set_extmark(buf, M.namespace, row - 1, 0, { line_hl_group = group, priority = 200 })
    end
  end
  paint(conflict.start, conflict.mid - 1, ours and "ConflictPickChosen" or "ConflictPickOther")
  paint(conflict.mid, conflict.finish, ours and "ConflictPickOther" or "ConflictPickChosen")
  -- 解消済みの数も数えて「全体の何件目か」を出す。
  local index = 0
  for i, item in ipairs(list) do
    if item.start == conflict.start then
      index = i
    end
  end
  local total = math.max(state.total or #list, #list)
  index = index + total - #list
  local function label(chosen, name, detail)
    return { { chosen and "▶ " or "  ", "ConflictPickKey" }, { name, chosen and "ConflictPickKey" or "ConflictPickOther" },
      { detail ~= "" and (" " .. detail) or "", "ConflictPickOther" } }
  end
  vim.api.nvim_buf_set_extmark(buf, M.namespace, conflict.start - 1, 0, {
    virt_text = label(ours, "Current", conflict.ours_label),
    virt_lines = {
      {
        { string.format("コンフリクト %d/%d  ", index, total), "ConflictPickHint" },
        { "↑↓", "ConflictPickKey" }, { " で選択  ", "ConflictPickHint" },
        { "Enter", "ConflictPickKey" }, { " で決定", "ConflictPickHint" },
      },
    },
    virt_lines_above = true,
  })
  vim.api.nvim_buf_set_extmark(buf, M.namespace, conflict.finish - 1, 0, {
    virt_text = label(not ours, "Incoming", conflict.theirs_label),
  })
end

local function jump(conflict)
  vim.api.nvim_win_set_cursor(0, { conflict.start, 0 })
  -- 上に出す案内の行まで見えるようにする。
  vim.cmd("normal! zz")
end

local function stop(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  vim.b[buf].conflict_pick = nil
  vim.api.nvim_buf_clear_namespace(buf, M.namespace, 0, -1)
  for _, lhs in ipairs({ "<Up>", "<Down>", "<CR>" }) do
    pcall(vim.keymap.del, "n", lhs, { buffer = buf })
  end
  pcall(vim.api.nvim_del_augroup_by_name, "NvimConfigConflictPick" .. buf)
end

-- 全部終わったら保存して閉じ、Neogit が使えれば開き直して続き（ステージなど）をしやすくする。
local function finish(buf)
  stop(buf)
  vim.api.nvim_buf_call(buf, function()
    vim.cmd("silent update")
  end)
  vim.notify("コンフリクトをすべて解消しました。保存して閉じます", vim.log.levels.INFO)
  vim.cmd("bdelete " .. buf)
  if package.loaded["neogit"] then
    vim.cmd("Neogit")
  end
end

function M.choose(buf, side)
  local state = vim.b[buf].conflict_pick
  if not state then
    return
  end
  state.side = side
  vim.b[buf].conflict_pick = state
  local conflict = active(buf, M.conflicts(buf))
  if conflict then
    jump(conflict)
  end
  M.render(buf)
end

function M.accept(buf)
  local state = vim.b[buf].conflict_pick
  local list = M.conflicts(buf)
  local conflict = active(buf, list)
  if not state or not conflict then
    return finish(buf)
  end
  local keep = state.side == "ours" and conflict.ours or conflict.theirs
  vim.api.nvim_buf_set_lines(buf, conflict.start - 1, conflict.finish, false, keep)
  list = M.conflicts(buf)
  if #list == 0 then
    return finish(buf)
  end
  -- 決定した箇所の次（なければ先頭）へ進む。新しい箇所は Current を選んだ状態から始める。
  local after = conflict.start + #keep
  local next_conflict = list[1]
  for _, item in ipairs(list) do
    if item.start >= after then
      next_conflict = item
      break
    end
  end
  vim.b[buf].conflict_pick = { side = "ours", total = state.total }
  jump(next_conflict)
  M.render(buf)
end

function M.start(buf)
  if vim.b[buf].conflict_pick or #M.conflicts(buf) == 0 then
    return
  end
  vim.b[buf].conflict_pick = { side = "ours", total = #M.conflicts(buf) }
  local opts = { buffer = buf, nowait = true }
  vim.keymap.set("n", "<Up>", function() M.choose(buf, "ours") end, vim.tbl_extend("force", opts, { desc = "Current を選ぶ" }))
  vim.keymap.set("n", "<Down>", function() M.choose(buf, "theirs") end, vim.tbl_extend("force", opts, { desc = "Incoming を選ぶ" }))
  vim.keymap.set("n", "<CR>", function() M.accept(buf) end, vim.tbl_extend("force", opts, { desc = "選んだ側で解消" }))
  -- 手で編集したり u で戻したりしても、表示を今のマーカーに合わせる。
  local group = vim.api.nvim_create_augroup("NvimConfigConflictPick" .. buf, { clear = true })
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "CursorMoved" }, {
    group = group,
    buffer = buf,
    callback = function()
      if #M.conflicts(buf) == 0 then
        stop(buf)
      else
        M.render(buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", { group = group, buffer = buf, callback = function() stop(buf) end })
  local first = M.conflicts(buf)[1]
  local win = vim.fn.bufwinid(buf)
  if win ~= -1 then
    vim.api.nvim_win_call(win, function()
      jump(first)
    end)
  end
  M.render(buf)
end

-- git が unmerged と言うファイルだけ対象にする（マーカーを文字として含むだけのファイルは除く）。
function M.maybe_start(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or vim.bo[buf].buftype ~= "" or vim.b[buf].conflict_pick then
    return
  end
  if #M.conflicts(buf) == 0 then
    return
  end
  local dir = vim.fn.fnamemodify(name, ":h")
  vim.system({ "git", "-C", dir, "ls-files", "--unmerged", "--", name }, { text = true }, vim.schedule_wrap(function(result)
    if result.code == 0 and vim.trim(result.stdout or "") ~= "" and vim.api.nvim_buf_is_valid(buf) then
      M.start(buf)
    end
  end))
end

function M.setup()
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufWinEnter" }, {
    group = vim.api.nvim_create_augroup("NvimConfigConflictPickStart", { clear = true }),
    callback = function(args)
      M.maybe_start(args.buf)
    end,
  })
end

return M
