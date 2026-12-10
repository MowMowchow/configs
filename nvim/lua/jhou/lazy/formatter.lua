-- Formatting — dual-mode
-- When site-managed, the site plugin owns formatting.
-- Otherwise: conform.nvim with external formatters.

local site_managed = require("jhou.env").managed

if site_managed then
  return {}
end

return {
  "stevearc/conform.nvim",
  event = { "BufWritePre" },
  cmd = { "ConformInfo" },
  dependencies = {
    "mason-org/mason.nvim",
  },
  opts = {
    formatters_by_ft = {
      -- Web development
      javascript = { "prettier" },
      typescript = { "prettier" },
      javascriptreact = { "prettier" },
      typescriptreact = { "prettier" },
      vue = { "prettier" },
      html = { "prettier" },
      css = { "prettier" },
      scss = { "prettier" },
      json = { "prettier" },
      yaml = { "prettier" },
      sql = { "sqlfluff" },
      markdown = { "prettier" },
      -- Rust
      rust = { "rustfmt" },
      -- Python
      python = { "isort", "black" },
      -- Go
      go = { "gofmt", "goimports" },
      -- C/C++
      c = { "clang_format" },
      cpp = { "clang_format" },
      -- Lua
      lua = { "stylua" },
    },
    -- 3000ms accommodates stylua's cold start without falling back to lua_ls
    -- formatting; sqlfluff is sent down format_after_save so SQL saves never stall.
    format_on_save = function(bufnr)
      if vim.bo[bufnr].filetype == "sql" then
        return nil
      end
      return { lsp_format = "fallback", timeout_ms = 3000 }
    end,
    format_after_save = function(bufnr)
      if vim.bo[bufnr].filetype ~= "sql" then
        return nil
      end
      return { lsp_format = "fallback" }
    end,
    formatters = {
      sqlfluff = {
        command = "sqlfluff",
        args = { "format", "--dialect=postgres", "-" },
        stdin = true,
        cwd = function()
          return vim.fn.getcwd()
        end,
      },
    },
  },
}
