# sops-nix。実際に復号しているのは work host の gitconfig だけ (modules/git/work.nix)。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.homeManager.sops =
    { config, ... }:
    {
      imports = [ inputs.sops-nix.homeManagerModules.sops ];
      sops.age.keyFile = "${config.xdg.configHome}/sops/age/keys.txt";
    };

  flake.modules.darwin.sops = {
    home-manager.sharedModules = [ hm.sops ];
  };

  # 復号は home-manager 側だけなので、NixOS の sops module は載せない
  flake.modules.nixos.sops = {
    home-manager.sharedModules = [ hm.sops ];
  };
}
