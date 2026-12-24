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

                -- Neogit を色分けして見やすくする。Neogit は未定義のグループにだけ既定色を入れるので、
                -- ここで決めた色がそのまま使われる。
                -- dark は moon の色、light は白に対してコントラスト 4.5 以上の色。
                local ng = {
                    blue = pick(c.blue, "#186df0"),
                    orange = pick(c.orange, "#c35009"),
                    yellow = pick(c.yellow, "#9c6a00"),
                    green = pick(c.green, "#2c8430"),
                    cyan = pick(c.cyan, "#007da6"),
                    magenta = pick(c.magenta, "#a425e0"),
                    purple = pick(c.purple, "#7b3fe4"),
                    red = pick(c.red, "#cc2f2f"),
                    teal = pick(c.teal, "#0a8375"),
                    text = pick(c.fg_dark, "#4a5175"),
                }
                hl.NeogitStatusHEAD = { fg = ng.blue, bold = true } -- Head: / Merge: / Push:
                hl.NeogitSectionHeader = { fg = ng.orange, bold = true }
                hl.NeogitSectionHeaderCount = { fg = ng.yellow }
                -- セクション見出しは種類ごとに色を分ける
                for group, color in pairs({
                    NeogitUntrackedfiles = ng.red,
                    NeogitUnstagedchanges = ng.orange,
                    NeogitStagedchanges = ng.green,
                    NeogitRecentcommits = ng.magenta,
                    NeogitStashes = ng.purple,
                    NeogitUnpushedchanges = ng.cyan,
                    NeogitUnpulledchanges = ng.teal,
                    NeogitUnmergedchanges = ng.yellow,
                    NeogitMerging = ng.yellow,
                    NeogitRebasing = ng.yellow,
                    NeogitPicking = ng.yellow,
                    NeogitReverting = ng.yellow,
                    NeogitBisecting = ng.yellow,
                }) do
                    hl[group] = { fg = color, bold = true }
                end
                -- ステータス上部のキー一覧（config/neogit.lua）。項目ごとに色を分け、キーは太字
                for label, color in pairs({
                    Diff = ng.cyan,
                    Stage = ng.green,
                    Unstage = ng.orange,
                    Commit = ng.blue,
                    Discard = ng.red,
                    Pull = ng.teal,
                    Push = ng.magenta,
                    Stash = ng.purple,
                    Help = ng.yellow,
                    Close = ng.text,
                }) do
                    hl["NeogitHint" .. label] = { fg = color }
                    hl["NeogitHint" .. label .. "Key"] = { fg = color, bold = true }
                end
                -- コンフリクト中の3行目（config/neogit.lua）。Conflict! は警告色、ファイル名とハッシュは太字
                hl.NeogitHintConflict = { fg = ng.yellow, bold = true }
                hl.NeogitHintConflictFile = { fg = ng.cyan, bold = true }
                hl.NeogitHintConflictHash = { fg = ng.purple, bold = true }
                hl.NeogitObjectId = { fg = ng.purple } -- コミットのハッシュ
                hl.NeogitBranch = { fg = ng.green, bold = true }
                hl.NeogitBranchHead = { fg = ng.green, bold = true, underline = true }
                hl.NeogitRemote = { fg = ng.cyan, bold = true }
                hl.NeogitTagName = { fg = ng.yellow }
                hl.NeogitTagDistance = { fg = ng.cyan }
                hl.NeogitUnmergedInto = { fg = ng.magenta, bold = true }
                hl.NeogitUnpushedTo = { fg = ng.magenta, bold = true }
                hl.NeogitUnpulledFrom = { fg = ng.magenta, bold = true }
                hl.NeogitFilePath = { fg = ng.cyan, italic = true }
                hl.NeogitChangeModified = { fg = ng.blue, bold = true }
                hl.NeogitChangeAdded = { fg = ng.green, bold = true }
                hl.NeogitChangeNewFile = { fg = ng.green, bold = true }
                hl.NeogitChangeDeleted = { fg = ng.red, bold = true }
                hl.NeogitChangeRenamed = { fg = ng.magenta, bold = true }
                hl.NeogitChangeUpdated = { fg = ng.orange, bold = true }
                hl.NeogitChangeCopied = { fg = ng.cyan, bold = true }
                hl.NeogitChangeUnmerged = { fg = ng.yellow, bold = true }
                -- ポップアップのキー
                hl.NeogitPopupActionKey = { fg = ng.orange, bold = true }
                hl.NeogitPopupSwitchKey = { fg = ng.magenta }
                hl.NeogitPopupOptionKey = { fg = ng.magenta }
                hl.NeogitPopupConfigKey = { fg = ng.magenta }
                hl.NeogitPopupSectionTitle = { fg = ng.blue, bold = true }

                -- Spc ? のヒント（config/shortcuts_memo.lua）。見出しごとに色を分け、キーは見出しと同じ色にする。
                -- 本文の後ろには ReadableTextBackground と同じ暗い背景を敷く（ポップアップは浮動ウィンドウで、
                -- ReadableTextBackground の対象外なので、ウィンドウ全体に敷いて読みやすくする）。
                local memo_bg = pick("#1a1b26", "NONE")
                local memo_text = pick("#c0caf5", "#343b58")
                hl.ShortcutMemoNormal = { fg = memo_text, bg = memo_bg }
                hl.ShortcutMemoBorder = { fg = ng.blue, bg = memo_bg }
                hl.ShortcutMemoTitle = { fg = ng.orange, bg = memo_bg, bold = true }
                hl.ShortcutMemoSub = { fg = pick("#e0e6ff", "#1a1d33"), bold = true }
                hl.ShortcutMemoNote = { fg = pick("#9aa5ce", "#5b6178") }
                hl.ShortcutMemoRule = { fg = pick("#4a5275", "#b4bad0") }
                for index, color in ipairs({
                    ng.blue,
                    ng.orange,
                    ng.green,
                    ng.cyan,
                    ng.magenta,
                    ng.yellow,
                    ng.red,
                    ng.purple,
                    ng.teal,
                }) do
                    hl["ShortcutMemoSection" .. index] = { fg = color, bold = true }
                    hl["ShortcutMemoKey" .. index] = { fg = color, bold = true }
                end

                -- swap ファイルの警告と入力画面（config/swap_exists.lua）。警告は橙、入力画面は Neogit の確認と同じ黄色。
                -- おすすめは緑で、キーは背景も塗って目立たせる。
                hl.SwapExistsNormal = { fg = memo_text, bg = memo_bg }
                hl.SwapExistsWarnBorder = { fg = ng.orange, bg = memo_bg }
                hl.SwapExistsWarnTitle = { fg = ng.orange, bg = memo_bg, bold = true }
                hl.SwapExistsInputBorder = { fg = ng.yellow, bg = memo_bg }
                hl.SwapExistsInputTitle = { fg = ng.yellow, bg = memo_bg, bold = true }
                hl.SwapExistsFile = { fg = ng.blue, bold = true }
                hl.SwapExistsNote = { fg = pick("#9aa5ce", "#5b6178") }
                hl.SwapExistsKey = { fg = ng.yellow, bold = true }
                hl.SwapExistsCaution = { fg = ng.red }
                hl.SwapExistsAdvice = { fg = ng.green, bold = true }
                hl.SwapExistsAdviceKey = { fg = pick("#1a1b26", "#ffffff"), bg = ng.green, bold = true }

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
