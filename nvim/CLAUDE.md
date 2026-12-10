# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This is a Neovim 0.12+ configuration using lazy.nvim as the plugin manager. The configuration is written in Lua and follows a modular structure.

## Architecture

```
init.lua                    # Entry point - loads jhou module
lua/jhou/
  init.lua                  # Main module - loads remap, settings, lazy_init, extra
  env.lua                   # Site-plugin discovery (~/.config/site/*/nvim/init.lua)
  remap.lua                 # Core key mappings (leader = space)
  settings.lua              # Editor settings, SSH OSC 52 clipboard, theme socket
  extra.lua                 # Autocommands (yank highlight, theme, recency)
  live_reload.lua           # Native libuv parent-dir watcher for live external reloads
  recency.lua               # Monotonic in-memory MRU tracker for Harpoon recency list
  lazy_init.lua             # lazy.nvim bootstrap and setup
  lazy/                     # Plugin specs (auto-loaded by lazy.nvim)
```

## Key Bindings Reference

Leader key: `<Space>`

| Mapping | Action |
|---------|--------|
| `<leader>pv` | Open netrw file explorer |
| `<leader>e` / `<leader>E` | Toggle `mini.files` (current file / cwd); `<C-s>`/`<C-v>` open in split |
| `<leader>pf` | Telescope find files |
| `<leader>pg` | Telescope live grep |
| `<leader>sr` | LSP rename symbol |
| `<leader>fm` | Format buffer (`conform.nvim`) |
| `<leader>di` | Show diagnostics float |
| `<leader>dr` | Diff current buffer against on-disk file (`:DiffDisk`) |
| `<leader>pd` | Peek definition (`Lspsaga peek_definition`) |
| `<leader>ptd` | Peek type definition (`Lspsaga peek_type_definition`) |
| `<leader>gd` | Go to definition (`Lspsaga goto_definition`) |
| `<leader>gtd` | Go to type definition (`Lspsaga goto_type_definition`) |
| `<leader>fr` | Find references/implementations (`Lspsaga finder`) |
| `<leader>hh` | Hover info (`Lspsaga hover_doc`) |
| `<leader>ha` | Harpoon add file |
| `<leader>hl` | Harpoon quick menu |
| `<leader>hr` | Harpoon recency list |
| `<C-p>` / `<C-n>` | Harpoon prev/next |
| `<leader>wvs` | Vertical split |
| `<leader>wl` / `<leader>wr` | Navigate left/right windows |
| `<leader>wo` | Close other windows |
| `<leader>wc` | Close current window |
| `<leader>mr` | Toggle markdown rendering (`render-markdown.nvim`; markdown buffers only) |

## LSP Configuration

Mason-managed servers (auto-installed via `mason-org/mason-lspconfig.nvim`):
- `lua_ls` - Lua
- `rust_analyzer` - Rust
- `basedpyright` - Python (with relaxed type checking)
- `clangd` - C/C++
- `ts_ls` - TypeScript/JavaScript
- `html` - HTML
- `snyk_ls` - Installed for manual use (not auto-enabled)

## Formatting (conform.nvim)

Format on save is enabled (blocking 3000ms budget for most filetypes; async `format_after_save` for SQL):
- JS/TS/Web/JSON/YAML/Markdown: `prettier`
- Rust: `rustfmt`
- Python: `isort` + `black`
- Go: `gofmt` + `goimports`
- C/C++: `clang_format`
- Lua: `stylua`
- SQL: `sqlfluff` (postgres dialect)

## Adding New Plugins

Create a new file in `lua/jhou/lazy/` returning a lazy.nvim plugin spec table. The file will be auto-loaded.
