-- 自作の補完ソースを blink.cmp のプロバイダーとして動かすための土台。
-- ソース側は次の形で書く（params の中身は下の get_completions を参照）。
--   source:complete(params, callback)     … callback({ items = LSP の CompletionItem の配列 })
--   source:get_trigger_characters()       … 省略可
--   source:is_available()                 … 省略可
--   source:get_keyword_pattern()          … 省略可。置き換える語の範囲（Vim の正規表現）
--
-- blink は「語」の範囲を決め打ちしていて、日本語も英数字も同じ 1 語とみなす。そのままだと
--   実験da|   → 「実験da」で候補を絞り込むので data が出ない
--   \sec|     → ラベルが \section なので \ ごと置き換えてしまう
-- となるため、ここで置き換える範囲（textEdit）と絞り込み用の文字列（filterText）を必ず付ける。
local M = {}

local DEFAULT_KEYWORD_PATTERN = [[\%(-\?\d\+\%(\.\d\+\)\?\|\h\w*\%(-\w*\)*\)]]

---before の末尾にある入力中の語の開始位置（0 始まりのバイト位置）。語がなければ #before。
local function keyword_start(regex, before)
  return regex:match_str(before) or #before
end

---blink が絞り込みに使う語が置き換える範囲より前から始まるときは、その差を filterText の前に足す。
---@param item table
---@param context table blink.cmp.Context
---@param start integer 入力中の語の開始位置（0 始まり）
local function fit_to_blink(item, context, start)
  local row, col = context.cursor[1] - 1, context.cursor[2]
  item.filterText = item.filterText or item.label
  if not item.textEdit then
    item.textEdit = {
      newText = item.insertText or item.label,
      range = { start = { line = row, character = start }, ["end"] = { line = row, character = col } },
    }
  end
  local blink_start = context.bounds.start_col - 1
  local edit_start = item.textEdit.range.start.character
  if blink_start < edit_start then
    item.filterText = context.line:sub(blink_start + 1, edit_start) .. item.filterText
  end
  return item
end

---ソースを blink.cmp のプロバイダー（new を持つモジュール）にする。
function M.provider(source)
  local pattern = source.get_keyword_pattern and source:get_keyword_pattern() or DEFAULT_KEYWORD_PATTERN
  local regex = vim.regex([[\%(]] .. pattern .. [[\)$]])
  local provider = {}

  function provider.new()
    return setmetatable({}, { __index = provider })
  end

  function provider:enabled()
    return not source.is_available or source:is_available()
  end

  function provider:get_trigger_characters()
    return source.get_trigger_characters and source:get_trigger_characters() or {}
  end

  function provider:get_completions(context, callback)
    local row, col = context.cursor[1], context.cursor[2]
    local before = context.line:sub(1, col)
    local start = keyword_start(regex, before)
    source:complete({
      bufnr = context.bufnr,
      cursor = { row = row, col = col }, -- row は 1 始まり、col は 0 始まり（バイト）
      before = before,
      after = context.line:sub(col + 1),
      typed = before:sub(start + 1),
      manual = context.trigger.initial_kind == "manual", -- C-Space / C-n で開いたとき
    }, function(result)
      local items = {}
      for index, item in ipairs(result.items) do
        items[index] = fit_to_blink(item, context, start)
      end
      callback({
        items = items,
        -- まだ何も打っていないときの「候補なし」は、次の文字で取り直す
        is_incomplete_forward = #items == 0,
        is_incomplete_backward = true,
      })
    end)
  end

  return provider
end

return M
