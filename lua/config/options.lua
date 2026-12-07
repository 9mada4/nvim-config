-- 行番号
vim.opt.number = true

-- タブとインデント
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true
-- smartindent は使わない（autoindent は既定で ON）。
-- smartindent が ON だと，# で始まる行（Python やシェルのコメントなど）が
-- >> / << / Visual の < > でずらせなくなり，Insert で # を打つと行頭へ飛ぶため。
-- 構文に合わせた自動インデントは indentexpr（Tree-sitter / filetype）に任せる。
vim.opt.smartindent = false

-- 検索設定
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.incsearch = true
vim.opt.hlsearch = true

-- クリップボード連携（利用可能な環境のみ）
if vim.fn.has("clipboard") == 1 then
  vim.opt.clipboard = "unnamedplus"
end

-- 24bitカラー
vim.opt.termguicolors = true

-- git commit message では swap ファイルを作らない
vim.api.nvim_create_autocmd("FileType", {
  pattern = "gitcommit",
  callback = function()
    vim.opt_local.swapfile = false
  end,
})

-- CSV は BOM 付き UTF-8 で保存する
vim.api.nvim_create_autocmd("FileType", {
  pattern = "csv",
  callback = function()
    vim.opt_local.fileencoding = "utf-8"
    vim.opt_local.bomb = true
  end,
})
