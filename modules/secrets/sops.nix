# sops-nix。どの secret を復号するかは、それを使う機能のファイルが書く。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.homeManager.sops =
    { config, ... }:
    {
      imports = [ inputs.sops-nix.homeManagerModules.sops ];
      sops.age.keyFile = "${config.xdg.configHome}/sops/age/dotfiles.txt";
    };

  flake.modules.darwin.sops = {
    home-manager.sharedModules = [ hm.sops ];
  };

  # 復号は home-manager 側だけなので、NixOS の sops module は載せない
  flake.modules.nixos.sops = {
    home-manager.sharedModules = [ hm.sops ];
  };
}
