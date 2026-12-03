-- Visual モードで選んだ行を、構文解析に従って Tab で揃え直す。
-- 書き換えるのは選択範囲の行だけ。範囲外の行は基準として読むだけで，書き換えない。
--
-- 求めるもの（行番号は 1 始まり）:
--   階層 depth : Treesitter のインデント規則を一時バッファに当てて求める（元の空白は使わない）
--   単位 unit  : 元の空白から，関数ごとに「1 階層の幅」を多数決で求める（半角・全角は 1 列，タブは 'tabstop'）
--   先頭 head  : 関数の先頭行。範囲内なら，範囲外の兄弟の関数の先頭に揃える（無ければ親の先頭から）。
--                範囲外なら，その先頭の元の位置をそのまま基準にする。
--   本文       : 階層 = 先頭の階層 + (行の階層 - 先頭の階層)
--   出力       : 階層の数だけ Tab。
--
-- 範囲外の行のうち，同じ関数の行が新しいインデントとずれるものは書き換えず，行数を通知する。
-- 次の場合は何も書き換えない（理由を通知する）:
--   - 書き換えできないバッファ / 構文インデントが無い filetype / markdown
--   - Treesitter のパーサーが無い / 選択範囲に構文エラーがある
--   - 構文解析に失敗した
local M = {}

local UNSUPPORTED_FILETYPES = { markdown = true }

-- 関数・メソッド・クラスの定義（先頭行の位置を基準にする単位）
local FUNCTION_NODES = {
  ["function"] = true,
  function_declaration = true,
  function_definition = true,
  function_expression = true,
  function_item = true,
  local_function = true,
  method_declaration = true,
  method_definition = true,
  arrow_function = true,
  class_declaration = true,
  class_definition = true,
}

local FULLWIDTH = "　"
local SCRATCH_WIDTH = 4 -- 一時バッファで階層を数えるときの 1 階層の幅（結果は階層の数にだけ使う）
local MAX_LISTED_ROWS = 10

local function say(message, level)
  vim.notify("reindent: " .. message, level or vim.log.levels.INFO)
end

local function round(x)
  return math.floor(x + 0.5)
end

---多数決（同数なら小さい方）。空なら nil。
local function mode(counts)
  local best, best_count
  for value, count in pairs(counts) do
    if not best_count or count > best_count or (count == best_count and value < best) then
      best, best_count = value, count
    end
  end
  return best
end

---行頭の空白の表示幅と，空白を除いた残りを返す。
local function split_indent(line, tabstop)
  local col, i = 0, 1
  while i <= #line do
    local ch = line:sub(i, i)
    if ch == " " then
      col = col + 1
      i = i + 1
    elseif ch == "\t" then
      col = (math.floor(col / tabstop) + 1) * tabstop
      i = i + 1
    elseif line:sub(i, i + #FULLWIDTH - 1) == FULLWIDTH then
      col = col + 1
      i = i + #FULLWIDTH
    else
      break
    end
  end
  return col, line:sub(i)
end

---選択中の行番号（first <= last）を返し、Visual モードを抜ける。
local function take_visual_range()
  local anchor = vim.fn.line("v")
  local cursor = vim.fn.line(".")
  vim.cmd("normal! \27")
  return math.min(anchor, cursor), math.max(anchor, cursor)
end

---範囲内にある構文エラー（ERROR / MISSING）の行を返す（1 始まり）。無ければ nil。
local function first_error_row(node, first, last)
  if not node:has_error() then
    return nil
  end
  if node:type() == "ERROR" or node:missing() then
    local start_row, _, end_row = node:range()
    if start_row + 1 <= last and end_row + 1 >= first then
      return start_row + 1
    end
  end
  for child in node:iter_children() do
    local row = first_error_row(child, first, last)
    if row then
      return row
    end
  end
  return nil
end

---行 row（1 始まり）の col（0 始まりのバイト位置）が，それより前から始まる文字列・コメントの中か。
local function literal_checker(root)
  return function(row, col)
    local node = root:named_descendant_for_range(row - 1, col, row - 1, col)
    while node do
      local kind = node:type()
      if (kind:find("string", 1, true) or kind:find("comment", 1, true)) and node:start() < row - 1 then
        return true
      end
      node = node:parent()
    end
    return false
  end
end

---関数の定義を集める。各関数は { head, stop, parent }（行番号・1 始まり）。
local function collect_functions(root)
  local funcs = {}
  local function walk(node)
    if FUNCTION_NODES[node:type()] then
      local start_row, _, end_row = node:range()
      funcs[#funcs + 1] = { head = start_row + 1, stop = end_row + 1 }
    end
    for child in node:iter_children() do
      walk(child)
    end
  end
  walk(root)

  table.sort(funcs, function(a, b)
    if a.head ~= b.head then
      return a.head < b.head
    end
    return a.stop > b.stop
  end)
  -- 親は，自分より前に始まり自分を含む関数のうち最も後に始まるもの（最も内側）
  for i, f in ipairs(funcs) do
    for j = i - 1, 1, -1 do
      local candidate = funcs[j]
      if candidate.head < f.head and candidate.stop >= f.stop then
        f.parent = candidate
        break
      end
    end
  end
  return funcs
end

---一時バッファで構文解析する。全文ではなく，先頭の空白を半角に直した写しを使う
---（全角スペースは Lua などでは構文エラーになるため）。返すもの:
---  disp, rests : 各行の元の表示幅と，空白を除いた残り（元のバッファから）
---  error_row   : first..last の中の構文エラーの行（無ければ nil）
---  literal     : 行 → 文字列・コメントの中か
---  funcs       : 関数の定義
---  depths      : 行 → 階層（nvim-treesitter のインデント規則を `gg=G` して求める）
local function analyze(src, lines, first, last)
  local ft = vim.bo[src].filetype
  local lang = vim.treesitter.language.get_lang(ft) or ft
  local src_opts = vim.bo[src]
  local tabstop = src_opts.tabstop

  local disp, rests, normalized = {}, {}, {}
  for i, line in ipairs(lines) do
    disp[i], rests[i] = split_indent(line, tabstop)
    normalized[i] = string.rep(" ", disp[i]) .. rests[i]
  end

  local scratch = vim.api.nvim_create_buf(false, true)
  local saved_eventignore = vim.o.eventignore
  local result
  local ok, err = pcall(function()
    -- 一時バッファで FileType などの autocmd（LSP 起動など）を走らせない
    vim.o.eventignore = "all"
    vim.bo[scratch].filetype = ft
    vim.o.eventignore = saved_eventignore

    vim.api.nvim_buf_set_lines(scratch, 0, -1, false, normalized)
    vim.treesitter.start(scratch, lang)
    -- nvim-treesitter のインデントは表示中の範囲だけパースするので，全文を先に組み立てておく
    local root = vim.treesitter.get_parser(scratch, lang):parse()[1]:root()

    -- 木を使う分析は，バッファを書き換える（`=`）前に済ませる
    local is_literal_at = literal_checker(root)
    local literal = {}
    for row = 1, #lines do
      literal[row] = is_literal_at(row, disp[row])
    end
    local funcs = collect_functions(root)
    local error_row = first_error_row(root, first, last)

    local depths = {}
    if not error_row then
      vim.bo[scratch].indentexpr = src_opts.indentexpr
      vim.bo[scratch].cindent = src_opts.cindent
      vim.bo[scratch].lisp = src_opts.lisp
      vim.bo[scratch].expandtab = true
      vim.bo[scratch].tabstop = SCRATCH_WIDTH
      vim.bo[scratch].shiftwidth = SCRATCH_WIDTH
      vim.api.nvim_buf_call(scratch, function()
        vim.cmd("silent keepjumps normal! gg=G")
        for i = 1, #lines do
          depths[i] = round(vim.fn.indent(i) / SCRATCH_WIDTH)
        end
      end)
    end

    result = {
      disp = disp,
      rests = rests,
      literal = literal,
      funcs = funcs,
      depths = depths,
      error_row = error_row,
    }
  end)
  vim.o.eventignore = saved_eventignore
  pcall(vim.api.nvim_buf_delete, scratch, { force = true })
  if not ok then
    return nil, tostring(err)
  end
  return result
end

---選択範囲を揃える本体。成功したら true。
function M.reindent_range(first, last)
  local bufnr = vim.api.nvim_get_current_buf()
  local ft = vim.bo[bufnr].filetype

  if not vim.bo[bufnr].modifiable then
    say("このバッファは書き換えられません", vim.log.levels.WARN)
    return false
  end
  if UNSUPPORTED_FILETYPES[ft] then
    say(ft .. " は揃えない filetype です（ネストしたリストを壊すため）", vim.log.levels.WARN)
    return false
  end
  if vim.bo[bufnr].indentexpr == "" and not vim.bo[bufnr].cindent and not vim.bo[bufnr].lisp then
    say("この filetype には構文ベースのインデントがありません", vim.log.levels.WARN)
    return false
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  first = math.max(1, first)
  last = math.min(#lines, last)
  if first > last then
    say("揃える行がありません", vim.log.levels.WARN)
    return false
  end

  local analysis, analysis_err = analyze(bufnr, lines, first, last)
  if not analysis then
    say("構文の解析に失敗しました（" .. ft .. "）: " .. analysis_err, vim.log.levels.ERROR)
    return false
  end
  if analysis.error_row then
    say(("構文エラーのある行 %d 付近は揃えられません。先に直してください"):format(analysis.error_row), vim.log.levels.WARN)
    return false
  end

  local tabstop = vim.bo[bufnr].tabstop
  local shiftwidth = vim.bo[bufnr].shiftwidth
  local disp, rests, depths = analysis.disp, analysis.rests, analysis.depths
  local funcs = analysis.funcs
  local literal = analysis.literal

  local head_map = {} -- 行 → その行を先頭とする最も外側の関数
  for _, f in ipairs(funcs) do
    local current = head_map[f.head]
    if not current or f.stop > current.stop then
      head_map[f.head] = f
    end
  end

  local function innermost_body(row)
    local best
    for _, f in ipairs(funcs) do
      if f.head < row and row <= f.stop and (not best or f.head > best.head) then
        best = f
      end
    end
    return best
  end

  local function in_range(row)
    return row >= first and row <= last
  end

  -- 単位: 各関数の本文の元の幅から，1 階層の幅を多数決で求める
  local file_counts = {}
  for _, f in ipairs(funcs) do
    local counts = {}
    for row = f.head + 1, math.min(f.stop, #lines) do
      if rests[row] ~= "" and not literal[row] then
        local diff = depths[row] - depths[f.head]
        local width = disp[row] - disp[f.head]
        if diff >= 1 and width > 0 and width % diff == 0 then
          local value = width / diff
          counts[value] = (counts[value] or 0) + 1
          file_counts[value] = (file_counts[value] or 0) + 1
        end
      end
    end
    f.unit = mode(counts)
  end
  local file_unit = mode(file_counts) or (shiftwidth > 0 and shiftwidth) or tabstop
  local function unit_of(f)
    return f.unit or file_unit
  end
  local function parent_unit(f)
    return f.parent and unit_of(f.parent) or file_unit
  end

  -- 範囲外の兄弟（同じ親・同じ階層）の先頭のうち，最も近いもの（上を優先）
  local function nearest_sibling(f)
    local above, below
    for _, g in ipairs(funcs) do
      if g ~= f and g.parent == f.parent and depths[g.head] == depths[f.head] and not in_range(g.head) then
        if g.head < f.head and (not above or g.head > above.head) then
          above = g
        elseif g.head > f.head and (not below or g.head < below.head) then
          below = g
        end
      end
    end
    return above or below
  end

  local head_memo = {}
  local head_level
  head_level = function(f)
    if head_memo[f] then
      return head_memo[f]
    end
    local level
    if not in_range(f.head) then
      -- 範囲外の先頭は動かさない。その元の位置を階層に直して基準にする
      level = round(disp[f.head] / parent_unit(f))
    else
      local sibling = nearest_sibling(f)
      if sibling then
        level = round(disp[sibling.head] / parent_unit(sibling))
      elseif f.parent then
        level = head_level(f.parent) + depths[f.head] - depths[f.parent.head]
      else
        level = depths[f.head]
      end
    end
    head_memo[f] = level
    return level
  end

  local function row_level(row)
    local head = head_map[row]
    if head then
      return head_level(head)
    end
    local f = innermost_body(row)
    if not f then
      return depths[row]
    end
    return head_level(f) + depths[row] - depths[f.head]
  end

  -- 範囲内の書き換え
  local out = {}
  local changed, literal_skipped = 0, 0
  for row = first, last do
    local line = lines[row]
    local rest = rests[row]
    local new_line
    if literal[row] then
      if rest ~= "" then
        literal_skipped = literal_skipped + 1
      end
      new_line = line
    elseif rest == "" then
      new_line = ""
    else
      new_line = string.rep("\t", math.max(0, row_level(row))) .. rest
    end
    if new_line ~= line then
      changed = changed + 1
    end
    out[#out + 1] = new_line
  end

  -- 範囲外のズレの確認（書き換えず，行数を通知する）
  local affected = {}
  for _, f in ipairs(funcs) do
    if f.head <= last and f.stop >= first then
      affected[f] = true
    end
  end
  local misaligned = {}
  for row = 1, #lines do
    if not in_range(row) and rests[row] ~= "" and not head_map[row] and not literal[row] then
      local f = innermost_body(row)
      if f and affected[f] then
        local predicted = row_level(row) * tabstop
        if disp[row] ~= predicted then
          misaligned[#misaligned + 1] = row
        end
      end
    end
  end

  if changed > 0 then
    vim.api.nvim_buf_set_lines(bufnr, first - 1, last, false, out)
    local col = (out[1]:find("[^\t]") or (#out[1] + 1)) - 1
    pcall(vim.api.nvim_win_set_cursor, 0, { first, col })
  end

  local message = changed > 0 and ("%d 行を揃えました（1 階層 = Tab 1 個）"):format(changed) or "変更はありません"
  if literal_skipped > 0 then
    message = message .. ("。文字列・コメント内の %d 行は変えていません"):format(literal_skipped)
  end
  say(message)

  if #misaligned > 0 then
    local listed = {}
    for i = 1, math.min(#misaligned, MAX_LISTED_ROWS) do
      listed[#listed + 1] = tostring(misaligned[i])
    end
    local rows = table.concat(listed, ", ") .. (#misaligned > MAX_LISTED_ROWS and ", …" or "")
    say(
      ("範囲外の %d 行が新しいインデントとずれています（行 %s）。範囲を広げて揃え直してください"):format(#misaligned, rows),
      vim.log.levels.WARN
    )
  end
  return true
end

---Visual モードの選択範囲を揃える（キーマップ用）。
function M.reindent_visual()
  local first, last = take_visual_range()
  M.reindent_range(first, last)
end

return M
