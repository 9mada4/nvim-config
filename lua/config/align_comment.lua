-- Visual モードで選んだ行の「行末コメント」を，選択範囲の上にある最も近い行末コメントの列に揃える。
--
--   コメント記号 : vim.bo.commentstring の %s より前（前後の空白は除く）。例: `-- %s` → `--`
--   基準の列     : 選択の最初の行から上へ向かって最初に見つかる行末コメントの開始列（表示幅）。
--                  上に無ければ，選択範囲のコード部分で最も長い行の幅 + 1 に揃える。
--   書き換え     : コード部分の末尾の空白を削り，基準の列まで「空白」で詰める（Tab 文字は使わない）。
--                  コードが基準の列より長いときは空白 1 つだけ空ける。
--
-- 行末コメントの見つけ方:
--   Treesitter のパーサーがあれば，コメントのノードがその位置から始まるものだけを採る
--   （文字列の中に同じ記号があっても，行末コメントとして扱わない）。
--   パーサーが無ければ，引用符（" ' `）の外にある最初のコメント記号を採る。
-- 次の行は書き換えない: コメントだけの行，行末コメントの無い行。
-- 書き換えは 1 回の undo で戻せる。
local M = {}

local function say(message, level)
  vim.notify("align_comment: " .. message, level or vim.log.levels.INFO)
end

---commentstring から，コメント記号（%s より前）を取り出す。無ければ nil。
local function comment_marker()
  local left = vim.bo.commentstring:match("^(.-)%%s")
  if not left then
    return nil
  end
  left = vim.trim(left)
  return left ~= "" and left or nil
end

---Treesitter のパーサーを持つか。持つなら，ノードを引けるように構文木を作っておく（埋め込み言語も含む）。
local function has_parser(bufnr)
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, nil, { error = false })
  if not ok or not parser then
    return false
  end
  return pcall(parser.parse, parser, true)
end

---(row, col)（どちらも 0 始まり）から，コメントのノードが始まっているか。
local function comment_starts_at(bufnr, row, col)
  local ok, node = pcall(vim.treesitter.get_node, { bufnr = bufnr, pos = { row, col }, ignore_injections = false })
  if not ok then
    return false
  end
  while node do
    if node:type():find("comment") then
      local start_row, start_col = node:range()
      if start_row == row and start_col == col then
        return true
      end
    end
    node = node:parent()
  end
  return false
end

---パーサーが無いとき: 引用符の外にあり，行頭の空白以外が前にある最初のコメント記号の位置（0 始まり）。
local function marker_col_by_pattern(line, marker)
  local quote
  local i = 1
  while i <= #line do
    local ch = line:sub(i, i)
    if ch == "\\" then
      i = i + 2
    elseif quote then
      if ch == quote then
        quote = nil
      end
      i = i + 1
    elseif ch == '"' or ch == "'" or ch == "`" then
      quote = ch
      i = i + 1
    elseif line:sub(i, i + #marker - 1) == marker then
      return i - 1
    else
      i = i + 1
    end
  end
  return nil
end

---行末コメントの開始位置（0 始まりのバイト位置）を返す。コメントだけの行・無い行は nil。
local function trailing_comment_col(bufnr, row, line, marker, use_treesitter)
  if not line:find(marker, 1, true) then
    return nil
  end
  local col
  if use_treesitter then
    local from = 1
    while true do
      local found = line:find(marker, from, true)
      if not found then
        break
      end
      if comment_starts_at(bufnr, row, found - 1) then
        col = found - 1
        break
      end
      from = found + 1
    end
  else
    col = marker_col_by_pattern(line, marker)
  end
  if not col then
    return nil
  end
  -- コメントの前が空白だけなら，コメントだけの行
  if line:sub(1, col):match("^%s*$") then
    return nil
  end
  return col
end

---行をコード部分（末尾の空白なし）とコメント部分に分ける。
local function split_line(line, col)
  return (line:sub(1, col):gsub("%s+$", "")), line:sub(col + 1)
end

---first..last（1 始まり）の行末コメントを揃える。揃えた行数を返す（何もしなければ 0）。
function M.align_range(first, last)
  local bufnr = vim.api.nvim_get_current_buf()
  if not vim.bo[bufnr].modifiable then
    say("このバッファは書き換えできません", vim.log.levels.WARN)
    return 0
  end
  local marker = comment_marker()
  if not marker then
    say("コメント記号が分かりません（commentstring が空）", vim.log.levels.WARN)
    return 0
  end
  local use_treesitter = has_parser(bufnr)

  -- 選択範囲の行末コメントを集める
  local targets = {}
  local lines = vim.api.nvim_buf_get_lines(bufnr, first - 1, last, false)
  for i, line in ipairs(lines) do
    local col = trailing_comment_col(bufnr, first - 2 + i, line, marker, use_treesitter)
    if col then
      local code, comment = split_line(line, col)
      targets[#targets + 1] = { row = first - 2 + i, code = code, comment = comment, width = vim.fn.strdisplaywidth(code) }
    end
  end
  if #targets == 0 then
    say("選択範囲に行末コメントがありません")
    return 0
  end

  -- 基準の列: 上へ向かって最初の行末コメント。無ければ最長のコード + 1
  local reference
  for row = first - 2, 0, -1 do
    local line = vim.api.nvim_buf_get_lines(bufnr, row, row + 1, false)[1]
    local col = trailing_comment_col(bufnr, row, line, marker, use_treesitter)
    if col then
      reference = vim.fn.strdisplaywidth(line:sub(1, col))
      break
    end
  end
  if not reference then
    local longest = 0
    for _, target in ipairs(targets) do
      longest = math.max(longest, target.width)
    end
    reference = longest + 1
  end

  -- 1 回のコマンドの中で書き換えるので，undo は 1 回で戻る
  local changed = 0
  for _, target in ipairs(targets) do
    local padding = math.max(reference - target.width, 1)
    local new_line = target.code .. string.rep(" ", padding) .. target.comment
    local old_line = vim.api.nvim_buf_get_lines(bufnr, target.row, target.row + 1, false)[1]
    if new_line ~= old_line then
      vim.api.nvim_buf_set_lines(bufnr, target.row, target.row + 1, false, { new_line })
      changed = changed + 1
    end
  end
  say(("%d 行の行末コメントを列 %d に揃えました"):format(changed, reference + 1))
  return changed
end

---Visual モードの選択範囲を揃える（キーマップ用）。
function M.align_visual()
  local anchor = vim.fn.line("v")
  local cursor = vim.fn.line(".")
  vim.cmd("normal! \27")
  M.align_range(math.min(anchor, cursor), math.max(anchor, cursor))
end

return M
