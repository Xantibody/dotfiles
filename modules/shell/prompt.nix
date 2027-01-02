# シェルを開いたときに出るもの: プロンプト、ディレクトリ移動、環境の自動読み込み。
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
  share = {
    home-manager.sharedModules = [ hm.prompt ];
  };
in
{
  flake.modules.homeManager.prompt = {
    programs = {
      starship = {
        enable = true;
        settings = {
          # 今日がどれだけ終わったかを、入力行の右端に 24 時間の棒で出す。描画は tools/countdown
          right_format = "\${custom.day}";
          custom.day = {
            description = "今日がどれだけ終わったか";
            command = "rat countdown day";
            when = true;
            # 指定しないと、プロンプトを出すたびに fish がもう 1 つ起動する
            shell = [ "sh" ];
            format = "$output";
          };
        };
      };
      zoxide.enable = true;
      fastfetch.enable = true;
      direnv = {
        enable = true;
        nix-direnv.enable = true;
      };
    };
  };

  flake.modules.darwin.prompt = share;
  flake.modules.nixos.prompt = share;
}
