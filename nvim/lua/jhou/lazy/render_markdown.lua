-- render-markdown.nvim: renders markdown in the buffer itself — headings,
-- code blocks, tables, checkboxes, callouts, links — and shows the raw source
-- again on the line under the cursor, so editing stays plain text.
--
-- Needs the markdown + markdown_inline treesitter parsers. Neovim (0.10+)
-- bundles both, so they are deliberately NOT in treesitter.lua's install list:
-- listing them would also switch markdown buffers to nvim-treesitter's
-- experimental indentexpr, and make this depend on tree-sitter-cli on Linux.
-- Icons need a Nerd Font, which both installers provide.

return {
  "MeanderingProgrammer/render-markdown.nvim",
  ft = { "markdown" },
  dependencies = {
    "nvim-treesitter/nvim-treesitter",
    "nvim-tree/nvim-web-devicons",
  },
  keys = {
    { "<leader>mr", "<cmd>RenderMarkdown toggle<cr>", ft = "markdown", desc = "Toggle markdown rendering" },
  },
  ---@module 'render-markdown'
  ---@type render.md.UserConfig
  opts = {
    -- Checkbox and callout completions through the plugin's in-process LSP,
    -- which blink.cmp's existing `lsp` source picks up with no change there.
    completions = { lsp = { enabled = true } },

    -- No gutter signs. 'signcolumn' is the default "auto", and the signs are
    -- cleared in insert mode and only drawn for the visible range, so with
    -- them on the gutter grew and shrank by 2 columns on every i/<Esc> and
    -- while scrolling — the whole text jumped sideways. It also truncated
    -- lspsaga hover floats, which are rendered with the normal-buffer config.
    sign = { enabled = false },

    -- Off: needs the latex parser plus utftex or latex2text, which neither
    -- installer provides, so it rendered nothing and only added three
    -- permanent :checkhealth warnings (same policy as rocks in lazy_init.lua).
    latex = { enabled = false },

    -- The raw-view values the plugin restores when not rendering. Its own
    -- default reads vim.o.* when the plugin loads, i.e. from whatever window
    -- is current then — and when the first markdown buffer of a session is an
    -- LSP hover float, that window has conceallevel=2, which then became the
    -- "raw" value for every markdown window. Pin them to the global options.
    win_options = {
      conceallevel = { default = vim.go.conceallevel },
      concealcursor = { default = vim.go.concealcursor },
    },
  },
}
