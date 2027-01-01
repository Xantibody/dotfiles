// rat gathers the agent hooks and helper commands of this repository into
// one binary, one subcommand per tool.
package main

import (
	"os"

	"github.com/Xantibody/dotfiles/tools/checklist"
	"github.com/Xantibody/dotfiles/tools/countdown"
	"github.com/Xantibody/dotfiles/tools/hook"
	"github.com/Xantibody/dotfiles/tools/hook/anchors"
	"github.com/Xantibody/dotfiles/tools/hook/deny"
	"github.com/Xantibody/dotfiles/tools/hook/ghguard"
	"github.com/Xantibody/dotfiles/tools/hook/lintbody"
	"github.com/Xantibody/dotfiles/tools/hotspots"
	"github.com/Xantibody/dotfiles/tools/internal/cli"
	"github.com/Xantibody/dotfiles/tools/shot"
	"github.com/Xantibody/dotfiles/tools/skill"
	"github.com/Xantibody/dotfiles/tools/skill/validate"
	"github.com/Xantibody/dotfiles/tools/verifygate"
	"github.com/Xantibody/dotfiles/tools/version"
	"github.com/Xantibody/dotfiles/tools/worktree"
)

// buildVersion is set by the nix build with -ldflags "-X main.buildVersion=...".
var buildVersion = "dev"

func main() {
	root := cli.Root(
		version.Command(buildVersion),
		hook.Command(deny.Command(), ghguard.Command(), anchors.Command(), lintbody.Command(),
			worktree.CreateHook(), worktree.RemoveHook()),
		verifygate.Command(),
		worktree.Command(),
		skill.Command(validate.Command()),
		shot.Command(),
		checklist.Command(),
		hotspots.Command(),
		countdown.Command(),
	)
	os.Exit(cli.Main(root, os.Args[1:], os.Stdin, os.Stdout, os.Stderr))
}
