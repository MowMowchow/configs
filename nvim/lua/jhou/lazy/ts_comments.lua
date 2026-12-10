-- Treesitter-aware commentstring (uses built-in defaults for JS/JSX/TS/TSX, Rust,
-- C/C++, SQL, templ, etc.).
return {
  "folke/ts-comments.nvim",
  event = "VeryLazy",
  enabled = vim.fn.has("nvim-0.10.0") == 1,
  opts = {},
}
