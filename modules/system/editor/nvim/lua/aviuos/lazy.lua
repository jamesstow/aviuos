-- Bootstraps lazy.nvim and LazyVim, as in the LazyVim starter, with three
-- differences for living read-only in /etc:
--   * the lockfile is kept in ~/.local/share/nvim, seeded from the one
--     shipped here, so everyone starts on the plugin versions aviuos tested
--     and :Lazy update still works per user;
--   * this directory is kept on the runtimepath (lazy.nvim resets it);
--   * the language extras are switched on here instead of in lazyvim.json
--     (extras a user picks in :LazyExtras are added on top, from
--     ~/.config/nvim/lazyvim.json).

local data = vim.fn.stdpath("data")
local here = vim.g.aviuos_nvim_dir

local lockfile = data .. "/lazy-lock.json"
if not vim.uv.fs_stat(lockfile) then
  vim.fn.mkdir(data, "p")
  vim.uv.fs_copyfile(here .. "/lazy-lock.json", lockfile)
  -- The copy keeps the store's read-only mode; Lazy needs to write it.
  vim.uv.fs_chmod(lockfile, tonumber("644", 8))
end

local lazypath = data .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- Only imported when there is one: lazy.nvim complains about an import
-- that finds nothing.
local user_plugins = vim.uv.fs_stat(vim.fn.stdpath("config") .. "/lua/plugins") ~= nil

require("lazy").setup({
  spec = {
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },

    -- Languages. Each extra brings its treesitter parsers, formatters and
    -- server settings; the servers themselves are on PATH from Nix.
    { import = "lazyvim.plugins.extras.lang.go" },
    { import = "lazyvim.plugins.extras.lang.rust" },
    { import = "lazyvim.plugins.extras.lang.python" },
    { import = "lazyvim.plugins.extras.lang.typescript" },
    { import = "lazyvim.plugins.extras.lang.dotnet" },
    { import = "lazyvim.plugins.extras.lang.clangd" },
    { import = "lazyvim.plugins.extras.lang.cmake" },
    { import = "lazyvim.plugins.extras.lang.json" }, -- JSON, JSONC and JSON5
    { import = "lazyvim.plugins.extras.lang.yaml" },
    { import = "lazyvim.plugins.extras.lang.toml" },
    { import = "lazyvim.plugins.extras.lang.nix" },
    { import = "lazyvim.plugins.extras.lang.markdown" },
    { import = "lazyvim.plugins.extras.lang.docker" },
    { import = "lazyvim.plugins.extras.lang.terraform" },
    { import = "lazyvim.plugins.extras.formatting.prettier" },
    { import = "lazyvim.plugins.extras.linting.eslint" },

    { import = "aviuos.plugins" },

    -- The user's own tweaks, last so they win (see init.lua).
    user_plugins and { import = "plugins" } or nil,
  },
  lockfile = lockfile,
  defaults = {
    lazy = false,
    version = false,
  },
  install = { colorscheme = { "tokyonight", "habamax" } },
  checker = { enabled = true, notify = false },
  performance = {
    rtp = {
      paths = { here },
      disabled_plugins = {
        "gzip",
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
})
