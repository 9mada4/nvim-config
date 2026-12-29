-- 補完メニューの確定（<CR> と <C-y>）。
-- blink.cmp の確定は、LSP へ問い合わせてから少し遅れて文字を入れる。その間に次の文字を打つと、
-- 打った文字が消えたり確定が無かったことになったりするので、入れ終わるまで次のキーを待たせる。
local M = {}

local MAX_WAIT_MS = 500 -- LSP が答えないとき、blink.cmp は 100 ms であきらめて確定する

---plugins/coding/cmp.lua の keymap に渡す。候補を選んでいなければ nil（キー本来の動きに任せる）。
function M.key(cmp)
  if cmp.is_menu_visible() and cmp.get_selected_item() then
    -- キーマップの中では文字を変えられないので、<Cmd> で実行する
    return vim.keycode("<Cmd>lua require('config.cmp_accept').run()<CR>")
  end
end

function M.run()
  local cmp = require("blink.cmp")
  local item = cmp.get_selected_item()
  local done = false
  local started = cmp.accept({
    callback = function()
      done = true
    end,
  })
  if not started then
    return
  end
  vim.wait(MAX_WAIT_MS, function()
    return done
  end, 1)

  require("config.cmp_call_parens").on_accept(item)
  -- フォルダを確定したら、続けてその中身を出す
  local before = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
  if item.source_id == "path" and before:sub(-1) == "/" then
    cmp.show()
  end
end

return M
