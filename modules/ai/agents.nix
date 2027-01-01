# Claude Code 以外の AI エージェント CLI と、それらが引く MCP サーバ。
# codex には Claude と同じ指示書 (configs/agents/AGENTS.md) と同じ skill (my.skills) を渡す。
# Claude Code は ~/.agents/ を読まないので、skill dir は agent ごとに 1 本ずつ並べる。
{ inputs, config, ... }:
let
  hm = config.flake.modules.homeManager;
  share =
    { pkgs, ... }:
    {
      nixpkgs.overlays = [
        inputs.mcp-servers-nix.overlays.default
        # claude.nix と同じく上流の lock で組んだ packages を差す。理由はそちらの AIDEV-NOTE
        (final: _: { llm-agents = inputs.llm-agents.packages.${final.stdenv.hostPlatform.system}; })
      ];
      home-manager.sharedModules = [ hm.agents ];

      # codex の宣言分はシステム層に置く。codex は CLI > project > profile > user > cloud >
      # /etc/codex/config.toml > builtin の順に重ねるので、ここに書けば user 層と衝突しない。
      # AIDEV-NOTE: ~/.codex/config.toml は置かない。codex が trust / plugins を書き込み、symlink は起動時に実体で置き換える (openai/codex#6646)
      # command は絶対パス。Codex app が spawn する MCP には shell の PATH が届かない
      environment.etc."codex/config.toml".text = ''
        [mcp_servers.ck]
        command = "${pkgs.llm-agents.ck}/bin/ck"
        args = ["--serve"]

        [mcp_servers.codegraph]
        command = "${pkgs.llm-agents.codegraph}/bin/codegraph"
        args = ["serve", "--mcp"]

        [mcp_servers.context7]
        url = "https://mcp.context7.com/mcp"

        [mcp_servers.deepwiki]
        url = "https://mcp.deepwiki.com/mcp"
      '';
      # Claude の permissions.deny に当たる sleep・rm -rf・main への push の拒否。codex は各層の rules/*.rules を
      # execpolicy として読み、forbidden は承認方針や sandbox の設定より先に効く
      environment.etc."codex/rules/deny.rules".source = ./codex-rules/deny.rules;
    };
in
{
  flake.modules.homeManager.agents =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      home.packages = with pkgs; [
        context7-mcp
        # agent が引くツール。hook / MCP の配線は Claude 側が configs/agents/settings.json と
        # mcp-defaults、codex 側が /etc/codex/config.toml
        # AIDEV-NOTE: Claude の PreToolUse には載せない。auto mode は hook が書き換えた Bash を審査せず差し戻し、同じ呼び出しを打ち直させる
        llm-agents.rtk # Bash 出力を圧縮する proxy。hook で前置するのは codex だけ
        llm-agents.ck # 意味検索の grep。`ck --sem`、MCP は `ck --serve`
        llm-agents.codegraph # コードのシンボルと呼び出しのグラフ。MCP は `codegraph serve --mcp`
      ];

      home.file = {
        ".codex/AGENTS.md".source = ../../configs/agents/AGENTS.md;
        # rtk の hook。codex は updatedInput を permissionDecision "allow" と一緒の時だけ当てるので、
        # それを返す `rtk hook codex` を使う (`rtk hook claude` は allow を付けず、書き換えが効かない)。
        # allow の後も codex 自身の承認と sandbox は書き換え後のコマンドに掛かる。
        # AGENTS.md に「常に rtk を前置」と書かせる方式は `rtk test -d` のような誤用で壊れる (rtk-ai/rtk#1237)
        ".codex/hooks.json".text = builtins.toJSON {
          hooks.PreToolUse = [
            {
              matcher = "Bash";
              hooks = [
                {
                  type = "command";
                  command = "${pkgs.llm-agents.rtk}/bin/rtk hook codex";
                }
              ];
            }
          ];
        };
      }
      // lib.mapAttrs' (
        name: src: lib.nameValuePair ".agents/skills/${name}" { source = src; }
      ) config.my.skills;

      # codex には plan mode がないので ccp 相当は置いていない。--sandbox read-only は
      # 「書けない」だけで計画を出す挙動ではなく、同じ p を当てると cc 側と誤解を生む
      my.shell.abbr = {
        cx = {
          cmd = "codex";
          desc = "Codex CLI";
        };
        cxr = {
          cmd = "codex resume";
          desc = "セッション再開。引数なしはピッカー、--last で直近";
        };
        cxA = {
          cmd = "codex --approve-for-me";
          desc = "承認を auto_review に委ねる。sandbox は workspace-write 固定";
        };
      };
    };

  flake.modules.darwin.agents = share;
  flake.modules.nixos.agents = share;
}
