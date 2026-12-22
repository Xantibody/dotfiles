# git worktree を ~/.local/share/worktrees にまとめて切る `rat worktree` (tools/worktree) の shell 側。
# rat 本体は feature rat が PATH に載せ、Claude Code の WorktreeCreate / WorktreeRemove hook からは
# configs/agents/settings.json が `rat hook worktree-create` / `worktree-remove` を呼ぶ。
# agent の Bash は add が stdout に出す path に対してコマンドを打つので、ここは人が fish で
# cd まで済ませる関数だけを持つ。
{ config, ... }:
let
  hm = config.flake.modules.homeManager;
  share = {
    home-manager.sharedModules = [ hm.worktree ];
  };
in
{
  flake.modules.homeManager.worktree = {
    programs.fish.functions.wt = {
      description = "rat worktree。add と remove は出力された path に cd する";
      body = ''
        switch "$argv[1]"
            case add remove
                set -l dir (rat worktree $argv); or return
                cd $dir
            case '*'
                rat worktree $argv
        end
      '';
    };
  };

  flake.modules.darwin.worktree = share;
  flake.modules.nixos.worktree = share;
}
