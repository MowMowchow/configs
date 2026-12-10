local site_managed = require("jhou.env").managed

return {
  "saghen/blink.cmp",
  version = "1.*",

  -- Deferred to the first insert/command-line. lsp.lua's explicit
  -- `require("blink.cmp").get_lsp_capabilities()` still pulls it in as needed
  -- when a buffer opens.
  event = { "InsertEnter", "CmdlineEnter" },

  opts = {
    -- Prefer the native Rust fuzzy matcher (typo tolerance, proximity, frecency)
    -- with silent Lua fallback when offline/proxied; stay pure Lua on
    -- site-managed hosts where corporate proxies block binary downloads.
    fuzzy = { implementation = site_managed and "lua" or "prefer_rust" },

    keymap = {
      preset = "none",
      ["<CR>"] = { "accept", "fallback" },
      ["<Tab>"] = { "select_next", "fallback" },
      ["<S-Tab>"] = { "select_prev", "fallback" },
    },

    appearance = {
      nerd_font_variant = "mono",
    },

    sources = {
      default = { "lsp", "path", "buffer" },
    },

    completion = {
      documentation = {
        auto_show = true,
        auto_show_delay_ms = 200,
        window = {
          border = "rounded",
          direction_priority = {
            menu_north = { "e", "w", "n", "s" },
            menu_south = { "e", "w", "s", "n" },
          },
        },
      },
      menu = {
        border = "rounded",
      },
    },
  },

  -- Allow site plugins to append their own completion sources
  opts_extend = { "sources.default" },
}
