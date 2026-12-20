_final: prev: {
  vimPlugins = prev.vimPlugins.extend (
    _vfinal: vprev: {
      # AIDEV-NOTE: nightfox.lib.vim is the shim nightfox loads only under Vim;
      # it replaces vim.log and vim.notify, which Neovim 0.13's own runtime
      # (vim._watch) needs, so nixpkgs' require check fails on a module Neovim
      # never loads. Drop this once nixpkgs' vim plugin overrides skip it.
      nightfox-nvim = vprev.nightfox-nvim.overrideAttrs (old: {
        nvimSkipModules = (old.nvimSkipModules or [ ]) ++ [ "nightfox.lib.vim.init" ];
      });
    }
  );
}
