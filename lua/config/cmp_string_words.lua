-- 文字列（" ' `）の中で、バッファにある文字列リテラルと識別子を補完候補に出す nvim-cmp ソース。
--   family["Ea|"]          → Ea_J_mol（ほかの場所の "Ea_J_mol" から）
--   family["|"]            → [ の直後で引用符を開いた時点で一覧を出す（.get(" も同じ）
--   require("config.cm|")  → config.cmp_footer_hint など
--   open(p, encoding="|")  → utf-8 / utf-8-sig / cp932 など決まった値（Python の encoding= のとき）
-- LSP は文字列の中ではほとんど候補を返さないので、その穴を埋める。
-- 三連引用符（docstring など）・コメント・空白を含む文章の文字列の中では出さない。
-- Markdown など文章のファイルでは ` の中（インラインコード）だけを対象にする。
local M = {}

M.name = "string_words"

-- ' を文字列に使わない言語（Rust の 'a、Lisp の 'sym など）は " だけ
local DOUBLE_ONLY = {
  rust = true, haskell = true, ocaml = true, lisp = true, scheme = true, clojure = true, elm = true,
}
-- 文章を書くファイルは ` だけ（" や ' は地の文の引用なので補完しない）
local PROSE = {
  markdown = true, text = true, gitcommit = true, NeogitCommitMessage = true, octo = true, [""] = true,
}
local MAX_LINES = 20000 -- これより長いバッファは読まない（重くなるので）
local AROUND_CURSOR = 5000 -- 今のバッファはカーソルの前後この行数だけ読む
local MAX_CANDIDATE_CHARS = 48

-- 候補と入力中の語に使える文字（英数字・_・- . /・非 ASCII）
M.keyword_pattern = [[\%(\w\|[-./]\|[^\x00-\x7f]\)*]]
local CANDIDATE = "^[%w_%-%./\128-\255]+$"
local IDENTIFIER = "[%a_][%w_]*"

-- 引数名ごとに決まった値の候補。{ ファイルタイプ, 引数名, 値の一覧, 候補の横に出す説明 }
-- 引用符の直前が「引数名=」のときだけ出す。値を足したいときはここに書く。
local KNOWN_VALUES = {
  {
    filetype = "python",
    argument = "encoding",
    description = "文字コード",
    values = { "utf-8", "steps-post", "utf-8-sig", "cp932", "shift_jis", "euc-jp", "utf-16", "latin-1", "ascii" },
  },
}

---@param filetype string
---@return table<string, boolean>
function M.quotes_for(filetype)
  if PROSE[filetype] then
    return { ["`"] = true }
  end
  if DOUBLE_ONLY[filetype] then
    return { ['"'] = true }
  end
  return { ['"'] = true, ["'"] = true, ["`"] = true }
end

---commentstring から行コメントの開始記号を取り出す（"# %s" → "#"）。
---@return string|nil
function M.comment_leader(commentstring)
  local leader = vim.trim((commentstring or ""):match("^(.-)%%s") or "")
  if leader == "" then
    return nil
  end
  return leader
end

---1 行を左から読み、文字列リテラルを返す。
---各要素: { quote, open（引用符の位置）, close（閉じ引用符の位置。閉じていなければ nil）, triple }
---コメントが始まったらそこで止める。
---@param line string
---@param quotes table<string, boolean>
---@param leader string|nil
function M.scan(line, quotes, leader)
  local literals = {}
  local i, n = 1, #line
  local current
  while i <= n do
    local c = line:sub(i, i)
    if current then
      local q = current.quote
      if c == "\\" and q ~= "`" then
        i = i + 2
      elseif current.triple and line:sub(i, i + 2) == q:rep(3) then
        current.close = i + 2
        current = nil
        i = i + 3
      elseif not current.triple and c == q then
        current.close = i
        current = nil
        i = i + 1
      else
        i = i + 1
      end
    elseif leader and line:sub(i, i + #leader - 1) == leader then
      break
    elseif quotes[c] then
      local triple = line:sub(i, i + 2) == c:rep(3)
      current = { quote = c, open = i, triple = triple }
      literals[#literals + 1] = current
      i = i + (triple and 3 or 1)
    else
      i = i + 1
    end
  end
  return literals
end

local function literal_content(line, literal)
  local width = literal.triple and 3 or 1
  local last = literal.close and (literal.close - width) or #line
  return line:sub(literal.open + width, last)
end

---カーソルの前の文字列から、いま文字列の中にいるかを調べる。
---中にいれば { quote, open, content（開き引用符からカーソルまで）} を返す。
---@param before string カーソルより前の行の内容
---@return table|nil
function M.context(before, filetype, commentstring)
  local literals = M.scan(before, M.quotes_for(filetype), M.comment_leader(commentstring))
  local last = literals[#literals]
  if not last or last.close or last.triple then
    return nil
  end
  return { quote = last.quote, open = last.open, content = before:sub(last.open + 1) }
end

---引用符の直前が KNOWN_VALUES の「引数名=」なら、その値の一覧を返す。
---@return table|nil
function M.known_values(before, context, filetype)
  local head = before:sub(1, context.open - 1)
  for _, spec in ipairs(KNOWN_VALUES) do
    if spec.filetype == filetype and head:match("%f[%w_]" .. spec.argument .. "%s*=%s*$") then
      return spec
    end
  end
  return nil
end

---何も打っていなくても一覧を出してよい位置か（x[" や x.get(" や encoding=" の直後）。
function M.wants_list_on_open(before, context, filetype)
  local head = before:sub(1, context.open - 1)
  return head:match("%[%s*$") ~= nil
    or head:match("%.get%(%s*$") ~= nil
    or M.known_values(before, context, filetype) ~= nil
end

local function char_count(text)
  local ok, count = pcall(vim.str_utfindex, text, "utf-32")
  return ok and count or #text
end

local function add(list, seen, word)
  if not seen[word] then
    seen[word] = true
    list[#list + 1] = word
  end
end

---行の集まりから候補（文字列リテラルの中身・識別子）を集める。
local function collect_lines(lines, quotes, leader, strings, words, seen_strings, seen_words)
  for _, line in ipairs(lines) do
    for _, literal in ipairs(M.scan(line, quotes, leader)) do
      if literal.close and not literal.triple then
        local content = literal_content(line, literal)
        if content:match(CANDIDATE) and char_count(content) <= MAX_CANDIDATE_CHARS then
          add(strings, seen_strings, content)
        end
      end
    end
    for word in line:gmatch(IDENTIFIER) do
      if #word >= 2 then
        add(words, seen_words, word)
      end
    end
  end
end

local cache = {}

---ほかのバッファの候補（changedtick が変わるまで使い回す）。
local function other_buffer_candidates(bufnr, filetype)
  local tick = vim.api.nvim_buf_get_changedtick(bufnr)
  local entry = cache[bufnr]
  if entry and entry.tick == tick and entry.filetype == filetype then
    return entry
  end
  entry = { tick = tick, filetype = filetype, strings = {}, words = {} }
  if vim.api.nvim_buf_line_count(bufnr) <= MAX_LINES then
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    collect_lines(
      lines,
      M.quotes_for(filetype),
      M.comment_leader(vim.bo[bufnr].commentstring),
      entry.strings,
      entry.words,
      {},
      {}
    )
  end
  cache[bufnr] = entry
  return entry
end

---候補を集める。今の行は入力中の文字列リテラルを取り除いてから読む（打ちかけの語を候補にしないため）。
---@return string[] strings, string[] words
function M.candidates(bufnr, row, col)
  if bufnr == 0 then
    bufnr = vim.api.nvim_get_current_buf()
  end
  local filetype = vim.bo[bufnr].filetype
  local quotes = M.quotes_for(filetype)
  local leader = M.comment_leader(vim.bo[bufnr].commentstring)
  local strings, words, seen_strings, seen_words = {}, {}, {}, {}

  local line_count = vim.api.nvim_buf_line_count(bufnr)
  local first = math.max(0, row - 1 - AROUND_CURSOR)
  local last = math.min(line_count, row + AROUND_CURSOR)
  local lines = vim.api.nvim_buf_get_lines(bufnr, first, last, false)
  local index = row - first
  local line = lines[index] or ""
  local before = line:sub(1, col)
  local context = M.context(before, filetype, vim.bo[bufnr].commentstring)
  if context then
    local stripped = line:sub(1, context.open - 1)
    for _, literal in ipairs(M.scan(line, quotes, leader)) do
      if literal.open == context.open and literal.close then
        stripped = stripped .. line:sub(literal.close + 1)
      end
    end
    lines[index] = stripped
  else
    -- 文字列の外なら打ちかけの識別子だけ除く
    lines[index] = before:gsub("[%w_]+$", "") .. line:sub(col + 1)
  end
  collect_lines(lines, quotes, leader, strings, words, seen_strings, seen_words)

  for _, other in ipairs(vim.api.nvim_list_bufs()) do
    if
      other ~= bufnr
      and vim.api.nvim_buf_is_loaded(other)
      and vim.bo[other].buftype == ""
      and vim.bo[other].filetype == filetype
    then
      local entry = other_buffer_candidates(other, filetype)
      for _, word in ipairs(entry.strings) do
        add(strings, seen_strings, word)
      end
      for _, word in ipairs(entry.words) do
        add(words, seen_words, word)
      end
    end
  end
  return strings, words
end

local source = {}

function source.new()
  return setmetatable({}, { __index = source })
end

function source:get_debug_name()
  return M.name
end

function source:get_keyword_pattern()
  return M.keyword_pattern
end

function source:get_trigger_characters()
  return { '"', "'", "`" }
end

function source:complete(params, callback)
  local bufnr = vim.api.nvim_get_current_buf()
  local before = params.context.cursor_before_line
  local filetype = vim.bo[bufnr].filetype
  local context = M.context(before, filetype, vim.bo[bufnr].commentstring)
  if not context then
    return callback({ items = {}, isIncomplete = false })
  end

  -- 空白を含む文字列は文章（メッセージなど）なので出さない。キーや名前を書くときだけにする
  if context.content:find("%s") then
    return callback({ items = {}, isIncomplete = false })
  end

  local typed = before:sub(params.offset)
  if typed == "" and not M.wants_list_on_open(before, context, filetype) then
    return callback({ items = {}, isIncomplete = false })
  end

  local items, seen = {}, {}
  local kinds = require("cmp").lsp.CompletionItemKind
  local function push(word, kind, group, description)
    if word ~= typed and not seen[word] then
      seen[word] = true
      items[#items + 1] = {
        label = word,
        kind = kind,
        dup = 0,
        sortText = group .. word,
        labelDetails = { description = description },
      }
    end
  end
  -- encoding=" のように値が決まっている引数では、その値だけを出す（バッファの単語は混ぜない）
  local known = M.known_values(before, context, filetype)
  if known then
    for index, value in ipairs(known.values) do
      push(value, kinds.EnumMember, string.format("%02d", index), known.description)
    end
    return callback({ items = items, isIncomplete = false })
  end

  local cursor = params.context.cursor
  local strings, words = M.candidates(bufnr, cursor.row, cursor.col - 1)
  for _, word in ipairs(strings) do
    push(word, kinds.Value, "0", "文字列")
  end
  for _, word in ipairs(words) do
    push(word, kinds.Text, "1", "単語")
  end
  callback({ items = items, isIncomplete = false })
end

function M.register()
  local cmp = require("cmp")
  for _, registered in ipairs(cmp.get_registered_sources()) do
    if registered.name == M.name then
      return
    end
  end
  cmp.register_source(M.name, source.new())
end

return M
