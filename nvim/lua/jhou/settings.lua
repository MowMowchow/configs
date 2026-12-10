vim.opt.expandtab = true
vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.softtabstop = 2

-- Remote providers: all off.
--
-- These power *remote plugins* (rplugin) written in Python/Node/Perl/Ruby.
-- Nothing here is one — `~/.local/share/nvim/rplugin.vim` does not exist and no
-- installed plugin ships an rplugin manifest. black, isort and prettier are
-- invoked by conform.nvim as plain executables, which does not involve the
-- provider mechanism at all, and treesitter's "python" is a parser, not this.
--
-- Leaving them on costs a `checkhealth` warning apiece plus an executable probe
-- at startup for each.
vim.g.loaded_python3_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0

-- Line numbers, search, scrolling, splits, and persistent undo
vim.opt.relativenumber = true
vim.opt.number = true
vim.opt.swapfile = false
vim.opt.undofile = true
vim.opt.wrap = false
vim.opt.scrolloff = 8
vim.opt.signcolumn = "yes"
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.showmode = false -- lualine displays the active mode

-- Auto-reload files when changed externally
vim.opt.autoread = true
vim.opt.updatetime = 300 -- CursorHold fires after 300ms idle (default 4000)

-- Clipboard over SSH via built-in OSC 52 (mirrors tmux/tmux.conf).
-- Local macOS/Linux sessions use pbcopy/xclip natively; over SSH, local tools
-- either lack $DISPLAY or target the wrong machine, and tmux can inhibit
-- automatic OSC 52 detection. Paste reads the local unnamed register because
-- kitty/jhou-common.conf keeps clipboard_control write-only for security.
if vim.env.SSH_TTY then
  local function paste()
    return {
      vim.split(vim.fn.getreg(""), "\n"),
      vim.fn.getregtype(""),
    }
  end
  vim.g.clipboard = {
    name = "OSC 52",
    copy = {
      ["+"] = require("vim.ui.clipboard.osc52").copy("+"),
      ["*"] = require("vim.ui.clipboard.osc52").copy("*"),
    },
    paste = {
      ["+"] = paste,
      ["*"] = paste,
    },
  }
end

-- Server socket for remote theme switching (used by the theme-manager daemon).
--
-- Guarded, because serverstart THROWS if the path is taken rather than
-- returning an error, and this file is required before lazy_init and extra —
-- so an uncaught throw here aborts the whole config: no plugins, no LSP, no
-- colorscheme. That is reachable in normal use: nothing removed the socket on
-- exit, so every crash or SIGKILL left one behind, macOS only prunes /tmp
-- after three days, and PIDs get recycled.
--
-- On collision, assume the owner is gone (a live one would hold the same PID)
-- and take the path over. VimLeavePre stops the accumulation at the source.
local socket_path = "/tmp/nvim-theme-" .. vim.fn.getpid() .. ".sock"
if not pcall(vim.fn.serverstart, socket_path) then
  pcall(vim.fn.delete, socket_path)
  pcall(vim.fn.serverstart, socket_path)
end
vim.api.nvim_create_autocmd("VimLeavePre", {
  desc = "Remove the theme socket so stale ones do not pile up in /tmp",
  group = vim.api.nvim_create_augroup("theme-socket-cleanup", { clear = true }),
  callback = function()
    pcall(vim.fn.delete, socket_path)
  end,
})

-- Colorscheme is applied after lazy.nvim loads plugins.
-- See extra.lua for the theme-manager startup integration.
