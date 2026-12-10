{ config, pkgs, lib, ... }:

# A batteries-included Neovim for everyone: LazyVim, with language servers,
# formatters and linters for Go, Lua, .NET, Rust, Python, JS/TS, C/C++,
# Bash, YAML, JSON, TOML, Nix, Markdown, Docker and Terraform already
# installed, and direnv/devenv-aware.
#
# How it stays a default rather than a rule: the LazyVim config is put in
# /etc/xdg/nvim, which Neovim only reads when a user has no
# ~/.config/nvim/init.lua (or init.vim) of their own. Anyone with their own
# config keeps it, untouched.
#
# The plugins themselves are fetched by lazy.nvim on first start, at the
# versions in nvim/lazy-lock.json; the language servers are Nix packages on
# the system PATH (Mason is switched off, see nvim/lua/plugins/aviuos.lua).
# A project's devenv shell comes earlier on PATH, so its own versions win.

let
  cfg = config.aviuos.editor;
in
{
  options.aviuos.editor = {
    enable = lib.mkEnableOption "Neovim with LazyVim and language servers as the default editor";
  };

  config = lib.mkIf cfg.enable {
    programs.neovim = {
      enable        = true;
      defaultEditor = lib.mkDefault true;
      viAlias       = lib.mkDefault true;
      vimAlias      = lib.mkDefault true;
    };

    environment.etc."xdg/nvim".source = ./nvim;

    environment.systemPackages = with pkgs; [
      # What LazyVim itself needs: plugins are git clones, treesitter
      # parsers are compiled locally, and the pickers shell out to these.
      git curl gcc gnumake tree-sitter ripgrep fd fzf lazygit

      # Lua
      lua-language-server stylua
      # Go
      gopls gotools gofumpt golangci-lint delve gomodifytags impl
      # .NET (C# and F#)
      omnisharp-roslyn csharpier netcoredbg fsautocomplete fantomas
      # Rust
      rust-analyzer bacon
      # Python
      pyright ruff
      # JavaScript and TypeScript (vscode-langservers-extracted is also
      # JSON, HTML, CSS and ESLint)
      vtsls vscode-langservers-extracted prettierd prettier
      # C and C++
      clang-tools
      # Bash
      bash-language-server shellcheck shfmt
      # YAML, TOML
      yaml-language-server taplo
      # Nix, which devenv.nix is too
      nil nixfmt statix
      # Markdown
      marksman markdownlint-cli2 markdown-toc
      # Docker
      dockerfile-language-server docker-compose-language-service hadolint
      # Terraform
      terraform-ls tflint
    ];
  };
}
