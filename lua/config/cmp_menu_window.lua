-- 補完メニューの窓の仕上げ。blink.cmp の設定ではできない次の 2 つを、メニューの位置や大きさが
-- 決まるたびに出る User BlinkCmpMenuPositionUpdate で行う。
--   ・枠の下辺に操作のヒント（C-n/C-p など）を出す
--   ・候補が多くても、ステータスラインとコマンドラインに重ねない
-- あわせて、説明の窓に Markdown の記号（``` と ---）をそのまま出さず、文の終わりも切れないようにする。
-- 窓は blink.cmp の内部のモジュールから取る。取れなければ何もしない。
local M = {}

-- 幅に収まる最初のものを使う（メニューが細いときは短い版にする）
M.hints = {
  " Tab/C-n ↓  S-Tab/C-p ↑  CR 確定  C-e 閉じる ",
  " Tab/C-n ↓  S-Tab/C-p ↑  CR 確定 ",
  " Tab/C-n ↓  S-Tab/C-p ↑ ",
  " Tab ↓  S-Tab ↑  CR 確定 ",
  " Tab ↓  S-Tab ↑ ",
  " Tab/C-n ",
}

function M.pick(width)
  for _, hint in ipairs(M.hints) do
    if vim.fn.strdisplaywidth(hint) <= width then
      return hint
    end
  end
end

---カーソルの下に、枠とステータスラインを除いて何行分の候補を出せるか。
function M.rows_below()
  local border, statusline = 2, 1
  return vim.o.lines - vim.o.cmdheight - statusline - vim.fn.screenrow() - border
end

local function add_hint(win)
  local config = vim.api.nvim_win_get_config(win)
  if not config.border or config.border == "none" then
    return
  end
  local hint = M.pick(vim.api.nvim_win_get_width(win)) or ""
  local current = config.footer and config.footer[1] and config.footer[1][1] or ""
  if hint ~= current then
    vim.api.nvim_win_set_config(win, { footer = hint, footer_pos = "center" })
  end
end

---補完メニューの窓（blink.cmp の Window オブジェクト）と、その窓番号。開いていなければ nil。
local function get_menu()
  local ok, menu = pcall(require, "blink.cmp.completion.windows.menu")
  local win = ok and menu.win and menu.win:get_win()
  if win then
    return menu.win, win
  end
end

---説明の窓の幅の上限。blink.cmp は「上限の幅で折り返した行数」を高さにするので、実際に取れる幅より
---広いままだと、文の終わりが切れる。
local function documentation_max_width()
  local limit, wanted, border = 80, 50, 2
  local _, win = get_menu()
  if win then
    local column = vim.api.nvim_win_get_position(win)[2]
    local right = vim.o.columns - (column + vim.api.nvim_win_get_width(win) + border) - border
    for _, room in ipairs({ right, column - border }) do -- 右、左の順に、置けるほうに出る
      if room >= wanted then
        return math.min(limit, room)
      end
    end
  end
  return limit
end

local documentation_ns = vim.api.nvim_create_namespace("cmp-menu-documentation")

---説明の窓を描く。コードの囲み（```）の行は消し、区切り（---）は横線にする。
---@param opts table blink.cmp の completion.documentation.draw に渡されるもの
function M.draw_documentation(opts)
  opts.window.config.max_width = documentation_max_width()
  vim.api.nvim_buf_clear_namespace(opts.window:get_buf(), documentation_ns, 0, -1)
  opts.default_implementation()
  local bufnr = opts.window:get_buf()
  vim.bo[bufnr].modifiable = true
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  for row = #lines - 1, 0, -1 do -- 行を消しても、ずれないように下から見る
    local line = lines[row + 1]
    if line:match("^%s*```") then
      vim.api.nvim_buf_set_lines(bufnr, row, row + 1, false, {}) -- 色は先に付いているので残る
    elseif line:match("^%-%-%-+$") then
      vim.api.nvim_buf_set_extmark(bufnr, documentation_ns, row, 0, {
        virt_text = { { string.rep("─", vim.o.columns), "BlinkCmpDocSeparator" } },
        virt_text_pos = "overlay",
      })
    end
  end
end

function M.setup()
  vim.api.nvim_create_autocmd("User", {
    pattern = "BlinkCmpMenuPositionUpdate",
    group = vim.api.nvim_create_augroup("cmp-menu-window", { clear = true }),
    desc = "補完メニューにヒントを付け、ステータスラインに重ねない",
    callback = function()
      local menu, win = get_menu()
      if not menu then
        return
      end
      local is_below = vim.api.nvim_win_get_config(win).row > 0
      local rows = M.rows_below()
      if is_below and rows >= 1 and vim.api.nvim_win_get_height(win) > rows then
        menu:set_height(rows)
      end
      add_hint(win)
    end,
  })
end

return M
