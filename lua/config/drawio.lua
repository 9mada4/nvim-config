-- *.drawio / *.dio の開き方。nvim-tree で `s`（OS で開く）を押したときと :Drawio で使う。
-- Enter（や :edit）はふつうに nvim のバッファで XML として編集できる。
--
-- 開き先は 2 つあり、<Space>dr で切り替える（既定はブラウザ。切り替えはセッション内だけ有効）。
--   browser: ブラウザの draw.io で開く
--   app    : OS の既定アプリ（draw.io アプリなど）で開く
--
-- draw.io のファイルは XML なので、ブラウザにそのまま渡しても図として見えない。
-- また app.diagrams.net にローカルファイルを URL で渡す方法もない（#R に XML を
-- 埋める方法はあるが、URL の長さの上限で大きな図は開けない。Windows の cmd は
-- 約 8000 文字まで）。そのため、draw.io 公式の埋め込みエディタ（embed.diagrams.net、
-- postMessage で XML を渡す方式）を iframe に入れた小さな HTML を一時ファイルに書いて、
-- それをブラウザで開く。URL が長くならないので図の大きさに左右されない。
--
-- 図の中身は postMessage で iframe に渡すだけで、URL にもサーバーにも載せない。
-- ブラウザで「保存」を押すと、元のファイル名で ダウンロード フォルダに保存される
-- （元のファイルを直接は書き換えない）。
--
-- 関連: docs/wiki/drawio.md, tests/drawio.lua, lua/plugins/ui/nvim-tree.lua
local M = {}

M.extensions = { drawio = true, dio = true }

-- "browser" か "app"。<Space>dr で切り替える。
M.mode = "browser"

local MODE_LABELS = { browser = "ブラウザ", app = "アプリ（OS の既定）" }

function M.is_drawio(path)
  local ext = vim.fn.fnamemodify(path or "", ":e"):lower()
  return M.extensions[ext] == true
end

-- テストでは差し替える（実際にブラウザを起動しないため）。
M._open = function(target)
  return vim.ui.open(target)
end

-- HTML を書き出すフォルダ。テストでは差し替える。
M._dir = function()
  return vim.fn.stdpath("cache") .. "/drawio"
end

local EDITOR_URL = "https://embed.diagrams.net/?embed=1&proto=json&spin=1&saveAndExit=0&noExitBtn=1"

local function read_file(path)
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local text = file:read("*a")
  file:close()
  -- BOM が付いていると draw.io が XML として読めないことがある。
  return (text:gsub("^\239\187\191", ""))
end

local function html_escape(text)
  return (text:gsub("[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

-- <script> の中に JSON を埋めるので、< を \u003c にして </script> で途切れないようにする。
local function js_string(text)
  return (vim.json.encode(text):gsub("<", "\\u003c"))
end

function M.html(xml, filename)
  return table.concat({
    "<!DOCTYPE html>",
    '<html><head><meta charset="utf-8">',
    "<title>" .. html_escape(filename) .. "</title>",
    -- display:block が無いと iframe の下に隙間ができ、Windows では外側にもスクロールバーが出る
    "<style>html,body,iframe{display:block;margin:0;padding:0;width:100%;height:100%;border:0}</style>",
    "</head><body>",
    '<iframe id="editor" src="' .. html_escape(EDITOR_URL) .. '"></iframe>',
    "<script>",
    "var xml = " .. js_string(xml) .. ";",
    "var filename = " .. js_string(filename) .. ";",
    "var frame = document.getElementById('editor');",
    "function send(message) { frame.contentWindow.postMessage(JSON.stringify(message), '*'); }",
    "window.addEventListener('message', function (event) {",
    "  if (event.source !== frame.contentWindow || typeof event.data !== 'string') { return; }",
    "  var message;",
    "  try { message = JSON.parse(event.data); } catch (e) { return; }",
    "  if (message.event === 'init') {",
    "    send({ action: 'load', autosave: 0, xml: xml });",
    "  } else if (message.event === 'save') {",
    "    var link = document.createElement('a');",
    "    link.href = URL.createObjectURL(new Blob([message.xml], { type: 'application/xml' }));",
    "    link.download = filename;",
    "    document.body.appendChild(link);",
    "    link.click();",
    "    link.remove();",
    "    send({ action: 'status', message: 'Downloaded ' + filename, modified: false });",
    "  }",
    "});",
    "</script>",
    "</body></html>",
    "",
  }, "\n")
end

-- path の図をブラウザで開く。ファイルがまだ無い（新規）ときは空の図で開く。
function M.open_in_browser(path)
  path = vim.fn.fnamemodify(path, ":p")
  local xml = read_file(path) or ""
  local filename = vim.fn.fnamemodify(path, ":t")

  local dir = M._dir()
  vim.fn.mkdir(dir, "p")
  -- 同じ図は同じ一時ファイルに上書きする。別の場所の同名ファイルとぶつからないよう、パスの hash を付ける。
  local html_path = ("%s/%s-%s.html"):format(dir, filename, vim.fn.sha256(path):sub(1, 8))
  local file, err = io.open(html_path, "wb")
  if not file then
    vim.notify("drawio: 一時ファイルを書けません: " .. tostring(err), vim.log.levels.ERROR)
    return false
  end
  file:write(M.html(xml, filename))
  file:close()

  local _, open_err = M._open(html_path)
  if open_err then
    vim.notify("drawio: ブラウザを開けません: " .. tostring(open_err), vim.log.levels.ERROR)
    return false
  end
  return html_path
end

-- OS の既定アプリ（draw.io アプリなど）で開く。
function M.open_in_app(path)
  path = vim.fn.fnamemodify(path, ":p")
  local _, err = M._open(path)
  if err then
    vim.notify("drawio: アプリを開けません: " .. tostring(err), vim.log.levels.ERROR)
    return false
  end
  return path
end

-- 今のモードで開く。mode を渡すとそれを使う。
function M.open(path, mode)
  mode = mode or M.mode
  if mode == "app" then
    return M.open_in_app(path)
  end
  return M.open_in_browser(path)
end

-- ブラウザ / アプリを切り替えて、通知で今のモードを知らせる。
function M.toggle()
  M.mode = M.mode == "browser" and "app" or "browser"
  vim.notify("drawio の開き先: " .. MODE_LABELS[M.mode], vim.log.levels.INFO, { title = "drawio" })
  return M.mode
end

-- nvim-tree の `s` 用。drawio のファイルなら今のモードで開いて true を返す。
-- それ以外（フォルダや別の種類のファイル）は何もせず false を返し、呼び出し側が従来の `s` を実行する。
function M.open_node(node)
  if not node or node.type ~= "file" or not M.is_drawio(node.absolute_path) then
    return false
  end
  M.open(node.absolute_path)
  return true
end

function M.setup()
  -- :Drawio [ファイル] は今の開き先（ブラウザ / アプリ）で開く。ファイルを省くと今のバッファ。
  vim.api.nvim_create_user_command("Drawio", function(opts)
    local path = opts.args ~= "" and opts.args or vim.api.nvim_buf_get_name(0)
    if path == "" then
      vim.notify("drawio: ファイルを指定してください", vim.log.levels.WARN)
      return
    end
    M.open(path)
  end, { nargs = "?", complete = "file", desc = "drawio ファイルを今の開き先で開く" })

  vim.api.nvim_create_user_command("DrawioToggle", function()
    M.toggle()
  end, { desc = "drawio の開き先（ブラウザ / アプリ）を切り替える" })
end

return M
