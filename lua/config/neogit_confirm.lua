-- Neogit の確認（破棄・ブランチ削除など）を、黄色の入力形式のダイアログ 1 つにそろえる。
--
-- Neogit は vim.fn.confirm() で確認する。noice.nvim はこれを青い Confirm ダイアログで出すが、
-- 選択肢にないキーを押すなどでコマンドラインが描き直されると、同じ確認が黄色の入力欄として
-- もう一度出てしまう。そこで最初から vim.fn.input() で聞く。
-- 1 文字打って Enter で決定する。
local M = {}

local CANCEL = "__CANCEL__"

-- 入力された文字列を返す。Esc / Ctrl-C で取り消したら nil。
local function ask(prompt)
  vim.fn.inputsave()
  local ok, answer = pcall(vim.fn.input, { prompt = prompt, cancelreturn = CANCEL })
  vim.fn.inputrestore()
  vim.cmd("redraw")
  if not ok or answer == CANCEL then
    return nil
  end
  return vim.trim(answer):lower()
end

-- y/n の確認。default は confirm() と同じく 1 が Yes、2 が No（Enter だけ押したとき）。
local function yes_no(msg, default)
  local answer = ask(("%s %s "):format(msg, default == 1 and "Y/n" or "y/N"))
  if answer == "" then
    return default == 1
  end
  return answer ~= nil and answer:sub(1, 1) == "y"
end

-- "&abort" のような選択肢を「(a)bort / (c)ontinue [a]」と横に並べて聞き、& の次の 1 文字を返す。
-- Enter だけなら default 番目の選択肢、Esc で取り消したら nil。選択肢にない文字はもう一度聞く。
-- swap ファイルの確認（config/swap_exists.lua）でも使う。
function M.choose(msg, values, default)
  local keys, labels = {}, {}
  for i, value in ipairs(values) do
    keys[i] = value:match("&(.)")
    labels[i] = value:gsub("&(.)", "(%1)", 1)
  end
  local prompt = ("%s\n%s [%s] "):format(msg, table.concat(labels, " / "), keys[default])
  while true do
    local answer = ask(prompt)
    if not answer then
      return nil
    end
    if answer == "" then
      return keys[default]
    end
    for _, key in ipairs(keys) do
      if key:lower() == answer:sub(1, 1) then
        return key
      end
    end
  end
end

function M.setup()
  local input = require("neogit.lib.input")

  function input.get_confirmation(msg, options)
    return yes_no(msg, options and options.default or 1)
  end

  function input.get_permission(msg, options)
    return yes_no(msg, options and options.default or 2)
  end

  -- Esc で取り消したときも既定の選択肢にする
  function input.get_choice(msg, options)
    local default = options.values[options.default]:match("&(.)")
    return M.choose(msg, options.values, options.default) or default
  end
end

return M
