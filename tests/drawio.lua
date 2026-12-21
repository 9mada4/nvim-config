-- Run with: nvim --clean --headless -i NONE -l tests/drawio.lua
-- *.drawio を開こうとするとブラウザ用の HTML が作られ、バッファは残らないことを確かめる。
-- 実際のブラウザは起動しない（vim.ui.open を差し替える）。
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. package.path

local drawio = require("config.drawio")
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
drawio._dir = function()
  return tmp .. "/cache"
end
local opened = {}
drawio._open = function(target)
  opened[#opened + 1] = target
  return true
end
drawio.setup()

local checks, failures = 0, {}
local function check(condition, message)
  checks = checks + 1
  if not condition then
    failures[#failures + 1] = message
  end
end
local function read(path)
  local f = assert(io.open(path, "rb"))
  local text = f:read("*a")
  f:close()
  return text
end
local function write(path, text)
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end
local function settle()
  vim.wait(200, function()
    return false
  end)
end

-- 1. 普通の図。</script> や日本語を含んでも HTML が壊れない。
local diagram = tmp .. "/図.drawio"
local xml = '<mxfile><diagram name="a</script><b>">日本語 &amp; "quote"</diagram></mxfile>'
write(diagram, xml)

write(tmp .. "/other.txt", "hello\n")
vim.cmd("edit " .. vim.fn.fnameescape(tmp .. "/other.txt"))
local other_buf = vim.api.nvim_get_current_buf()

vim.cmd("edit " .. vim.fn.fnameescape(diagram))
settle()
check(#opened == 1, "ブラウザ用の open が 1 回呼ばれる: " .. #opened)
local html = opened[1] and read(opened[1]) or ""
check(opened[1] and opened[1]:match("%.html$") ~= nil, "開くのは .html")
check(html:find("embed.diagrams.net", 1, true) ~= nil, "draw.io の埋め込みエディタを使う")
check(html:find("</script><b>", 1, true) == nil, "</script> が生のまま入っていない")
check(html:find("\\u003c/script>", 1, true) ~= nil, "< が \\u003c でエスケープされている")
check(html:find("日本語", 1, true) ~= nil, "日本語がそのまま入っている")
check(html:find("<title>図.drawio</title>", 1, true) ~= nil, "タイトルがファイル名")
check(vim.api.nvim_get_current_buf() == other_buf, "元のバッファに戻る")
check(vim.fn.bufnr(diagram) == -1, "drawio のバッファは残らない")

-- 2. .dio も対象。同じ図を開き直すと同じ一時ファイルを上書きする。
local dio = tmp .. "/x.dio"
write(dio, "<mxfile/>")
vim.cmd("edit " .. vim.fn.fnameescape(dio))
settle()
check(#opened == 2 and opened[2]:find("x.dio-", 1, true) ~= nil, ".dio も開く")
vim.cmd("edit " .. vim.fn.fnameescape(diagram))
settle()
check(#opened == 3 and opened[3] == opened[1], "同じ図は同じ一時ファイル")

-- 3. まだ存在しない新規ファイルは空の図で開く。
local newfile = tmp .. "/new.drawio"
vim.cmd("edit " .. vim.fn.fnameescape(newfile))
settle()
check(#opened == 4, "新規ファイルでも開く: " .. #opened)
check(vim.fn.filereadable(newfile) == 0, "新規ファイルを勝手に作らない")
check(vim.api.nvim_get_current_buf() == other_buf, "新規のあとも元のバッファに戻る")

-- 4. 起動直後（戻る先のバッファが無い）でも空のバッファが残るだけでウィンドウは消えない。
vim.cmd("silent! %bwipeout!")
vim.cmd("edit " .. vim.fn.fnameescape(diagram))
settle()
check(#opened == 5, "起動直後でも開く")
check(#vim.api.nvim_list_wins() == 1, "ウィンドウは 1 つのまま")
check(vim.api.nvim_buf_get_name(0) == "", "空のバッファになる")

-- 5. 対象外の拡張子や .drawio.svg はふつうに開く。
write(tmp .. "/p.drawio.svg", "<svg/>")
vim.cmd("edit " .. vim.fn.fnameescape(tmp .. "/p.drawio.svg"))
settle()
check(#opened == 5, ".drawio.svg はブラウザに渡さない")
check(vim.api.nvim_buf_get_name(0):match("p%.drawio%.svg$") ~= nil, ".drawio.svg はバッファで開く")

-- 6. :Drawio コマンド。
vim.cmd("Drawio " .. vim.fn.fnameescape(diagram))
check(#opened == 6, ":Drawio で開く")

vim.fn.delete(tmp, "rf")
if #failures > 0 then
  print(("FAIL %d/%d"):format(#failures, checks))
  for _, message in ipairs(failures) do
    print("  - " .. message)
  end
  os.exit(1)
end
print(("OK %d checks"):format(checks))
