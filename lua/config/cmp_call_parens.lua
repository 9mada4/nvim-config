-- 引数を取らない関数・メソッド（bit_length() など）を補完で確定した直後に ( を打つと、
-- () を入れてカーソルを括弧の外（後ろ）に置く。引数がある関数や、シグネチャが
-- 分からない場合はこれまでどおり autopairs の (|) になる。
local M = {}

local ns = vim.api.nvim_create_namespace("cmp_call_parens")
local pending = {}
-- 候補 → LSP に問い合わせて詳しくした候補（シグネチャは問い合わせないと分からない言語が多い）
local resolved_items = setmetatable({}, { __mode = "k" })

local IGNORED_PARAMS = { self = true, cls = true, this = true, void = true }
local FUNCTION_KINDS = { [2] = true, [3] = true } -- Method, Function

---text 中の位置 open（"(" または "<"）から対応する閉じ括弧までの中身と、閉じ括弧の位置。
local function balanced(text, open)
  local opener = text:sub(open, open)
  local closer = opener == "<" and ">" or ")"
  local depth = 0
  for i = open, #text do
    local char = text:sub(i, i)
    if char == opener then
      depth = depth + 1
    elseif char == closer then
      depth = depth - 1
      if depth == 0 then
        return text:sub(open + 1, i - 1), i
      end
    end
  end
end

---シグネチャ文字列から name(...) の中身を取り出す。
---@return string|nil
function M.find_params(text, name)
  if type(text) ~= "string" or text == "" then
    return nil
  end

  local start = 1
  while true do
    local i, j = text:find(name, start, true)
    if not i then
      return nil
    end
    local word_start = i == 1 or not text:sub(i - 1, i - 1):match("[%w_$]")
    local k = j + 1
    if word_start and text:sub(k, k) == "<" then
      local _, close = balanced(text, k)
      k = close and close + 1 or k
    end
    if word_start and text:sub(k, k) == "(" then
      return (balanced(text, k))
    end
    start = j + 1
  end
end

---self / cls / this などを除いて引数が 1 つもなければ true。
function M.is_empty_params(params)
  for part in (params .. ","):gmatch("([^,]*),") do
    part = vim.trim(part)
    local word = part:match("^[%a_][%w_]*")
    local is_ignored = part == "" or part == "/" or part == "*"
      or (word and IGNORED_PARAMS[word] and (part == word or part:match("^[%w_]+%s*:")))
    if not is_ignored then
      return false
    end
  end
  return true
end

---補完アイテムが引数なしの関数なら true、引数ありなら false、分からなければ nil。
function M.takes_no_args(item, name)
  local documentation = item.documentation
  if type(documentation) == "table" then
    documentation = documentation.value
  end
  -- labelDetails.detail は "(a, b)" のように名前なしで括弧から始まることがある
  local label_detail = item.labelDetails and item.labelDetails.detail
  if type(label_detail) == "string" and label_detail:sub(1, 1) == "(" then
    return M.is_empty_params((balanced(label_detail, 1)) or "x")
  end

  local sources = { item.detail, documentation }
  for index = 1, 2 do -- ipairs だと途中の nil で止まる
    local params = M.find_params(sources[index], name)
    if params then
      return M.is_empty_params(params)
    end
  end
end

local function clear(bufnr)
  local record = pending[bufnr]
  if record then
    pcall(vim.api.nvim_buf_del_extmark, bufnr, ns, record.mark)
    pending[bufnr] = nil
  end
end

---候補を確定した直後に呼ぶ。関数名の直後に目印を置き、引数がないかを調べておく。
---@param item table|nil 確定した候補（blink.cmp の get_selected_item() で得たもの）
function M.on_accept(item)
  local bufnr = vim.api.nvim_get_current_buf()
  clear(bufnr)
  if not item or not FUNCTION_KINDS[item.kind] then
    return
  end

  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local name = vim.api.nvim_get_current_line():sub(1, col):match("[%w_$]+$")
  if not name then
    return
  end

  pending[bufnr] = {
    mark = vim.api.nvim_buf_set_extmark(bufnr, ns, row - 1, col, {}),
    name = name,
    item = item,
    no_args = M.takes_no_args(resolved_items[item] or item, name),
  }
end

---blink.cmp の lsp プロバイダーの override.resolve。詳しくした候補を覚えておく。
---確定のあとに届いたときは、目印のほうも更新する。
function M.resolve(source, item, callback)
  return source:resolve(item, function(resolved)
    if resolved then
      resolved_items[item] = resolved
      for _, record in pairs(pending) do
        if record.item == item and record.no_args == nil then
          record.no_args = M.takes_no_args(resolved, record.name)
        end
      end
    end
    callback(resolved)
  end)
end

---( を打つ直前に呼ぶ。確定直後の引数なし関数なら true（このときは () の外にカーソルを置く）。
function M.consume(bufnr)
  local record = pending[bufnr]
  if not record then
    return false
  end
  local mark = vim.api.nvim_buf_get_extmark_by_id(bufnr, ns, record.mark, {})
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  clear(bufnr)
  if
    record.no_args == true
    and mark[1] == row - 1
    and mark[2] == col
    and line:sub(1, col):sub(-#record.name) == record.name
    and line:sub(col + 1, col + 1) ~= "("
  then
    return true
  end
  return false
end

function M.setup()
  vim.api.nvim_create_autocmd("InsertLeave", {
    group = vim.api.nvim_create_augroup("cmp-call-parens", { clear = true }),
    callback = function(args)
      clear(args.buf)
    end,
  })
end

return M
