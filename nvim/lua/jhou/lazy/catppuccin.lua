return {
  "catppuccin/nvim",
  name = "catppuccin",
  lazy = true,
  priority = 1000,
  opts = {
    flavour = "auto",
    integrations = {
      blink_cmp = true,
      harpoon = true,
      illuminate = { enabled = true },
      lsp_saga = true,
      mason = true,
      mini = { enabled = true },
      render_markdown = true,
      telescope = { enabled = true },
      treesitter = true,
    },
  },
}
