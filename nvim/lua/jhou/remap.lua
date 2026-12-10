-- Core key mappings (leader must be set before lazy.nvim loads plugins)
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- File explorer (netrw)
vim.keymap.set("n", "<leader>pv", vim.cmd.Ex, { desc = "Open netrw file explorer" })

-- LSP rename & diagnostics
vim.keymap.set("n", "<leader>sr", vim.lsp.buf.rename, { silent = true, desc = "Rename symbol" })
vim.keymap.set("n", "<leader>di", vim.diagnostic.open_float, { desc = "Show diagnostics float" })

-- Window management
vim.keymap.set("n", "<leader>wvs", "<cmd>vsplit<CR>", { desc = "Vertical split" })
vim.keymap.set("n", "<leader>wl", "<C-w>h", { desc = "Go to left window" })
vim.keymap.set("n", "<leader>wr", "<C-w>l", { desc = "Go to right window" })
vim.keymap.set("n", "<leader>wo", "<cmd>only<CR>", { desc = "Close other windows" })
vim.keymap.set("n", "<leader>wc", "<cmd>close<CR>", { desc = "Close current window" })

-- Format current buffer (conform locally, site-provided LSP formatter when managed)
vim.keymap.set("n", "<leader>fm", function()
  local ok, conform = pcall(require, "conform")
  if ok and conform then
    conform.format({ async = true, lsp_format = "fallback" })
  else
    vim.lsp.buf.format({ async = true, timeout_ms = 30000 })
  end
end, { desc = "Format buffer" })
