local os_config = require("config.os")

if os_config.is_macos then
  local command = vim.fn.exepath("im-select")
  if command == "" then
    -- Desktop apps may not inherit Homebrew's PATH.
    for _, path in ipairs({ "/opt/homebrew/bin/im-select", "/usr/local/bin/im-select" }) do
      if vim.fn.executable(path) == 1 then
        command = path
        break
      end
    end
  end
  if command == "" then
    return
  end

  local group = vim.api.nvim_create_augroup("macos-ime-off", { clear = true })
  vim.api.nvim_create_autocmd({ "VimEnter", "FocusGained", "InsertLeave" }, {
    group = group,
    desc = "Switch to ABC input source on macOS",
    callback = function()
      -- Headless jobs must not change the desktop's input source.
      if #vim.api.nvim_list_uis() == 0 then
        return
      end

      local cmd = { command, "com.apple.keylayout.ABC" }
      if vim.system then
        vim.system(cmd, { text = true }, function() end)
      else
        vim.fn.jobstart(cmd)
      end
    end,
  })
  return
end

if not os_config.is_windows then
  return
end

-- IME に「オフ」を Windows の API で直接伝える。外部コマンドもキーの割り当ても使わない。
local ok, user32, imm32 = pcall(function()
  local ffi = require("ffi")
  ffi.cdef([[
    void *GetForegroundWindow(void);
    void *ImmGetDefaultIMEWnd(void *window);
    intptr_t SendMessageTimeoutW(void *window, unsigned int message, uintptr_t wparam, intptr_t lparam,
      unsigned int flags, unsigned int timeout_ms, uintptr_t *result);
  ]])
  return ffi.load("user32"), ffi.load("imm32")
end)
if not ok then
  return
end

local WM_IME_CONTROL, IMC_SETOPENSTATUS = 0x0283, 0x0006
local SMTO_ABORTIFHUNG = 0x0002

local group = vim.api.nvim_create_augroup("windows-ime-off", { clear = true })
vim.api.nvim_create_autocmd({ "VimEnter", "FocusGained", "InsertLeave" }, {
  group = group,
  desc = "Turn IME off on Windows",
  callback = function()
    if #vim.api.nvim_list_uis() == 0 then
      return
    end
    -- IME の状態はターミナルのウィンドウが持っているので、手前のウィンドウに伝える
    local window = user32.GetForegroundWindow()
    local ime = window ~= nil and imm32.ImmGetDefaultIMEWnd(window) or nil
    if ime ~= nil then
      -- 相手が固まっていても、待つのは 0.1 秒まで
      user32.SendMessageTimeoutW(ime, WM_IME_CONTROL, IMC_SETOPENSTATUS, 0, SMTO_ABORTIFHUNG, 100, nil)
    end
  end,
})
