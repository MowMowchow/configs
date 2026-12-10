-- LSP configuration — dual-mode
-- When a site plugin owns the language stack it supplies the servers;
-- this file then provides only lspconfig + completion capabilities.
-- Otherwise: Mason + external LSPs for personal development.

local site_managed = require("jhou.env").managed

if site_managed then
  return {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile" },
    dependencies = {
      "saghen/blink.cmp",
    },
    config = function()
      local capabilities = require("blink.cmp").get_lsp_capabilities()
      vim.lsp.config("*", { capabilities = capabilities })
    end,
  }
end

return {
  "neovim/nvim-lspconfig",
  -- Deferred until the first buffer is read (or :Mason is invoked directly).
  event = { "BufReadPre", "BufNewFile" },
  cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUninstallAll", "MasonLog", "MasonUpdate" },
  dependencies = {
    "mason-org/mason.nvim",
    "mason-org/mason-lspconfig.nvim",
    "saghen/blink.cmp",
  },

  config = function()
    require("mason").setup()
    require("mason-lspconfig").setup({
      ensure_installed = {
        "lua_ls",
        "rust_analyzer",
        "basedpyright",
        "clangd",
        "ts_ls",
        "html",
        "snyk_ls",
      },
      -- Only enable the servers explicitly listed below; without this, snyk_ls
      -- auto-attaches to every buffer and floods :messages with auth errors.
      automatic_enable = false,
    })

    vim.diagnostic.config({
      float = {
        border = "rounded",
        source = "if_many",
      },
    })

    local capabilities = require("blink.cmp").get_lsp_capabilities()
    vim.lsp.config("*", { capabilities = capabilities })

    -- Drop legacy compound filetypes (c.doxygen, cpp.doxygen) that Neovim does
    -- not recognize and checkhealth flags as unknown.
    vim.lsp.config("clangd", {
      filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
    })

    vim.lsp.config("basedpyright", {
      settings = {
        basedpyright = {
          analysis = {
            autoSearchPaths = true,
            useLibraryCodeForTypes = true,
            diagnosticSeverityOverrides = {
              reportAny = "none",
              reportExplicitAny = "none",
              reportUnknownVariableType = "none",
              reportUnknownMemberType = "none",
              reportUnknownArgumentType = "none",
              reportMissingTypeStubs = "none",
            },
          },
        },
      },
    })

    vim.lsp.config("lua_ls", {
      settings = {
        Lua = {
          diagnostics = {
            globals = { "vim" },
          },
          workspace = {
            checkThirdParty = false,
          },
        },
      },
    })

    -- Drop legacy compound filetypes (javascript.jsx, typescript.tsx) that
    -- Neovim no longer produces and checkhealth flags as unknown.
    vim.lsp.config("ts_ls", {
      filetypes = {
        "javascript",
        "javascriptreact",
        "typescript",
        "typescriptreact",
      },
    })

    vim.lsp.enable({
      "rust_analyzer",
      "clangd",
      "basedpyright",
      "lua_ls",
      "ts_ls",
      "html",
    })
  end,
}
