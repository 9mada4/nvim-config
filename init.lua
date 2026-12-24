vim.g.mapleader = " "

-- lazy.nvim bootstrap
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  if vim.fn.executable("git") ~= 1 then
    vim.notify("lazy.nvim bootstrap requires 'git' on PATH", vim.log.levels.ERROR)
    return
  end
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup(require("plugins.pluginlist"))

require("config.options")
require("config.ui_open")
require("config.keymaps")
require("config.commit_message").setup()
require("config.ime")
require("config.swap_exists").setup()
require("config.cursorword_highlight")
require("config.scope_rename_hint").setup()
require("config.conflict_pick").setup()
require("config.latex")
require("config.tex_celsius_hint").setup()
require("config.drawio").setup()
