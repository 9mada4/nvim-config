-- バッファにある英数字の語（3 文字以上）を候補に出す。TeX の本文で使う。
-- blink.cmp 付属の buffer ソースは「実験データdata」のような日本語続きを丸ごと 1 語とみなすので、
-- 英数字の部分だけを取り出す自前のソースにしている（日本語の直後でも data が候補に出る）。
local M = {}

local MIN_LENGTH = 3
local MAX_LINES = 20000 -- これより長いバッファは読まない（重くなるので）

---@param lines string[]
---@return string[]
function M.collect(lines)
  local words, seen = {}, {}
  local function add(word)
    if #word >= MIN_LENGTH and not seen[word] then
      seen[word] = true
      words[#words + 1] = word
    end
  end
  for _, line in ipairs(lines) do
    for token in line:gmatch("[%w_][%w_%-]*") do
      add((token:gsub("^%d+", "")))
    end
    for number in line:gmatch("%d+%.?%d*") do
      add((number:gsub("%.$", "")))
    end
  end
  return words
end

local source = {}

function source:complete(params, callback)
  if params.typed == "" and not params.manual then
    return callback({ items = {} })
  end
  -- \ref{} や \includegraphics{} の中では、ラベルやファイル名だけを出す
  local tex_commands = require("config.cmp_tex_commands")
  if tex_commands.is_reference_context(params.before) then
    return callback({ items = {} })
  end
  if vim.api.nvim_buf_line_count(params.bufnr) > MAX_LINES then
    return callback({ items = {} })
  end

  -- \begin{} の中では、環境名として出る語を重ねて出さない
  local is_environment = {}
  for _, name in ipairs(tex_commands.environment_candidates(params.before)) do
    is_environment[name] = true
  end

  local items = {}
  for _, word in ipairs(M.collect(vim.api.nvim_buf_get_lines(params.bufnr, 0, -1, false))) do
    if word ~= params.typed and not is_environment[word] then
      items[#items + 1] = { label = word, kind = vim.lsp.protocol.CompletionItemKind.Text }
    end
  end
  callback({ items = items })
end

M.new = require("config.cmp_source").provider(source).new

return M
