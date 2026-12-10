return {
  "RRethy/vim-illuminate",
  event = { "BufReadPost", "BufNewFile" },
  opts = {
    providers = { "lsp", "treesitter", "regex" },
    delay = 100,
    filetypes_denylist = {
      "dirbuf",
      "dirvish",
      "fugitive",
      "harpoon",
      "minifiles",
      "sagafinder",
      "TelescopePrompt",
    },
    large_file_cutoff = 10000,
    min_count_to_highlight = 1,
  },
  config = function(_, opts)
    require("illuminate").configure(opts)
  end,
}
