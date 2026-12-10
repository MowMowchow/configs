return {
  "nvim-telescope/telescope.nvim",
  -- 0.2+ required: 0.1.x calls nvim-treesitter's removed master-branch API
  -- (`parsers.ft_to_lang`), crashing file previews on Neovim 0.12 + main branch.
  version = "*",
  cmd = "Telescope",
  dependencies = {
    "nvim-lua/plenary.nvim",
  },
  keys = {
    {
      "<leader>pf",
      function()
        require("telescope.builtin").find_files()
      end,
      desc = "Telescope find files",
    },
    {
      "<leader>pg",
      function()
        require("telescope.builtin").live_grep()
      end,
      desc = "Telescope live grep",
    },
  },
  opts = {
    defaults = {
      file_ignore_patterns = { "^%.git/" },
    },
  },
}
