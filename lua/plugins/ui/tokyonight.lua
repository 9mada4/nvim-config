return {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
        require("tokyonight").setup({
            transparent = true,
            styles = {
                sidebars = "transparent",
                floats = "transparent",
            },
            -- テーマを読み直すたびに呼ばれる。Neovim はターミナルの背景色を検出して
            -- 'background' を切り替え、そのたびにテーマを読み直すため、自前の色はここで設定する。
            -- dark: 黒背景・透過ターミナル向けに選んだ色（固定値）
            -- light: 白背景のターミナル向け。tokyonight day の色を使う
            on_highlights = function(hl, c)
                local dark = vim.o.background ~= "light"
                local function pick(dark_color, light_color)
                    return dark and dark_color or light_color
                end

                for _, group in ipairs({
                    "Normal",
                    "NormalNC",
                    "SignColumn",
                    "EndOfBuffer",
                    "NormalFloat",
                    "FloatBorder",
                    "FloatTitle",
                    "FoldColumn",
                }) do
                    hl[group] = hl[group] or {}
                    hl[group].bg = "NONE"
                end

                -- 白背景では文字の後ろに背景を敷く必要がないので付けない
                hl.ReadableTextBackground = dark and { bg = "#1a1b26" } or {}

                local line_nr_fg = pick("#737aa2", c.dark5)
                hl.LineNr = { fg = line_nr_fg, bg = "NONE" }
                hl.LineNrAbove = { fg = line_nr_fg, bg = "NONE" }
                hl.LineNrBelow = { fg = line_nr_fg, bg = "NONE" }
                hl.CursorLineNr = { fg = pick("#c0caf5", c.fg), bg = "NONE", bold = true }

                -- 白背景用の見出しの色。fg は bg に対しても白に対しても
                -- コントラスト 4.5 以上にしてある（ターミナルの自動補正で暗くされないように）
                local light_headings = {
                    { fg = "#1d4ed8", bg = "#e3ecfd" }, -- 青
                    { fg = "#a6410a", bg = "#fdeee2" }, -- 橙
                    { fg = "#2a7019", bg = "#e7f4e2" }, -- 緑
                    { fg = "#0d7363", bg = "#def3ef" }, -- 青緑
                    { fg = "#8b2fc9", bg = "#f1e7fb" }, -- 紫
                    { fg = "#6941b8", bg = "#ece6f7" }, -- 藤色
                }

                hl.htmlH1 = { fg = pick("#82aaff", light_headings[1].fg), bold = true }
                hl.htmlH2 = { fg = pick("#ff9e64", light_headings[2].fg), bg = "NONE", bold = true }
                hl.htmlH3 = { fg = pick("#9ece6a", light_headings[3].fg), bold = true }
                hl.htmlH4 = { fg = pick("#73daca", light_headings[4].fg), bold = true }
                hl.htmlH5 = { fg = pick("#bb9af7", light_headings[5].fg), bold = true }
                hl.htmlH6 = { fg = pick("#bb9aaa", light_headings[6].fg), bold = true }
                for level = 1, 6 do
                    hl["@markup.heading." .. level .. ".html"] = {
                        link = "@markup.heading." .. level .. ".markdown",
                    }
                end

                hl.MsgArea = { fg = pick("#ff9e64", c.orange), bold = true }

                -- 白背景のときだけ、本文・見出し・コード・リンクの色を読みやすく差し替える。
                -- tokyonight day のままだと本文が青一色になり、見出しやインラインコードの
                -- 文字が背景に対して薄く、ターミナルに勝手に暗くされてくすんで見えるため。
                if not dark then
                    local text = "#343b58"
                    for _, group in ipairs({ "Normal", "NormalNC", "NormalFloat" }) do
                        hl[group].fg = text
                    end

                    hl.Title = { fg = light_headings[1].fg, bold = true }
                    for level, color in ipairs(light_headings) do
                        hl["@markup.heading." .. level .. ".markdown"] = {
                            fg = color.fg,
                            bg = color.bg,
                            bold = true,
                        }
                    end

                    hl["@markup.raw.markdown_inline"] = { fg = "#9b2c6f", bg = "#eef0f6" }

                    -- リンクは青（白に対してコントラスト 6.2）。くすんだ緑は見にくかったため
                    local link = "#1558d6"
                    hl["@markup.link"] = { fg = link }
                    hl["@markup.link.label"] = { fg = link, underline = true }
                    hl["@markup.link.url"] = { fg = "#5b6178", underline = true }
                end

                -- 通常バッファのハイライトには alpha 透過が効かないため、
                -- 背景差をかなり弱くして VSCode 風の薄い見え方に寄せる。
                hl.CursorWord = {
                    bg = pick("#22283b", c.bg_highlight),
                    underline = true,
                    sp = pick("#46537a", c.dark3),
                }

                -- nvim-cmp の補完ウィンドウの枠
                hl.CmpBorderWhite = { fg = pick("#ffffff", c.dark3), bg = "NONE" }

                -- reposcope の clone 進捗ウィンドウ
                local reposcope_bg = pick("#1b2133", c.bg_dark)
                hl.ReposcopeCloneTerm = { bg = reposcope_bg, fg = pick("#c7d2fe", c.fg) }
                hl.ReposcopeCloneTermBorder = { fg = pick("#7aa2f7", c.blue), bg = reposcope_bg }

                -- nvim-scrollbar のマーク（scrollbar.lua からグループ名で参照する）
                hl.ScrollMarkCursor = { fg = c.fg_gutter }
                hl.ScrollMarkSearch = { fg = c.orange }
                hl.ScrollMarkError = { fg = c.error }
                hl.ScrollMarkWarn = { fg = c.warning }
                hl.ScrollMarkInfo = { fg = c.info }
                hl.ScrollMarkHint = { fg = c.hint }
                hl.ScrollMarkMisc = { fg = pick("#5a678f", c.dark3) }
                hl.ScrollMarkGitAdd = { fg = c.green }
                hl.ScrollMarkGitChange = { fg = c.yellow }
                hl.ScrollMarkGitDelete = { fg = c.red }
                hl.ScrollMarkThumb = { bg = c.bg_highlight }
            end,
        })

        vim.cmd("colorscheme tokyonight")

        require("config.readable_text_background").setup({
            highlight = "ReadableTextBackground",
            priority = 1,
        })
    end,
}
