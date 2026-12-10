-- nvim-treesitter v1.0+ (main branch). The plugin is now a parser installer +
-- query collection — we wire highlight/indent via FileType autocommands using
-- Neovim's built-in treesitter hooks (`vim.treesitter.start`,
-- `nvim-treesitter.indentexpr`).
--
-- Requires: nvim 0.12+, tree-sitter-cli >= 0.26.1 on PATH, and a C compiler.

-- Note: markdown and markdown_inline are deliberately omitted — Neovim 0.10+
-- bundles both for render-markdown.nvim without switching markdown to
-- nvim-treesitter's experimental indentexpr.
local langs = {
  "bash",
  "c",
  "cpp",
  "go",
  "html",
  "javascript",
  "json",
  "lua",
  "python",
  "rust",
  "toml",
  "tsx",
  "typescript",
  "vim",
  "vimdoc",
  "yaml",
}

return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  -- Upstream explicitly says this plugin does not support lazy-loading.
  lazy = false,
  build = ":TSUpdate",
  config = function()
    local ts_group = vim.api.nvim_create_augroup("jhou-treesitter", { clear = true })

    require("nvim-treesitter").setup({
      install_dir = vim.fn.stdpath("data") .. "/site",
    })

    -- Async parser install — no-op when already installed.
    require("nvim-treesitter").install(langs)

    -- Custom parser: templ. Registered on TSUpdate so :TSUpdate sees it.
    vim.api.nvim_create_autocmd("User", {
      group = ts_group,
      pattern = "TSUpdate",
      callback = function()
        require("nvim-treesitter.parsers").templ = {
          install_info = {
            url = "https://github.com/vrischmann/tree-sitter-templ.git",
            files = { "src/parser.c", "src/scanner.c" },
            branch = "master",
          },
        }
      end,
    })

    -- Map parser names -> Neovim filetypes, skipping legacy dotted compound
    -- names (e.g. `typescript.tsx`) that Neovim no longer recognizes.
    local fts, seen = {}, {}
    for _, lang in ipairs(langs) do
      for _, ft in ipairs(vim.treesitter.language.get_filetypes(lang)) do
        if not ft:find("%.") and not seen[ft] then
          seen[ft] = true
          fts[#fts + 1] = ft
        end
      end
    end

    -- Start highlighting + indentexpr together so they cannot disagree when a
    -- parser is not yet compiled on a fresh host.
    vim.api.nvim_create_autocmd("FileType", {
      group = ts_group,
      pattern = fts,
      callback = function()
        if not pcall(vim.treesitter.start) then
          return
        end
        vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end,
    })
  end,
}
