# felis: セッションがウィンドウより長生きする GPU ターミナル (git.natsukium.com/natsukium/felis)。
# Linux では Hyprland / niri、macOS では OmniWM が窓を並べる前提で、split も tab も持たない felis をそのまま使う。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;

  # 上流が自分の lock で組んだものを置いているキャッシュ
  cache = {
    extra-substituters = [ "https://nix-cache.natsukium.com" ];
    extra-trusted-public-keys = [ "niks3-1:SoIFTPtiPoCW3/OzUkIBKlLG5znMZfbihlr11XAOles=" ];
  };
in
{
  flake.modules.homeManager.felis =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isDarwin;
      app = "${config.programs.felis.package}/Applications/felis.app";

      # felis のセッションで動かすシェル。macOS のログインシェルは zsh のままなので felis 側で指定する
      # AIDEV-NOTE: chsh で fish に変えないのは会社の Mac が Kandji 管理だから。
      # users.users.shell は knownUsers に入れないと効かず、入れると nix-darwin がユーザを管理しだす
      fish = lib.getExe pkgs.fish;

      # 窓を 1 つのグループ (tag group:<name>) のセッションの中に留める。中身は felis-group.sh
      felis-group = pkgs.writeShellApplication {
        name = "felis-group";
        runtimeInputs = [
          config.programs.felis.package
          pkgs.jq
          pkgs.fzf
          pkgs.rust-petname
        ];
        runtimeEnv = {
          # headless の spawn は下の [shell] を読まないので、felis-group が作るセッションには fish を明示する
          FELIS_GROUP_SHELL = fish;
        }
        # Hyper+Q と同じく LaunchServices 経由で .app として窓を開く
        // lib.optionalAttrs isDarwin { FELIS_GROUP_APP = app; };
        text = builtins.readFile ./felis-group.sh;
      };

      # felis の窓の中の chord から felis-group を呼ぶ。押した窓のセッションは
      # FELIS_ORIGIN_SESSION_ID で渡る。background は一時セッションを開かずに裏で走らせる
      # AIDEV-NOTE: store パスで呼ぶ。macOS の felis.app は LaunchServices の PATH で動き、home-manager の bin が載らない
      group = verb: {
        kind = "run";
        background = true;
        command = [
          (lib.getExe felis-group)
          verb
        ];
      };
      # felis-group の fzf のメニューを窓の上の一時セッションに描く chord。こちらは background にしない
      menu = verb: {
        kind = "run";
        command = [
          (lib.getExe felis-group)
          verb
        ];
      };

      # felis に split も tab もない。タブに当たるのはセッションで、
      # kitty でタブ操作だった chord をセッション操作に当てる。
      # 窓は自分のグループのセッションだけを行き来するので、daemon の全セッションを巡る
      # felis の new_session / switch_session ではなく felis-group を呼ぶ。
      # desc は keymap に入らず、chord の一覧を出すためだけに持つ
      # AIDEV-NOTE: kitty の新しい窓 ctrl+shift+enter (同じグループを新しい窓で開く) は外した。
      # 1 つのグループを 2 枚の窓で開くと窓とグループの対応が分からなくなる。新しい窓は Hyper+Q で新しいグループにする
      # split の ctrl+shift+\ と ctrl+shift+- は当てる先がないので、
      # ctrl+shift+- は felis 既定の文字縮小のまま
      chords = [
        {
          key = "ctrl+shift+t";
          action = group "new-session";
          desc = "グループに新しいセッションを開く";
        }
        {
          key = "ctrl+shift+right";
          action = group "next";
          desc = "グループの次のセッションへ";
        }
        {
          key = "ctrl+shift+left";
          action = group "previous";
          desc = "グループの前のセッションへ";
        }
        # グループのセッションを which-key 風のメニューで選ぶ
        {
          key = "ctrl+shift+space";
          action = menu "pick";
          desc = "グループのセッションをメニューから選ぶ";
        }
        # この窓のセッションを別のグループか新しいグループに入れる。Spotlight やコマンド付きで
        # 開いたタグなしのセッションをグループに迎えるため
        {
          key = "ctrl+shift+g";
          action = menu "join";
          desc = "この窓のセッションを別のグループか新しいグループに入れる";
        }
        # メニューで確かめてから殺し、窓はグループの次のセッションへ移すか、最後の 1 つなら閉じる。
        # 窓を閉じるだけならセッションは残る。
        # AIDEV-NOTE: felis の kill_session は使わない。セッションを先に消すので、シェルの終了フックが
        # 動く頃には窓が別グループのセッションへ移っている
        {
          key = "ctrl+shift+w";
          action = menu "kill";
          desc = "メニューで確かめてセッションを殺す";
        }
        # AIDEV-NOTE: kitty の close_tab にあった ctrl+shift+q は当てない。Hyper+Q / $mod+Q が
        # felis を開くキーなので、q で消えると紛らわしい
        {
          key = "ctrl+shift+k";
          action = menu "kill";
          desc = "メニューで確かめてセッションを殺す";
        }
        # Hyper+K (Karabiner が左 Control を ctrl+alt+shift+cmd にする)。
        # ctrl と cmd が乗っていれば Option の文字合成は起きず k のまま届く
        {
          key = "ctrl+alt+shift+super+k";
          action = menu "kill";
          desc = "メニューで確かめてセッションを殺す";
        }
        {
          key = "ctrl+shift+h";
          action = {
            kind = "pipe";
            source = "scrollback";
            ansi = true;
          };
          desc = "スクロールバックをページャで開く";
        }
        # URL を開く。felis は URL を自分で探さないので、
        # 見えている範囲を urlscan に渡して選ばせる
        {
          key = "ctrl+shift+e";
          action = {
            kind = "pipe";
            source = "visible";
            target.command = [
              "${pkgs.urlscan}/bin/urlscan"
              "--compact"
              "--dedupe"
              "--single"
            ];
          };
          desc = "見えている URL を選んで開く";
        }
        {
          key = "ctrl+shift+backspace";
          action = {
            kind = "font_size";
            step = "reset";
          };
          desc = "文字の大きさを戻す";
        }
        {
          key = "ctrl+shift+f5";
          action.kind = "reload";
          desc = "設定を読み直す";
        }
        {
          key = "ctrl+shift+f11";
          action.kind = "toggle_fullscreen";
          desc = "全画面を切り替える";
        }
      ];
    in
    {
      imports = [ inputs.felis.homeManagerModules.felis ];

      programs.felis = {
        enable = true;
        # 上流 module の既定はこちらの nixpkgs で組み直すので、下のキャッシュに当たらない。
        # flake.nix で nixpkgs を follows させていないのも同じ理由
        # darwin module が再署名したものに差し替えるので mkDefault
        package = lib.mkDefault inputs.felis.packages.${pkgs.stdenv.hostPlatform.system}.default;
        settings = {
          font = {
            family = "Explex Console NF";
            # 11pt。Linux は 96dpi で px = pt * 4/3、macOS は 1pt が 1 論理 px
            size_px = if pkgs.stdenv.hostPlatform.isDarwin then 11.0 else 11 * 4.0 / 3.0;
          };

          # dayfox。selection と url の色を持つ key は felis にない
          theme = {
            background = "#f6f2ee";
            foreground = "#3d2b5a";
            palette = {
              black = "#352c24";
              red = "#a5222f";
              green = "#396847";
              yellow = "#ac5402";
              blue = "#2848a9";
              magenta = "#6e33ce";
              cyan = "#287980";
              white = "#f2e9e1";
              bright_black = "#534c45";
              bright_red = "#b3434e";
              bright_green = "#577f63";
              bright_yellow = "#b86e28";
              bright_blue = "#4863b6";
              bright_magenta = "#8452d5";
              bright_cyan = "#488d93";
              bright_white = "#f4ece6";
              indexed = {
                "16" = "#955f61";
                "17" = "#a440b5";
              };
            };
          };
          cursor.color = "#3d2b5a";

          # コマンドなしで開いた窓と new_session のシェル。-l は felis が足さない
          shell.command = [
            fish
            "-l"
          ];

          # タイトルバーを出さない
          window.decorations = false;

          keymap = lib.listToAttrs (map (c: lib.nameValuePair c.key c.action) chords);
        };

        # 窓を閉じて裏に回したセッションの OSC 9 / 99 / 777 を通知に流す (Linux は mako、macOS は通知センター)
        notifications.enable = true;
      };

      # fish の pal (Ctrl+P) に chord の一覧を載せる。Hyper は Karabiner が左 Control から作る修飾の束
      my.shell.shortcuts = map (c: {
        app = "felis";
        key = lib.replaceStrings [ "ctrl+alt+shift+super+" ] [ "hyper+" ] c.key;
        command = if c.action.kind == "run" then lib.last c.action.command else c.action.kind;
        inherit (c) desc;
      }) chords;

      # セッションのシェルが終わる時 (exit / Ctrl-D)、窓をグループの次のセッションへ移し、
      # グループ最後のセッションなら窓を閉じる。felis 自身は終わったセッションの窓をグループを知らずに
      # 別のセッションへ移すので、シェルが終わる前に動かす。
      # AIDEV-NOTE: 付けるのはログインシェルだけ。印の環境変数で最初のシェルを見分ける案は、
      # sessions spawn が呼んだ側の環境を引き継ぐので別セッションに漏れる。exec fish で置き換えると外れる
      programs.fish.interactiveShellInit = ''
        if set -q FELIS_SESSION_ID; and status is-login
            function __felis_group_leave --on-event fish_exit
                ${lib.getExe felis-group} leave
            end
        end
      '';

      home.packages =
        # waybar の custom/felis が呼ぶ。セッションを前面のプロセス名で並べ、窓の付いていない
        # ものは薄くする。tooltip には id とタイトルを出す。waybar が前提なので Linux だけに置く。
        # AIDEV-NOTE: フォーカス中の窓のセッションは出さない。attachment に窓の pid が無く、
        # Hyprland のタイトルとの突き合わせでは同じ "~" の fish を区別できない
        lib.optional pkgs.stdenv.hostPlatform.isLinux (
          pkgs.writeShellApplication {
            name = "felis-waybar";
            runtimeInputs = [
              config.programs.felis.package
              pkgs.jq
            ];
            text = ''
              # daemon が居なければ空を返し、waybar にモジュールを隠させる
              if ! sessions=$(felis sessions list --format json 2>/dev/null); then
                echo '{"text":""}'
                exit 0
              fi
              jq -c '
                def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
                .sessions
                | map(. + { fg: (.foreground // "?" | esc), detached: (.attachments | length == 0) })
                | {
                    text: map(if .detached then "<span alpha=\"45%\">\(.fg)</span>" else .fg end) | join("  "),
                    tooltip: map("\(if .detached then "○" else "●" end) \(.short_id)  \(.fg)  \(.title | esc)") | join("\n")
                  }
              ' <<<"$sessions"
            '';
          }
        )
        ++ [
          # Hyper+Q / $mod+Q / which-key の Terminal / niri の Mod+T / waybar の中クリックが
          # `felis-group new-group` で新しいグループの窓を開く
          felis-group
          # Linux は waybar の custom/felis のクリック、macOS は skhd の cmd+shift+space から開くメニュー。
          #   felis-menu attach: 窓のないグループを選んで窓を開く。1 グループ 1 窓なので、窓のあるグループは出さない
          #   felis-menu manage: 選んだセッションの窓を全部外すか、セッションごと消す。続けて何個でも
          #   felis-menu all: attach の一覧の最後の行 (… sessions) から manage に入る (macOS 用)
          # Linux の見た目は waybar の Bluetooth メニューの rasi を借り、見出しと幅だけ差し替える。
          # macOS は rofi の代わりに Spotlight 風の choose を出す
          (pkgs.writeShellApplication {
            name = "felis-menu";
            runtimeInputs = [
              config.programs.felis.package
              pkgs.jq
              felis-group
            ]
            ++ lib.optional isDarwin pkgs.choose-gui;
            text = ''
              menu() {
                ${
                  if isDarwin then
                    "choose -p felis -w 60"
                  else
                    ''
                      rofi -dmenu -i -p "" -config "$HOME/.config/rofi/bluetooth-menu.rasi" \
                        -theme-str "textbox-custom { content: \"felis\"; } window { width: 480px; }"''
                }
              }

              # 1 行 1 セッション。2 列目の short_id を選択結果から切り出す
              pick() {
                felis sessions list --format json \
                  | jq -r '.sessions[] | "\(if (.attachments | length) == 0 then "○" else "●" end) \(.short_id)  \(.foreground // "?")  \(.title)"' \
                  | menu | awk '{ print $2 }'
              }

              # evict / kill の後は一覧に戻り、Esc で抜けるまで続けて片付けられる。
              # 操作の選択を Esc で閉じても一覧に戻る。殺す前に leave を通し、窓をグループの
              # 次のセッションへ移すか、グループ最後のセッションなら閉じる
              # AIDEV-NOTE: 複数選択にしないのは、macOS の choose に複数選択が無いから
              manage() {
                while id=$(pick) && [ -n "$id" ]; do
                  case "$(printf 'Evict windows\nKill session\n' | menu)" in
                    "Evict windows") felis sessions evict "$id" ;;
                    "Kill session")
                      # pick は short_id を返すが、felis-group は完全な id で一覧と突き合わせる
                      FELIS_SESSION_ID=$(felis sessions info "$id" --format json | jq -r .id) felis-group leave
                      felis sessions kill "$id"
                      ;;
                  esac
                done
              }

              # 窓のないグループを 1 行ずつ出す。行の先頭の語がグループ名
              case "''${1:-}" in
                attach)
                  name=$(felis-group closed | menu | awk '{ print $1 }')
                  [ -n "$name" ] || exit 0
                  exec felis-group reopen "$name"
                  ;;
                manage) manage ;;
                all)
                  name=$({
                    felis-group closed
                    echo "… sessions"
                  } | menu | awk '{ print $1 }')
                  case "$name" in
                    "") exit 0 ;;
                    "…") manage ;;
                    *) exec felis-group reopen "$name" ;;
                  esac
                  ;;
                *)
                  echo "usage: felis-menu attach|manage|all" >&2
                  exit 2
                  ;;
              esac
            '';
          })
        ];
    };

  # felis-group.sh を偽の felis / fzf / petname に向けて回す (felis-group.bats)
  perSystem =
    { pkgs, ... }:
    {
      checks.felis-group =
        pkgs.runCommand "felis-group"
          {
            nativeBuildInputs = [
              pkgs.bats
              pkgs.jq
              pkgs.shellcheck
            ];
          }
          ''
            shellcheck -s bash ${./felis-group.sh}
            FELIS_GROUP_SCRIPT=${./felis-group.sh} bats ${./felis-group.bats}
            touch $out
          '';
    };

  flake.modules.nixos.felis = {
    nix.settings = cache;

    home-manager.sharedModules = [ hm.felis ];
  };

  flake.modules.darwin.felis =
    { config, pkgs, ... }:
    let
      # 素の ad-hoc 署名だと、アクセシビリティ等の許可が rebuild のたびに飛ぶ。
      # felis-group と felis-menu が開く .app はどちらも hm の programs.felis なので、ここで一度だけ作って渡す
      felis =
        (pkgs.callPackage inputs.nix-mac-app-identity { }).stabilizeApp
          inputs.felis.packages.${pkgs.stdenv.hostPlatform.system}.default;
      bin = "${config.home-manager.users.${config.my.user.name}.home.path}/bin";
    in
    {
      nix.settings = cache;

      home-manager.sharedModules = [
        hm.felis
        { programs.felis.package = felis; }
        # 下の skhd のキーも pal に載せる
        {
          my.shell.shortcuts = [
            {
              app = "felis";
              key = "hyper+q";
              command = "new-group";
              desc = "新しいグループの窓を開く";
            }
            {
              app = "felis";
              key = "cmd+shift+space";
              command = "felis-menu all";
              desc = "窓のないグループを開く / セッションの窓を外す・殺す";
            }
          ];
        }
      ];

      # Hyper+Q は Hyprland の $mod+Q に当たり、新しいグループの窓を開く。
      # OmniWM はアプリの起動をホットキーに持てないので skhd に任せる。
      # cmd+q はどのアプリでも終了なので奪わない。
      # cmd+shift+space で felis のセッション一覧を出し、選んだセッションを attach / evict / kill する。
      # cmd+space は Spotlight に残す。奪うとアプリを名前で起動する手段が無くなる
      services.skhd.skhdConfig = ''
        ctrl + alt + shift + cmd - q : ${bin}/felis-group new-group
        cmd + shift - space : ${bin}/felis-menu all
      '';
    };
}
