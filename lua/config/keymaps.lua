-- Insertモードで jj → Normalへ戻る
vim.keymap.set("i", "jj", "<Esc>", { noremap = true, silent = true })

-- ⌘V はターミナル標準の貼り付けを使う（Neovim側では割り当てない）。
-- Undoを区切り、1コマンド実行した後はInsertモードに戻る。
if require("config.os").is_macos then
  vim.keymap.set("i", "<D-z>", "<C-g>u<C-o>u", { silent = true, desc = "Undo (Insert)" })
  vim.keymap.set("i", "<D-S-z>", "<C-g>u<C-o><C-r>", { silent = true, desc = "Redo (Insert)" })
end

-- Visual modeで，K/J により選択中の行を上下に移動して再選択する
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv")
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv")

-- Visual modeで，< / > でインデントしたあとも選択を保つ（続けて押せる）
vim.keymap.set("x", "<", "<gv", { desc = "Indent left (keep selection)" })
vim.keymap.set("x", ">", ">gv", { desc = "Indent right (keep selection)" })

-- Visual modeで選んだ行だけ，構文解析に従って Tab で揃え直す（自動では揃えない）
vim.keymap.set("x", "<leader>=", function()
  require("config.reindent").reindent_visual()
end, { desc = "Reindent selection (syntax, Tab)" })

-- Visual modeで選んだ行の行末コメントを，上にある最も近い行末コメントの列に揃える
vim.keymap.set("x", "<leader>;", function()
  require("config.align_comment").align_visual()
end, { desc = "Align trailing comments to the one above" })

-- 検索ハイライトをON/OFF
vim.keymap.set("n", "<leader>h", function()
  vim.opt.hlsearch = not vim.opt.hlsearch:get()
end, { desc = "Search: toggle highlight" })

vim.keymap.set("n", "<leader>sr", function()
  require("config.replace_popup").open()
end, {
  desc = "Replace in current buffer with preview",
})

-- Markdownプレビューを外部ブラウザで表示（VSCode風リッチ表示）
vim.keymap.set("n", "<leader>mv", function()
  local current_file = vim.fn.expand("%:p")
  local ext = vim.fn.fnamemodify(current_file, ":e"):lower()
  local is_markdown = vim.bo.filetype == "markdown" or ext == "md" or ext == "markdown"
  if not is_markdown then
    vim.notify("Current buffer is not markdown", vim.log.levels.WARN)
    return
  end

  local ok, error_message = require("config.markdown_preview").toggle()
  if not ok then
    vim.notify("Markdown preview: " .. tostring(error_message), vim.log.levels.ERROR)
  end
end, { desc = "Markdown: browser preview toggle" })

local image_extensions = {
  png = true,
  jpg = true,
  jpeg = true,
  gif = true,
  webp = true,
  bmp = true,
  tif = true,
  tiff = true,
  svg = true,
  heic = true,
}

local function is_image_file(path)
  local ext = vim.fn.fnamemodify(path, ":e"):lower()
  return image_extensions[ext] == true
end

local function encode_uri_path(path)
  local encoded = path:gsub("%%", "%%25")
  encoded = encoded:gsub(" ", "%%20")
  encoded = encoded:gsub("#", "%%23")
  encoded = encoded:gsub("%?", "%%3F")
  return encoded
end

local function resolve_image_path()
  local current = vim.fn.expand("%:p")
  if current ~= "" and vim.fn.filereadable(current) == 1 and is_image_file(current) then
    return current
  end

  local under_cursor = vim.fn.expand("<cfile>")
  if under_cursor == "" then
    return nil
  end

  local base = vim.fn.expand("%:p:h")
  local absolute = vim.fn.fnamemodify(base .. "/" .. under_cursor, ":p")
  if vim.fn.filereadable(absolute) == 1 and is_image_file(absolute) then
    return absolute
  end

  return nil
end

-- 画像ファイルを既定のアプリで表示
vim.keymap.set("n", "<leader>mi", function()
  local path = resolve_image_path()
  if not path then
    vim.notify("Image file not found (current file or <cfile>)", vim.log.levels.WARN)
    return
  end
  vim.ui.open(path)
end, { desc = "Image: open file" })

-- 画像ファイルをブラウザでプレビュー
vim.keymap.set("n", "<leader>mb", function()
  local path = resolve_image_path()
  if not path then
    vim.notify("Image file not found (current file or <cfile>)", vim.log.levels.WARN)
    return
  end

  local html = ([[<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <title>Image Preview</title>
  <style>
    html, body { margin: 0; background: #111; }
    body { min-height: 100vh; display: grid; place-items: center; }
    img { max-width: 100vw; max-height: 100vh; object-fit: contain; }
  </style>
</head>
<body>
  <img src="file://%s" alt="preview">
</body>
</html>
]]):format(encode_uri_path(path))

  local preview_file = vim.fn.tempname() .. ".html"
  vim.fn.writefile(vim.split(html, "\n"), preview_file)
  vim.ui.open(preview_file)
end, { desc = "Image: browser preview" })

-- LaTeXプロジェクトのPDFを既定のアプリで開く Spc tf
vim.keymap.set("n", "<leader>tf", "<cmd>TexOpenPdf<CR>", { desc = "LaTeX: open PDF" })

-- LaTeXプロジェクトの途中生成物を削除 Spc tc
vim.keymap.set("n", "<leader>tc", "<cmd>TexClean<CR>", { desc = "LaTeX: clean intermediate files" })

-- 保存時ビルド後に PDF を自動で開くかを切り替え Spc to
vim.keymap.set("n", "<leader>to", "<cmd>TexAutoOpenToggle<CR>", { desc = "LaTeX: toggle auto open PDF" })

-- drawio の開き先（ブラウザ / アプリ）を切り替え Spc dr（nvim-tree の s と :Drawio が従う）
vim.keymap.set("n", "<leader>dr", function()
  require("config.drawio").toggle()
end, { desc = "drawio: toggle browser/app" })

-- Git diff をポップアップ表示 Spc gd
vim.keymap.set("n", "<leader>gd", function()
  local file = vim.fn.expand("%:p")
  if file == "" or vim.fn.filereadable(file) ~= 1 then
    vim.notify("No file is open", vim.log.levels.WARN)
    return
  end

  local file_dir = vim.fn.fnamemodify(file, ":h")
  local root_result = vim.system({ "git", "-C", file_dir, "rev-parse", "--show-toplevel" }, {
    text = true,
  }):wait()
  if root_result.code ~= 0 then
    vim.notify("Current file is not in a git repository", vim.log.levels.WARN)
    return
  end

  local root = vim.trim(root_result.stdout)
  local relpath = vim.fs.relpath(root, file) or file
  local diff_result = vim.system({
    "git",
    "-C",
    root,
    "--no-pager",
    "diff",
    "--no-ext-diff",
    "--",
    relpath,
  }, {
    text = true,
  }):wait()

  if diff_result.code ~= 0 then
    vim.notify(vim.trim(diff_result.stderr), vim.log.levels.ERROR)
    return
  end

  if diff_result.stdout == "" then
    vim.notify("No diff for " .. relpath, vim.log.levels.INFO)
    return
  end

  local buf = vim.api.nvim_create_buf(false, true)
  local diff_lines = vim.split(diff_result.stdout, "\n", { plain = true })
  if diff_lines[#diff_lines] == "" then
    table.remove(diff_lines)
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, diff_lines)

  local width = math.max(20, vim.o.columns - 4)
  local height = math.max(5, vim.o.lines - vim.o.cmdheight - 4)
  local row = math.floor((vim.o.lines - height) / 2)
  local col = math.floor((vim.o.columns - width) / 2)

  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
  })

  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "diff"
  vim.bo[buf].modifiable = false
  vim.bo[buf].swapfile = false
  vim.wo[win].wrap = false
  vim.wo[win].linebreak = false
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].foldcolumn = "0"
  vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = buf, silent = true })
  vim.keymap.set("n", "<Esc>", "<cmd>close<CR>", { buffer = buf, silent = true })
  vim.keymap.set("n", "<C-[>", "<cmd>close<CR>", { buffer = buf, silent = true })
end, { desc = "Git diff popup" })

-- ショートカットをポップアップ Spc + ?（q で閉じる）
vim.keymap.set("n", "<leader>?", function()
  local sep = package.config:sub(1, 1)
  local path = vim.fn.stdpath("config") .. sep .. "docs" .. sep .. "shortcuts.md"

  if vim.fn.filereadable(path) ~= 1 then
    vim.notify("memo file not found: " .. path, vim.log.levels.WARN, {
      title = "Memo",
    })
    return
  end

  local lines = vim.fn.readfile(path)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false

  local content_width = 40
  for _, line in ipairs(lines) do
    content_width = math.max(content_width, vim.fn.strdisplaywidth(line))
  end
  local width = math.max(1, math.min(content_width + 2, vim.o.columns - 4))
  local height = math.max(1, math.min(#lines, vim.o.lines - vim.o.cmdheight - 4))
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - vim.o.cmdheight - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2) - 1),
    style = "minimal",
    border = "rounded",
    title = " Shortcut Memo (q: close) ",
    title_pos = "center",
  })
  vim.wo[win].wrap = false
  vim.wo[win].foldenable = false
  vim.keymap.set("n", "q", "<cmd>close<CR>", {
    buffer = buf,
    silent = true,
    nowait = true,
    desc = "Close shortcut memo",
  })
end, { desc = "Show memo popup" })

-- =========================
-- Telescope
-- =========================

-- Space ff : ファイル検索
vim.keymap.set("n", "<leader>ff", "<cmd>Telescope find_files<CR>")

-- Space fg : プロジェクト全文検索
vim.keymap.set("n", "<leader>fg", "<cmd>Telescope live_grep<CR>")

-- Space fb : 開いているバッファ一覧
vim.keymap.set("n", "<leader>fb", "<cmd>Telescope buffers<CR>")

-- Space fh : Vimヘルプ検索
vim.keymap.set("n", "<leader>fh", "<cmd>Telescope help_tags<CR>")

vim.keymap.set("t", "<Esc><Esc>", [[<C-\><C-n>]], {
  noremap = true,
  silent = true,
  desc = "Terminal: normal mode",
})

-- Ctrl-w H/J/K/L : ウィンドウを端へ寄せる
-- Claude / Codex の画面（snacks.nvim）は下に開くとき高さ固定（winfixheight）が付く．
-- そのまま右へ寄せて下へ戻すと右にいたときの高さで固定され，他のウィンドウが潰れる．
-- サイズ固定が付いたウィンドウだけ，寄せた向きに合わせて固定を入れ替え，半分のサイズにする．
for _, key in ipairs({ "H", "J", "K", "L" }) do
  vim.keymap.set("n", "<C-w>" .. key, function()
    local win = vim.api.nvim_get_current_win()
    local fixed = vim.wo[win].winfixheight or vim.wo[win].winfixwidth
    vim.cmd("wincmd " .. key)
    if not fixed then
      return
    end

    local vertical = key == "H" or key == "L"
    vim.wo[win].winfixheight = not vertical
    vim.wo[win].winfixwidth = vertical
    if vertical then
      vim.api.nvim_win_set_width(win, math.floor(vim.o.columns * 0.5))
    else
      vim.api.nvim_win_set_height(win, math.floor((vim.o.lines - vim.o.cmdheight - 1) * 0.5))
    end
  end, { desc = "Window: move to " .. key .. " edge" })
end
