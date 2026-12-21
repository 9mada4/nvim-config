-- *.drawio / *.dio を開こうとしたら、バッファで編集せずブラウザの draw.io で開く。
--
-- draw.io のファイルは XML なので、そのままブラウザに渡しても図としては見えない。
-- また app.diagrams.net にローカルファイルを URL で渡す方法はない（#R に XML を
-- 埋める方法はあるが、URL の長さの上限で大きな図は開けない。Windows の cmd は
-- 約 8000 文字まで）。そのため、draw.io 公式の埋め込みエディタ（embed.diagrams.net、
-- postMessage で XML を渡す方式）を iframe に入れた小さな HTML を一時ファイルに書いて、
-- それをブラウザで開く。URL が長くならないので図の大きさに左右されない。
--
-- 図の中身は postMessage で iframe に渡すだけで、URL にもサーバーにも載せない。
-- ブラウザで「保存」を押すと、元のファイル名で ダウンロード フォルダに保存される
-- （元のファイルを直接は書き換えない）。
--
-- 関連: docs/wiki/drawio.md, tests/drawio.lua
local M = {}

M.patterns = { "*.drawio", "*.dio" }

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
    "<style>html,body,iframe{margin:0;padding:0;width:100%;height:100%;border:0}</style>",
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
function M.open(path)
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

-- 開こうとしたバッファを片付ける。元いたバッファがあれば戻し、無ければ空のバッファにする。
local function dispose_buffer(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    local alt = vim.fn.bufnr("#")
    if alt > 0 and alt ~= buf and vim.api.nvim_buf_is_valid(alt) and vim.bo[alt].buflisted then
      vim.api.nvim_win_set_buf(win, alt)
    else
      vim.api.nvim_win_call(win, function()
        vim.cmd("enew")
      end)
    end
  end
  pcall(vim.api.nvim_buf_delete, buf, { force = true })
end

function M.setup()
  local group = vim.api.nvim_create_augroup("DrawioInBrowser", { clear = true })
  vim.api.nvim_create_autocmd("BufReadCmd", {
    group = group,
    pattern = M.patterns,
    desc = "drawio をブラウザで開く",
    callback = function(args)
      local buf = args.buf
      M.open(args.file)
      -- BufReadCmd の最中は中身を読まなくてよい（空のまま）。バッファの片付けは後で行う。
      vim.bo[buf].buftype = "nofile"
      vim.schedule(function()
        dispose_buffer(buf)
      end)
    end,
  })

  -- :Drawio [ファイル] で今のファイル（や指定したファイル）をブラウザで開き直せる。
  -- 逆に XML として編集したいときは `:noautocmd edit foo.drawio`。
  vim.api.nvim_create_user_command("Drawio", function(opts)
    local path = opts.args ~= "" and opts.args or vim.api.nvim_buf_get_name(0)
    if path == "" then
      vim.notify("drawio: ファイルを指定してください", vim.log.levels.WARN)
      return
    end
    M.open(path)
  end, { nargs = "?", complete = "file", desc = "drawio ファイルをブラウザで開く" })
end

return M
