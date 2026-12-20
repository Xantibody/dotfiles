# Claude Code。設定ファイルの実体は configs/agents/ にあり、home.file で配る。
# 指示書は他の agent と共通なので AGENTS.md の名前で置き、Claude には CLAUDE.md として配る。
# skill は my.skills に集めてここが ~/.claude/skills に並べる。codex 向けの
# ~/.agents/skills は agents.nix が同じ my.skills から並べるので、skill を足すのは 1 箇所。
# Claude が画面を見るための agent-browser (headless Chrome の CLI) もここに置く。
# 手順は configs/agents/skills/browser-verify にあり、上流の使い方 skill は本体が同梱している。
# Chrome 本体は store に無く、初回に `agent-browser install` が Chrome for Testing を落とす。
# 文章をまとめる osekkai の skill も同じく本体 (flake input) 同梱のものを載せる。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
  share = {
    # AIDEV-NOTE: agent-browser は nixpkgs にもあるが上流の更新が速く、llm-agents.nix の方が追従が早い
    # AIDEV-NOTE: llm-agents は overlays.shared-nixpkgs を使わない。こちらの nixpkgs で組み直すと上流と rev が揃わない限り cache.numtide.com に当たらない。README の推奨どおり上流の lock で組んだ packages を差す
    nixpkgs.overlays = [
      (final: _: { llm-agents = inputs.llm-agents.packages.${final.stdenv.hostPlatform.system}; })
      inputs.osekkai.overlays.default
      (import ../../overlays/textlint-rules.nix)
    ];
    home-manager.sharedModules = [
      hm.claude
      hm.textlint
    ];
  };
in
{
  # PR / issue 本文の lint。同じ feature だが perSystem の check まで持つのでファイルを分ける。
  # 保護を書き換える gh 操作の確認と編集前の anchor 表示は
  # rat hook gh-guard / rat hook anchors (modules/rat.nix) にある
  imports = [
    ./_textlint.nix
  ];

  # statusline.sh を手元で作った repo / worktree に向けて回す (statusline.bats)
  perSystem =
    { pkgs, ... }:
    {
      checks.statusline =
        pkgs.runCommand "statusline"
          {
            nativeBuildInputs = [
              pkgs.bats
              pkgs.git
              pkgs.jq
              pkgs.shellcheck
            ];
          }
          ''
            shellcheck -s bash ${../../configs/agents/statusline.sh}
            STATUSLINE_SCRIPT=${../../configs/agents/statusline.sh} bats ${../../configs/agents/statusline.bats}
            touch $out
          '';
    };

  flake.modules.homeManager.claude =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      skillsDir = ../../configs/agents/skills;
      entries = lib.filterAttrs (_: type: type == "directory") (builtins.readDir skillsDir);
      # SKILL.md を持つ dir だけが skill。mcp-defaults / tsgo-lsp は .claude-plugin を持つ
      # Claude 専用の plugin で、置き場所は同じ ~/.claude/skills だが他の agent には渡さない
      isSkill = name: builtins.pathExists (skillsDir + "/${name}/SKILL.md");
      skills = lib.filterAttrs (name: _: isSkill name) entries;
      plugins = lib.filterAttrs (name: _: !isSkill name) entries;
      mount = dir: lib.mapAttrs' (name: src: lib.nameValuePair "${dir}/${name}" { source = src; });
    in
    {
      options.my.skills = lib.mkOption {
        type = lib.types.attrsOf lib.types.path;
        default = { };
        description = "agent に渡す skill。名前が dir 名、値は SKILL.md を含む dir";
      };

      config = {
        home.packages = [
          pkgs.llm-agents.agent-browser
          # skill の手順が osekkai steps / state show を直接呼ぶ。lint-body の runtimeInputs だけでは PATH に出ない
          pkgs.osekkai
        ];

        my.skills = lib.mapAttrs (name: _: skillsDir + "/${name}") skills // {
          # AIDEV-NOTE: configs/agents/skills にコピーしない。package の版と skill の版が常に揃う
          agent-browser = "${pkgs.llm-agents.agent-browser}/share/agent-browser/skills/agent-browser";
          osekkai = "${pkgs.osekkai}/share/osekkai/skills/osekkai";
        };

        home.file = {
          ".claude/CLAUDE.md".source = ../../configs/agents/AGENTS.md;
          # AIDEV-NOTE: telemetry は個別 env で切る。CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC は auto-updater まで止める
          ".claude/settings.json".source = ../../configs/agents/settings.json;
          # jq は macOS なら /usr/bin にあるが、NixOS には無いので runtimeInputs で持たせる
          ".claude/statusline.sh".source = lib.getExe (
            pkgs.writeShellApplication {
              name = "claude-statusline";
              runtimeInputs = [
                pkgs.jq
                pkgs.git
              ];
              # 元のスクリプトは errexit 前提で書かれていないので、挙動を変えない
              bashOptions = [ ];
              text = builtins.readFile ../../configs/agents/statusline.sh;
            }
          );
        }
        // mount ".claude/skills" config.my.skills
        // mount ".claude/skills" (lib.mapAttrs (name: _: skillsDir + "/${name}") plugins);

        my.shell.abbr = {
          cc = {
            cmd = "claude";
            desc = "Claude Code";
          };
          ccp = {
            cmd = "claude --permission-mode plan";
            desc = "plan mode で起動";
          };
          ccBy = {
            cmd = "claude --permission-mode bypassPermissions";
            desc = "bypassPermissions で起動。確認なしで実行する";
          };
          ccHi = {
            cmd = "claude --effort high";
            desc = "effort high で起動";
          };
          ccXh = {
            cmd = "claude --effort xhigh";
            desc = "effort xhigh で起動";
          };
          ccMa = {
            cmd = "claude --effort max";
            desc = "effort max で起動。settings.json には書けない session 限定の値";
          };
        };
      };
    };

  flake.modules.darwin.claude = share;

  flake.modules.nixos.claude = {
    imports = [ share ];
    # Claude Code のネイティブインストーラが落とす汎用 Linux バイナリは interpreter が
    # /lib64/ld-linux-x86-64.so.2 固定で、FHS でない NixOS ではそのままだと起動できない。
    # nix-ld はその位置に shim を置くので、自動更新で新しいバイナリが落ちてきても効き続ける。
    # AIDEV-NOTE: patchelf は自動更新のたびに壊れ、pkgs.claude-code も自前更新で同じ問題に戻るので採らない
    # 必要な libstdc++ / zlib / openssl はモジュールのデフォルト libraries に含まれている。
    programs.nix-ld.enable = true;
  };
}
