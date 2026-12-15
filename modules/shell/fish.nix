# fish。abbr は機能ごとのファイルから my.shell.abbr に足してもらう。
# 一覧を別に手書きすると必ずずれるので、shellAbbrs とパレット (`pal`) は
# どちらもこの 1 つの定義から生成する。
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
  share = {
    home-manager.sharedModules = [ hm.fish ];
  };
in
{
  flake.modules.homeManager.fish =
    {
      config,
      lib,
      ...
    }:
    let
      # 行は "種別:::キー:::コマンド:::説明"。区切りはどの列にも現れない ":::"。
      # 種別はパレットが選択後の動作を決めるのに使う
      abbrRows = lib.mapAttrsToList (k: v: ''"abbr:::${k}:::${v.cmd}:::${v.desc}"'') config.my.shell.abbr;

      # meta.description は fish の "..." の中に置くので、そこで解釈される 3 文字を潰す。
      escape = lib.replaceStrings [ "\\" "\"" "$" ] [ "\\\\" "\\\"" "\\$" ];

      # AIDEV-NOTE: description なしを落とすのは hm-session-vars など home-manager の内部物を消すため
      # ツールにキーはないので、キー列は空にする
      toolRows = map (p: ''"tool:::${""}:::${lib.getName p}:::${escape p.meta.description}"'') (
        lib.filter (p: (p.meta.description or "") != "") config.home.packages
      );

      # 他のアプリのショートカット。fish からは押せないので、種別列にアプリ名を出して一覧に載せるだけ
      shortcutRows = map (
        s: ''"${s.app}:::${s.key}:::${s.command}:::${escape s.desc}"''
      ) config.my.shell.shortcuts;

      rows = abbrRows ++ toolRows ++ shortcutRows;
    in
    {
      options.my.shell.abbr = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              cmd = lib.mkOption {
                type = lib.types.str;
                description = "展開されるコマンド";
              };
              desc = lib.mkOption {
                type = lib.types.str;
                description = "pal パレットに出す説明";
              };
            };
          }
        );
        default = { };
        description = "fish の abbr。定義した機能のファイルから足す";
      };

      options.my.shell.shortcuts = lib.mkOption {
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              app = lib.mkOption {
                type = lib.types.str;
                description = "ショートカットを受けるアプリ。pal の種別列に出る";
              };
              key = lib.mkOption {
                type = lib.types.str;
                description = "押すキー";
              };
              command = lib.mkOption {
                type = lib.types.str;
                default = "";
                description = "キーが呼ぶもの";
              };
              desc = lib.mkOption {
                type = lib.types.str;
                description = "pal パレットに出す説明";
              };
            };
          }
        );
        default = [ ];
        description = "fish の外のショートカット。pal に一覧として載せる。定義した機能のファイルから足す";
      };

      config = {
        home.shell.enableFishIntegration = true;

        programs.fish = {
          enable = true;
          shellAbbrs = lib.mapAttrs (_: v: v.cmd) config.my.shell.abbr;
          functions = {
            # 起動時の挨拶の代わりに、今年の残り日数 (今日を含まない) と過ぎた分の棒を出す。
            # 色は dayfox のパレットに無い鮮やかなラズベリーにして、ふだんの出力に紛れないようにする
            # AIDEV-NOTE: figlet の立体文字 (larry3d) は細い斜め線ばかりで数字が読みにくく、やめた
            fish_greeting = {
              description = "今年の残り日数を色付きの見出しと棒で出す";
              body = ''
                set -l year (date +%Y)
                set -l days 365
                if test (math "$year % 4") -eq 0 -a \( (math "$year % 100") -ne 0 -o (math "$year % 400") -eq 0 \)
                    set days 366
                end
                # %j は 045 のように 0 埋めされるので、math に渡す前に先頭の 0 を落とす
                set -l today (string trim -l -c 0 -- (date +%j))
                set -l left (math $days - $today)
                set -l unit days
                test $left -eq 1; and set unit day

                set -l accent d61f69
                set -l width 40
                set -l gone (math -s0 $width \* $today / $days)

                # 反転で地の色の字を accent の帯に抜き、数字をバッジにする。U+F051F は Nerd Font の砂時計
                set_color -o -r $accent
                echo -n " "\U000F051F" $left "
                set_color normal
                set_color -o $accent
                echo " $unit left in $year"
                # 1 月 1 日は過ぎた分が 0 本で、string repeat が何も返さない。" "(…) と繋ぐと
                # 空白ごと消えるので、引数が無くても書式を出す printf で描く
                set_color 837a72
                printf ' %s' (string repeat -n $gone ━)
                set_color $accent
                printf '%s\n' (string repeat -n (math $width - $gone) ━)
                set_color normal
              '';
            };
            # AIDEV-NOTE: commandline はコマンド実行中には効かないので、pal は Ctrl+P からしか使えない
            pal = {
              description = "キーバインド・abbr・入れたツールを fzf から引く (Ctrl+P)";
              body = ''
                # AIDEV-NOTE: 空のコマンド置換は引数ゼロ個に消えるので、--query には必ず変数をクォートで渡す
                set -l query (string join ' ' -- $argv)
                set -l rows${lib.concatMapStrings (row: " \\\n    ${row}") rows}

                # キーバインドだけは定義を書き写さずに bind から拾う。--preset は fish と vi の
                # 組み込みで数百行あり、-M の行は default 側と同じ内容の重複
                for line in (bind | string match -rv -- '^#|--preset|^bind -M ')
                    set -l f (string split -m 2 ' ' -- $line)
                    # functions -v -D の 5 行目が description (fish のドキュメントによる)
                    set -l detail (functions -v -D $f[3] 2>/dev/null)
                    set -l desc $detail[5]
                    test "$desc" = n/a; and set desc ""
                    set -a rows (string join ':::' key $f[2] $f[3] $desc)
                end

                # 種別とキーの列幅は一番長いものに合わせる。felis の ctrl+shift+backspace のような
                # 長いキーに固定幅を合わせると、短い fish のキーの行が間延びする
                set -l kind_width 0
                set -l key_width 0
                for row in $rows
                    set -l f (string split ':::' -- $row)
                    set kind_width (math max $kind_width, (string length -- $f[1]))
                    set key_width (math max $key_width, (string length -- $f[2]))
                end

                # 表示列のうしろにタブで種別とコマンドを隠す。fzf は選んだ行をそのまま返すので、
                # --with-nth で見せる列を絞っても隠した側は取り出せる
                set -l picked (
                    for row in $rows
                        set -l f (string split ':::' -- $row)
                        printf '%-'$kind_width's  %-'$key_width's  %-22s  %s\t%s\t%s\n' \
                            $f[1] $f[2] $f[3] $f[4] $f[1] $f[3]
                    end | sort | fzf --delimiter \t --with-nth 1 \
                        --query "$query" \
                        --header 'Enter: キーは実行 / abbr と tool はプロンプトへ / ほかのアプリのキーは見るだけ'
                )

                if test -z "$picked"
                    commandline -f repaint
                    return
                end

                set -l field (string split \t -- $picked)
                switch $field[2]
                    case key
                        commandline -f repaint
                        # 引数を取らない widget なのでそのまま呼ぶ
                        $field[3]
                    case abbr tool
                        # abbr は引数を前提にしているものが多く、tool はパッケージ名とコマンド名が
                        # 食い違うことがある (ripgrep -> rg)。どちらも実行せず打ちかけの状態にする
                        commandline -r $field[3]
                        commandline -f repaint
                    case '*'
                        # my.shell.shortcuts の行。そのアプリでしか押せないので何もしない
                        commandline -f repaint
                end
              '';
            };
            # AIDEV-NOTE: root が private と work の 2 つあるので --full-path。相対パスからは root を戻せない
            ghq-cd = {
              description = "ghq 管理下のリポジトリを fzf で選んで移動する";
              body = ''
                set -l dir (ghq list --full-path | fzf --preview 'eza --icons -1 --color=always {}')
                test -n "$dir"; and cd $dir
                commandline -f repaint
              '';
            };
          };
          interactiveShellInit = ''
            fish_vi_key_bindings

            # fzf 側が insert にも張っているのに合わせ、default モードにも同じキーを置く
            bind \cp pal
            bind -M insert \cp pal
            bind \cg ghq-cd
            bind -M insert \cg ghq-cd

            # Nightfox Color Palette
            # Style: dayfox
            # Upstream: https://github.com/edeneast/nightfox.nvim/raw/main/extra/dayfox/dayfox.fish
            set -l foreground 3d2b5a
            set -l selection e7d2be
            set -l comment 837a72
            set -l red a5222f
            set -l orange 955f61
            set -l yellow ac5402
            set -l green 396847
            set -l purple 6e33ce
            set -l cyan 287980
            set -l pink a440b5

            # Syntax Highlighting Colors
            set -g fish_color_normal $foreground
            set -g fish_color_command $cyan
            set -g fish_color_keyword $pink
            set -g fish_color_quote $yellow
            set -g fish_color_redirection $foreground
            set -g fish_color_end $orange
            set -g fish_color_error $red
            set -g fish_color_param $purple
            set -g fish_color_comment $comment
            set -g fish_color_selection --background=$selection
            set -g fish_color_search_match --background=$selection
            set -g fish_color_operator $green
            set -g fish_color_escape $pink
            set -g fish_color_autosuggestion $comment

            # Completion Pager Colors
            set -g fish_pager_color_progress $comment
            set -g fish_pager_color_prefix $cyan
            set -g fish_pager_color_completion $foreground
            set -g fish_pager_color_description $comment
          '';
        };

        my.shell.abbr = {
          n = {
            cmd = "nvim";
            desc = "エディタを開く";
          };
          ll = {
            cmd = "eza --icons -lahF";
            desc = "隠しファイル込みの詳細一覧";
          };
          gq = {
            cmd = "ghq-cd";
            desc = "ghq のリポジトリへ移動（Ctrl+G でも可）";
          };
        };
      };
    };

  flake.modules.darwin.fish =
    { pkgs, ... }:
    {
      imports = [ share ];
      # chsh で選べるようにする
      environment.shells = [ pkgs.fish ];
      programs.fish = {
        enable = true;
        # https://github.com/nix-community/home-manager/issues/8435#issuecomment-3702010953
        useBabelfish = true;
      };
    };

  flake.modules.nixos.fish = {
    imports = [ share ];
    programs.fish.enable = true;
  };
}
