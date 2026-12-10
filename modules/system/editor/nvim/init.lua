-- The aviuos default Neovim: LazyVim, with every language server coming from
-- Nix rather than Mason (see ../default.nix for the list).
--
-- This file is /etc/xdg/nvim/init.lua, and Neovim only reads it when the
-- user has no ~/.config/nvim/init.lua (or init.vim). So there are two ways
-- to make it your own, and an update never overwrites either:
--
--   * Tweak it: add files under ~/.config/nvim/lua/ and leave out init.lua.
--       lua/plugins/*.lua   plugin specs, loaded after aviuos's, as in
--                           any LazyVim config (add, change or disable)
--       lua/config/options.lua, keymaps.lua, autocmds.lua
--                           loaded by LazyVim as usual
--   * Replace it: write your own ~/.config/nvim/init.lua, and none of this
--     is loaded at all.
--
-- Everything aviuos ships lives under lua/aviuos/, so it can't clash with
-- those files.

-- Where this config lives (/etc/xdg/nvim). lazy.nvim resets the runtimepath
-- on startup, so aviuos/lazy.lua hands this back to it to keep lua/ visible.
vim.g.aviuos_nvim_dir = vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))

require("aviuos.lazy")
