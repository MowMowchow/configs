-- VCS — dual-mode
-- When site-managed, the site plugin supplies its own VCS integration.
-- Otherwise: vim-fugitive for git.

if require("jhou.env").managed then
  return {}
end

return {
  "tpope/vim-fugitive",
  cmd = {
    "G",
    "Git",
    "Gedit",
    "Gsplit",
    "Gvsplit",
    "Gtabedit",
    "Gdiffsplit",
    "Gvdiffsplit",
    "Gread",
    "Gwrite",
    "Gwq",
    "Ggrep",
    "Glgrep",
    "Gclog",
    "Gllog",
    "GMove",
    "GRename",
    "GDelete",
    "GRemove",
    "GBrowse",
  },
}
