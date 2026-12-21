-- Run with: nvim --clean --headless -i NONE -l tests/drawio.lua
-- drawio の開き先（ブラウザ / アプリ）の切り替えと、nvim-tree の s・:Drawio の動きを確かめる。
-- 実際のブラウザやアプリは起動しない（vim.ui.open を差し替える）。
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

-- 1. ブラウザモード（既定）。</script> や日本語を含んでも HTML が壊れない。
check(drawio.mode == "browser", "既定はブラウザ")
local diagram = tmp .. "/図.drawio"
local xml = '<mxfile><diagram name="a</script><b>">日本語 &amp; "quote"</diagram></mxfile>'
write(diagram, xml)

local node = { type = "file", absolute_path = diagram }
check(drawio.open_node(node) == true, "drawio のノードは扱う")
check(#opened == 1, "open が 1 回呼ばれる: " .. #opened)
local html = opened[1] and read(opened[1]) or ""
check(opened[1] and opened[1]:match("%.html$") ~= nil, "ブラウザモードで開くのは .html")
check(html:find("embed.diagrams.net", 1, true) ~= nil, "draw.io の埋め込みエディタを使う")
check(html:find("</script><b>", 1, true) == nil, "</script> が生のまま入っていない")
check(html:find("\\u003c/script>", 1, true) ~= nil, "< が \\u003c でエスケープされている")
check(html:find("日本語", 1, true) ~= nil, "日本語がそのまま入っている")
check(html:find("<title>図.drawio</title>", 1, true) ~= nil, "タイトルがファイル名")

-- 2. .dio・大文字の拡張子も対象。同じ図は同じ一時ファイルを上書きする。
local dio = tmp .. "/x.DIO"
write(dio, "<mxfile/>")
check(drawio.open_node({ type = "file", absolute_path = dio }) == true, ".DIO も扱う")
check(opened[2] and opened[2]:find("x.DIO-", 1, true) ~= nil, ".DIO の一時ファイル")
drawio.open_node(node)
check(#opened == 3 and opened[3] == opened[1], "同じ図は同じ一時ファイル")

-- 3. 対象外のノード（別の拡張子、.drawio.svg、フォルダ、nil）は扱わず、何も開かない。
local before = #opened
check(drawio.open_node({ type = "file", absolute_path = tmp .. "/a.txt" }) == false, "txt は扱わない")
check(drawio.open_node({ type = "file", absolute_path = tmp .. "/p.drawio.svg" }) == false, ".drawio.svg は扱わない")
check(drawio.open_node({ type = "directory", absolute_path = tmp .. "/dir.drawio" }) == false, "フォルダは扱わない")
check(drawio.open_node(nil) == false, "nil は扱わない")
check(#opened == before, "対象外では何も開かない")

-- 4. 切り替え: アプリモードは元のファイルを OS に渡す。通知で今のモードが出る。
local notices = {}
local real_notify = vim.notify
vim.notify = function(message)
  notices[#notices + 1] = message
end
check(drawio.toggle() == "app", "切り替えでアプリになる")
check(notices[1] and notices[1]:find("アプリ", 1, true) ~= nil, "通知にアプリと出る: " .. tostring(notices[1]))
drawio.open_node(node)
check(opened[#opened] == diagram, "アプリモードは元のファイルを渡す: " .. tostring(opened[#opened]))
check(drawio.toggle() == "browser", "もう一度でブラウザに戻る")
check(notices[2] and notices[2]:find("ブラウザ", 1, true) ~= nil, "通知にブラウザと出る: " .. tostring(notices[2]))
vim.notify = real_notify

-- 5. :Drawio と :DrawioToggle は今のモードに従う。
local count = #opened
vim.cmd("Drawio " .. vim.fn.fnameescape(diagram))
check(#opened == count + 1 and opened[#opened]:match("%.html$") ~= nil, ":Drawio はブラウザモードで .html を開く")
vim.notify = function() end
vim.cmd("DrawioToggle")
vim.notify = real_notify
check(drawio.mode == "app", ":DrawioToggle で切り替わる")
vim.cmd("Drawio " .. vim.fn.fnameescape(diagram))
check(opened[#opened] == diagram, ":Drawio はアプリモードで元のファイルを開く")
drawio.mode = "browser"

-- 6. Enter / :edit はふつうに XML のバッファで開く（ブラウザには渡さない）。
count = #opened
vim.cmd("edit " .. vim.fn.fnameescape(diagram))
check(#opened == count, ":edit ではブラウザもアプリも開かない")
check(vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0)) == vim.uv.fs_realpath(diagram), "バッファで開く")
check(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == xml, "中身は XML のまま")

-- 7. まだ存在しないファイルはブラウザモードで空の図として開く（ファイルは作らない）。
local newfile = tmp .. "/new.drawio"
count = #opened
drawio.open(newfile)
check(#opened == count + 1, "新規ファイル名でも開く")
check(vim.fn.filereadable(newfile) == 0, "新規ファイルを勝手に作らない")

-- 8. nvim-tree の s のキーマップ（nvim-tree が入っているときだけ）。
local tree_dir = vim.fn.stdpath("data") .. "/lazy/nvim-tree.lua"
if vim.fn.isdirectory(tree_dir) == 1 then
  vim.opt.runtimepath:append(tree_dir)
  local system_calls = 0
  local api = require("nvim-tree.api")
  local spec = dofile(root .. "/lua/plugins/ui/nvim-tree.lua")
  local ok = pcall(spec.config)
  check(ok, "nvim-tree.lua の config が動く")
  if ok then
    api.node.run.system = function()
      system_calls = system_calls + 1
    end
    vim.cmd("cd " .. vim.fn.fnameescape(tmp))
    write(tmp .. "/plain.txt", "x\n")
    api.tree.open({ path = tmp })
    vim.wait(500, function()
      return vim.bo.filetype == "NvimTree"
    end)
    check(vim.bo.filetype == "NvimTree", "nvim-tree が開く")
    local function press_s_on(name)
      for line = 1, vim.fn.line("$") do
        if vim.fn.getline(line):find(name, 1, true) then
          vim.api.nvim_win_set_cursor(0, { line, 0 })
          vim.api.nvim_feedkeys("s", "x", false)
          return true
        end
      end
    end
    count = #opened
    check(press_s_on("x.DIO"), "tree に .DIO が見える")
    check(#opened == count + 1 and system_calls == 0, "drawio で s を押すと drawio の開き方になる")
    check(press_s_on("plain.txt"), "tree に txt が見える")
    check(system_calls == 1 and #opened == count + 1, "txt で s を押すと従来の動き")
  end
end

vim.fn.delete(tmp, "rf")
if #failures > 0 then
  print(("FAIL %d/%d"):format(#failures, checks))
  for _, message in ipairs(failures) do
    print("  - " .. message)
  end
  os.exit(1)
end
print(("OK %d checks"):format(checks))
