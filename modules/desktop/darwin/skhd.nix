# skhd。macOS でホットキーからコマンドを叩く。キーの割り当ては叩く先の機能のファイルが
# services.skhd.skhdConfig に足す。
# Hyper (ctrl+alt+shift+cmd) は Karabiner が左 Control から作る (karabiner.nix)。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
in
{
  flake.modules.homeManager.skhd =
    { lib, ... }:
    {
      # AIDEV-NOTE: skhd は起動時に /etc/skhdrc の symlink を辿った先の store のファイルを見張るので、
      # switch で /etc/static の向きが変わっても読み直さない。nix-darwin も plist が変わらない限り
      # 起こし直さないので、activation で起こし直して新しい skhdrc を読ませる
      home.activation.restartSkhd = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if /bin/launchctl print "gui/$(id -u)/org.nixos.skhd" >/dev/null 2>&1; then
          run /bin/launchctl kickstart -k "gui/$(id -u)/org.nixos.skhd"
        fi
      '';
    };

  flake.modules.darwin.skhd =
    { pkgs, ... }:
    {
      services.skhd = {
        enable = true;
        # 素の skhd は bundle の外の実行ファイルなので、アクセシビリティの許可が
        # /nix/store のパスに付き、rebuild で skhd が入れ替わるたびに取り直しになる
        package = (pkgs.callPackage inputs.nix-mac-app-identity { }).mkAppBundle {
          package = pkgs.skhd;
          identifier = "com.koekeishiya.skhd";
        };
      };

      home-manager.sharedModules = [ hm.skhd ];
    };
}
