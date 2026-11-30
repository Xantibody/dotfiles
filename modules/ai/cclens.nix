# cclens: Claude Code の transcript と設定を読んで、トークンや手間がどこで無駄になっているかを出す CLI
# (github:lambdalisue/cclens)。store は ~/.local/state/cclens/cclens.db に置かれ、外へは何も送らない。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
  # 上流 CI が main と release ごとに置く。flake.nix で nixpkgs を follows させていないのは、
  # こちらの nixpkgs で組み直すと当たらず、Rust を手元で建てることになるから
  cache = {
    extra-substituters = [ "https://cclens.cachix.org" ];
    extra-trusted-public-keys = [
      "cclens.cachix.org-1:0QUNU6PuVyf+yXOvg3n1rd3FksBoB3s3/Jty50iKRNQ="
    ];
  };
  share = {
    nix.settings = cache;
    home-manager.sharedModules = [ hm.cclens ];
  };
in
{
  flake.modules.homeManager.cclens =
    { pkgs, ... }:
    {
      home.packages = [ inputs.cclens.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    };

  flake.modules.darwin.cclens = share;
  flake.modules.nixos.cclens = share;
}
