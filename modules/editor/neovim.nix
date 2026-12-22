# nixCats で組む neovim。プラグイン、LSP、フォーマッタ、lua 設定が全部ここに乗る。
# See: https://github.com/BirdeeHub/nixCats-nvim
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
  share = {
    # ichigyo-ls は自作の LSP で、使うのは neovim だけ
    nixpkgs.overlays = [
      (final: _prev: {
        ichigyo-ls = inputs.ichigyo-ls.packages.${final.stdenv.hostPlatform.system}.default;
      })
      (import ../../overlays/nightfox-nvim.nix)
    ];
    home-manager.sharedModules = [ hm.neovim ];
  };
in
{
  flake.modules.darwin.neovim = share;
  flake.modules.nixos.neovim = share;

  flake.modules.homeManager.neovim =
    { lib, pkgs, ... }:
    let
      utils = inputs.nixCats.utils;
      sources = pkgs.callPackage ../../_sources/generated.nix { };

      # HACK(https://github.com/BirdeeHub/nixCats-nvim/pull/417): nixCats は Linux で
      # nvim.desktop を読むが、neovim 0.13 で org.neovim.nvim.desktop に改名された。
      # 古い名前も置いた neovim を渡す。merge されたら settings.neovim-unwrapped ごと消す
      neovimWithDesktopFile = pkgs.symlinkJoin {
        inherit (pkgs.neovim-unwrapped) pname version meta;
        paths = [ pkgs.neovim-unwrapped ];
        postBuild = ''
          cd $out/share/applications
          [ -e nvim.desktop ] || ln -s org.neovim.nvim.desktop nvim.desktop
        '';
        passthru = { inherit (pkgs.neovim-unwrapped) lua; };
      };

      # blink-cmp-dictionary が読む英単語リスト。以前は 4.7 MB の words.txt を
      # repo に置いて ~/.config/nvim/dictionary へ symlink していた。
      dictionary = pkgs.runCommand "nvim-dictionary" { } ''
        mkdir -p $out
        cp ${pkgs.scowl}/share/dict/wamerican.95 $out/words.txt
      '';

      # Custom plugins built from nvfetcher-managed sources
      customPlugins = {
        skkeleton = pkgs.vimUtils.buildVimPlugin {
          name = "skkeleton";
          inherit (sources.skkeleton) src;
        };

        blink-cmp-skkeleton = pkgs.vimUtils.buildVimPlugin {
          name = "blink-cmp-skkeleton";
          inherit (sources.blink-cmp-skkeleton) src;
        };

        blink-cmp-dictionary = pkgs.vimUtils.buildVimPlugin {
          name = "blink-cmp-dictionary";
          doCheck = false;
          inherit (sources.blink-cmp-dictionary) src;
        };

        smooth-cursor = pkgs.vimUtils.buildVimPlugin {
          name = "SmoothCursor-nvim";
          inherit (sources.smooth-cursor) src;
        };

        in-and-out = pkgs.vimUtils.buildVimPlugin {
          name = "in-and-out-nvim";
          inherit (sources.in-and-out) src;
        };

        tiny-code-action = pkgs.vimUtils.buildVimPlugin {
          name = "tiny-code-action-nvim";
          doCheck = false;
          inherit (sources.tiny-code-action) src;
        };

        vim-qfreplace = pkgs.vimUtils.buildVimPlugin {
          name = "vim-qfreplace";
          inherit (sources.vim-qfreplace) src;
        };

        nvim-markdown = pkgs.vimUtils.buildVimPlugin {
          name = "nvim-markdown";
          inherit (sources.nvim-markdown) src;
        };

        tiny-inline-diagnostic = pkgs.vimUtils.buildVimPlugin {
          name = "tiny-inline-diagnostic-nvim";
          doCheck = false;
          inherit (sources.tiny-inline-diagnostic) src;
        };

        tiny-glimmer = pkgs.vimUtils.buildVimPlugin {
          name = "tiny-glimmer-nvim";
          inherit (sources.tiny-glimmer) src;
        };
      };
    in
    {
      imports = [ inputs.nixCats.homeModule ];

      # nixCats には programs.neovim.defaultEditor 相当が無い
      # See: https://github.com/BirdeeHub/nixCats-nvim/issues/297
      config.home.sessionVariables.EDITOR = "nvim";

      config.nixCats = {
        enable = true;

        addOverlays = [
          (utils.standardPluginOverlay inputs)
        ];

        packageNames = [ "nvim" ];

        luaPath = ./neovim/lua;

        # Category definitions
        categoryDefinitions.replace =
          {
            pkgs,
            settings,
            categories,
            extra,
            name,
            mkPlugin,
            ...
          }@packageDef:
          {
            # LSP servers and runtime dependencies
            lspsAndRuntimeDeps = {
              general = with pkgs; [
                tree-sitter
                wordnet
              ];
              lsp = with pkgs; [
                basedpyright
                bash-language-server
                deno
                ichigyo-ls
                fish-lsp
                gopls
                helm-ls
                just-lsp
                lua-language-server
                nixd
                rust-analyzer
                tinymist
                typescript
                typos-lsp
                vscode-langservers-extracted
                yaml-language-server
              ];
              formatters = with pkgs; [
                mdsf
                nixfmt
                oxfmt
                rustfmt
                stylua
                just-formatter
              ];
            };

            # Plugins on the runtimepath from the start: the loader itself and
            # libraries that other plugins require without a packadd.
            startupPlugins = {
              core = with pkgs.vimPlugins; [
                lze
                plenary-nvim
                nvim-web-devicons
                mini-icons
                mini-nvim
                nvim-treesitter
                nvim-treesitter.withAllGrammars
              ];

              edit = with pkgs.vimPlugins; [
                # LSP configs are read from lsp/ on the runtimepath
                nvim-lspconfig

                # blink.cmp sources and icons
                lspkind-nvim
                customPlugins.blink-cmp-skkeleton
                customPlugins.blink-cmp-dictionary
                friendly-snippets

                customPlugins.vim-qfreplace
              ];

              colorscheme = with pkgs.vimPlugins; [
                nightfox-nvim
              ];
            };

            # Plugins packadd-ed by lze on first use (see lua/config/plugins/init.lua)
            optionalPlugins = {
              core = with pkgs.vimPlugins; [
                # File navigation
                telescope-nvim
                telescope-fzf-native-nvim
                oil-nvim

                # Git
                diffview-nvim
                neogit
                gitsigns-nvim

                # UI
                barbar-nvim
                which-key-nvim
              ];

              display = with pkgs.vimPlugins; [
                # Status line
                lualine-nvim

                # Visual enhancements
                flash-nvim
                neoscroll-nvim
                alpha-nvim
                hlchunk-nvim
                nvim-hlslens
                quick-scope

                # Reading mode
                zen-mode-nvim
                twilight-nvim

                # Custom plugins
                customPlugins.smooth-cursor
                customPlugins.tiny-glimmer
              ];

              edit = with pkgs.vimPlugins; [
                # LSP
                fidget-nvim
                lazydev-nvim

                # Completion
                blink-cmp

                # Snippets
                luasnip

                # Formatting
                conform-nvim

                # Editing
                comment-nvim
                customPlugins.in-and-out
                customPlugins.tiny-code-action
                customPlugins.tiny-inline-diagnostic
              ];

              preview = with pkgs.vimPlugins; [
                markdown-preview-nvim
                render-markdown-nvim
                customPlugins.nvim-markdown
              ];

              japanese = [
                pkgs.vimPlugins.denops-vim
                customPlugins.skkeleton
              ];
            };

            # Environment variables
            environmentVariables = { };

            # Extra wrapper args
            extraWrapperArgs = { };
          };

        # Package definitions
        packageDefinitions.replace = {
          nvim =
            { pkgs, name, ... }:
            {
              settings = {
                wrapRc = true;
                aliases = [
                  "vim"
                  "vi"
                ];
              }
              // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
                neovim-unwrapped = neovimWithDesktopFile;
              };

              extra.dictionary_dir = "${dictionary}";

              # Enable all categories
              categories = {
                general = true;
                lsp = true;
                formatters = true;
                core = true;
                display = true;
                edit = true;
                preview = true;
                colorscheme = true;
                japanese = true;
              };
            };
        };
      };
    };
}
