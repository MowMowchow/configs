return {
  "nvimdev/lspsaga.nvim",
  -- Deferred: LSP-driven UI, loaded when a language server attaches or a
  -- command/keymap is invoked directly.
  event = "LspAttach",
  cmd = "Lspsaga",
  dependencies = {
    "nvim-treesitter/nvim-treesitter",
    "nvim-tree/nvim-web-devicons",
  },
  keys = {
    { "<leader>pd", "<cmd>Lspsaga peek_definition<CR>", mode = { "n", "v" }, desc = "Peek definition" },
    { "<leader>ptd", "<cmd>Lspsaga peek_type_definition<CR>", mode = { "n", "v" }, desc = "Peek type definition" },
    { "<leader>gd", "<cmd>Lspsaga goto_definition<CR>", mode = { "n", "v" }, desc = "Go to definition" },
    { "<leader>gtd", "<cmd>Lspsaga goto_type_definition<CR>", mode = { "n", "v" }, desc = "Go to type definition" },
    -- <leader>fr (not <leader>f) avoids prefix-colliding with <leader>fm (format).
    { "<leader>fr", "<cmd>Lspsaga finder<CR>", mode = { "n", "v" }, desc = "Find references/implementations" },
    { "<leader>hh", "<cmd>Lspsaga hover_doc<CR>", mode = { "n", "v" }, desc = "Hover documentation" },
  },
  opts = {
    ui = {
      code_action = "",
    },
    finder = {
      max_height = 0.6,
    },
  },
}
