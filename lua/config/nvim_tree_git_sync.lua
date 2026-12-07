-- Neogit でコミットやプッシュをしたあと、nvim-tree の git 記号（✗ など）が古いまま残るのを防ぐ。
--
-- 原因:
--   nvim-tree は .git の HEAD や index の変化を見て git の状態を読み直すが、
--   描き直すのは「今のタブにあるツリー」だけ。Neogit は別タブで開くので、
--   Neogit のタブにいるあいだに読み直しが走ると描き直しが空振りし、
--   元のタブに戻ってもファイルを保存するなど次のきっかけまで古い記号が残る。
--
-- 対策:
--   タブに入ったときと Neogit の操作が終わったときに、
--   今のタブでツリーが開いていれば git の状態ごと読み直して描き直す。
local M = {}

local neogit_events = {
  "NeogitCommitComplete",
  "NeogitPushComplete",
  "NeogitPullComplete",
  "NeogitFetchComplete",
  "NeogitBranchCheckout",
  "NeogitBranchReset",
  "NeogitReset",
  "NeogitRebase",
  "NeogitMerge",
  "NeogitCherryPick",
  "NeogitStash",
}

local function reload_if_visible()
  local ok, api = pcall(require, "nvim-tree.api")
  if ok and api.tree.is_visible() then
    api.tree.reload()
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("NvimConfigNvimTreeGitSync", { clear = true })
  vim.api.nvim_create_autocmd("TabEnter", {
    group = group,
    callback = function()
      vim.schedule(reload_if_visible)
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = neogit_events,
    callback = function()
      vim.schedule(reload_if_visible)
    end,
  })
end

return M
