-- AI completions — dual-mode
-- When site-managed, the site plugin supplies its own completion provider.
-- Otherwise: disabled by default (uncomment copilot below if desired).

if require("jhou.env").managed then
  return {}
end

-- Uncomment to enable GitHub Copilot:
-- return {
--   "github/copilot.vim",
--   config = function()
--     vim.keymap.set("i", "<C-g>", 'copilot#Accept("")', { expr = true, replace_keycodes = false, silent = true })
--   end,
-- }

return {}
