local is_windows = require("config.os").is_windows

-- PDF の文字。日本語を含む、その OS に最初から入っているフォントを使う
local pdf_font = is_windows and "Yu Gothic" or "Hiragino Sans"

-- Windows の md-pdf.nvim は PDF を powershell.exe に渡して開くので、パスに空白や & があると開けない。
-- 開くのは vim.ui.open で行い、プラグインには何もしないコマンド（where.exe）を実行させる。
local pdf_path
local function open_pdf_on_windows()
  vim.schedule(function()
    vim.ui.open(pdf_path)
  end)
  return "where.exe"
end

return {
  {
    "iamcco/markdown-preview.nvim",
    ft = { "markdown" },
    cmd = { "MarkdownPreview", "MarkdownPreviewStop", "MarkdownPreviewToggle" },
    build = function(plugin)
      local yarn = vim.fn.executable("yarn") == 1
          and { "yarn", "install", "--frozen-lockfile" }
        or { "npm", "exec", "--yes", "--package=yarn@1.22.22", "--", "yarn", "install", "--frozen-lockfile" }
      local result = vim.system(yarn, {
        cwd = plugin.dir .. "/app",
        text = true,
      }):wait()
      if result.code ~= 0 then
        error("Failed to install markdown-preview.nvim: " .. (result.stderr or "unknown error"))
      end

      local mermaid_asset = vim.fn.stdpath("data") .. "/markdown-preview/mermaid.min.js"
      local update = vim.system({
        "node",
        vim.fn.stdpath("config") .. "/scripts/install-markdown-preview-mermaid.cjs",
        mermaid_asset,
      }, { text = true }):wait()
      if update.code ~= 0 then
        error("Failed to install Mermaid 11 for markdown-preview.nvim: " .. (update.stderr or "unknown error"))
      end
    end,
    init = function()
      vim.g.mkdp_auto_start = 0
      vim.g.mkdp_auto_close = 0
      vim.g.mkdp_open_to_the_world = 0
      vim.g.mkdp_open_ip = "127.0.0.1"
      vim.g.mkdp_echo_preview_url = 1
      vim.g.mkdp_filetypes = { "markdown" }
      vim.g.mkdp_preview_options = {
        sync_scroll_type = "middle",
        disable_filename = 1,
      }
    end,
    config = function()
      -- Override the plugin's refresh events while keeping its preview lifecycle.
      vim.cmd.source(vim.fn.stdpath("config") .. "/autoload/mkdp/autocmd.vim")
      require("config.markdown_preview").setup_commands()
    end,
  },
  {
    "arminveres/md-pdf.nvim",
    -- :Lazy update で勝手に動かさない。上げるときはこのコミットを手で更新する
    branch = "main",
    commit = "a285648f71674301ccdf58357000973dbef4f99f",
    lazy = true,
    keys = {
      {
        "<leader>,",
        function()
          pdf_path = vim.fn.expand("%:p:r") .. ".pdf"
          require("md-pdf").convert_md_to_pdf()
        end,
        desc = "Markdown preview",
      },
    },
    opts = {
      preview_cmd = is_windows and open_pdf_on_windows or nil,
      pdf_engine = "lualatex",
      fonts = {
        main_font = pdf_font,
        sans_font = pdf_font,
        mono_font = pdf_font,
      },
    },
    config = function(_, opts)
      local ok_utils, utils = pcall(require, "md-pdf.utils")
      if ok_utils and utils.log and utils.log.warn then
        local original_warn = utils.log.warn
        utils.log.warn = function(msg)
          if type(msg) == "string"
            and msg:find("When specifying custom fonts, you may encounter utf-8 error", 1, true)
            and opts.pdf_engine ~= "pdflatex"
          then
            return
          end
          original_warn(msg)
        end
      end
      require("md-pdf").setup(opts)
    end,
  },
}
