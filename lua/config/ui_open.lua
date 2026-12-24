-- Windows の vim.ui.open は `cmd.exe /c start "" 開くもの` を実行する。cmd は & を
-- 「次のコマンド」と読むので、https://example.com/?a=1&b=2 は a=1 までしか開かれない。
-- 記号の前に ^ を付けて、そのままの文字として渡す（gx、nvim-tree の s、PDF、画像、drawio に効く）。
-- 空白を含むものは Neovim が " " で囲んで渡すので、付けなくてよい（付けると ^ が残る）。
if not require("config.os").is_windows then
  return
end

local open = vim.ui.open

vim.ui.open = function(path, opt)
  if not (opt and opt.cmd) and not path:find('[%s"]') then
    path = path:gsub("[&|<>^]", "^%0")
  end
  return open(path, opt)
end
