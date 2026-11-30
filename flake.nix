{
  description = "r-aizawa nix conf now!";
  inputs = {
    # small は使わない。NixOS manual のとおりバイナリが少ないサーバー向けのチャンネルで、
    # starship や vim plugin まで手元で組むことになる。darwin で nixpkgs-unstable と比べても
    # cache に無いものは変わらなかったので、NixOS のテストを通った nixos-unstable に揃える
    nixpkgs.url = "git+https://github.com/nixos/nixpkgs?shallow=1&ref=nixos-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
    };
    # modules/ 配下の .nix を再帰的に flake-parts の module として読む。
    # 先頭が `_` のパスは読まないので、flake-parts module でないものはそこに置く。
    import-tree = {
      url = "github:vic/import-tree";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    silentSDDM = {
      url = "github:uiriansan/SilentSDDM";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    xremap = {
      url = "github:xremap/nix-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixCats = {
      url = "github:BirdeeHub/nixCats-nvim";
    };
    brew-nix = {
      url = "github:BatteredBunny/brew-nix";
      inputs = {
        brew-api.follows = "brew-api";
        nixpkgs.follows = "nixpkgs";
        nix-darwin.follows = "nix-darwin";
      };
    };
    brew-api = {
      url = "github:BatteredBunny/brew-api";
      flake = false;
    };
    # git worktree を <repo>@<branch> に切るシェル関数と、その規約を Claude に教える skill
    ha = {
      url = "github:kawarimidoll/ha";
      flake = false;
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    my-nur = {
      url = "github:Xantibody/nur-packages";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mac-app-util = {
      url = "github:hraban/mac-app-util";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
        # cl-nix-lite は mac-app-util の trampoline を組むためだけの依存で、
        # 自前の nixpkgs / flake-parts / treefmt-nix をさらに引いてくる
        cl-nix-lite.inputs.nixpkgs.follows = "nixpkgs";
        cl-nix-lite.inputs.flake-parts.follows = "flake-parts";
        cl-nix-lite.inputs.systems.follows = "systems";
        cl-nix-lite.inputs.treefmt-nix.follows = "treefmt-nix";
      };
    };
    # nix がビルドした .app の ad-hoc 署名を、bundle id だけを名乗る designated
    # requirement で署名し直す。TCC の許可が cdhash に紐づかなくなり rebuild を越える
    nix-mac-app-identity = {
      url = "github:natsukium/nix-mac-app-identity";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # base16 の配色を各アプリの設定に配る。配色そのものは nixpkgs の base16-schemes から引く
    stylix = {
      url = "github:nix-community/stylix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
    systems.url = "github:nix-systems/default";
    # 自分では使わないが、下の input 群が持ち込む 4 コピーを 1 つに畳むために置く
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    mcp-servers-nix = {
      url = "github:natsukium/mcp-servers-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    llm-agents = {
      # nixpkgs は follows させない。上流 CI が自分の lock で組んだものを
      # cache.numtide.com に置いていて、こちらの nixpkgs で組み直すと当たらない
      url = "github:numtide/llm-agents.nix";
      inputs = {
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
        treefmt-nix.follows = "treefmt-nix";
      };
    };
    arto = {
      # nixpkgs は follows させない。上流 CI が自分の lock で組んだものを
      # arto.cachix.org に置いていて、こちらの nixpkgs で組み直すと当たらない
      url = "github:arto-app/Arto";
    };
    ichigyo-ls = {
      url = "github:Xantibody/ichigyo-ls";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
        treefmt-nix.follows = "treefmt-nix";
      };
    };
    kotdiff = {
      url = "github:Xantibody/kotdiff";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
      };
    };
    cclens = {
      # nixpkgs は follows させない。上流 CI が自分の lock で組んだものを
      # cclens.cachix.org に置いていて、こちらの nixpkgs で組み直すと当たらない
      url = "github:lambdalisue/cclens";
      inputs.flake-utils.follows = "flake-utils";
    };
    # 文章をまとめる手順の skill と、その手順を支える Markdown の lint
    osekkai = {
      url = "github:Xantibody/osekkai";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    magical-merchant = {
      url = "github:Xantibody/magical-merchant";
      # nixpkgs は follows させない。CI が自分の lock で組んだ .app と cli を
      # magical-merchant.cachix.org に置いていて、こちらの nixpkgs で組み直すと
      # derivation が変わって当たらず、Tauri アプリを手元で 10 分建てることになる
      inputs.treefmt-nix.follows = "treefmt-nix";
    };
    felis = {
      # 公式の install ガイドが案内する場所。git.natsukium.com/natsukium/felis は移転前の
      # repo で、main が 1761d2a のまま止まり、その rev は nix-cache.natsukium.com にもない
      url = "github:felis-terminal/felis";
      # nixpkgs は follows させない。上流が自分の lock で組んだものを
      # nix-cache.natsukium.com に置いていて、組み直すと Rust を手元で建てることになる
      inputs.flake-parts.follows = "flake-parts";
    };
  };
  outputs =
    { flake-parts, ... }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        # flake.modules.<class>.<name> を生やす flake-parts の extras/modules.nix。
        # lazyAttrsOf なので、host が列挙しない機能は評価されない。
        inputs.flake-parts.flakeModules.modules
        (inputs.import-tree ./modules)
      ];
    };
}
