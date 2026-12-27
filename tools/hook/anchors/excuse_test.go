package anchors

import (
	"testing"

	"github.com/google/go-cmp/cmp"
)

func TestExcuses(t *testing.T) {
	one := func(line string) []string { return []string{line} }
	for _, tc := range []struct {
		name string
		file string
		old  string
		new  string
		want []string
	}{
		{"an edit that adds only code", "a.go", "", "x := 1\n", nil},
		{"a comment that says what cannot be done and why", "a.go", "",
			"// We can't use the typed client here because the SDK does not export it\nx := 1\n",
			one("// We can't use the typed client here because the SDK does not export it")},

		{"the reason on the next line of the same comment", "a.go", "",
			"// The typed client cannot be used here\n// because the SDK does not export it\nx := 1\n",
			one("// The typed client cannot be used here")},
		{"two comments apart are two reports", "a.go", "",
			"// Workaround for the missing webhook\nx := poll()\n\n// Unfortunately the API has no batch call\ny := one()\n",
			[]string{"// Workaround for the missing webhook", "// Unfortunately the API has no batch call"}},
		{"a comment after code on the same line", "a.go", "",
			"x := poll() // the API has no webhook, so we poll\n",
			one("x := poll() // the API has no webhook, so we poll")},
		{"a shell comment in Japanese with a negative and a reason", "a.nix", "",
			"  # my.skills は perSystem からは読めないので、input の skill dir を直接並べる\n",
			one("# my.skills は perSystem からは読めないので、input の skill dir を直接並べる")},
		{"a line of a block comment", "a.ts", "",
			"/**\n * Simplified implementation: only the first page is read.\n */\n",
			one("* Simplified implementation: only the first page is read.")},
		{"a Lua comment that puts the work off", "a.lua", "",
			"-- not implemented yet, returns the default\n",
			one("-- not implemented yet, returns the default")},
		{"a Japanese comment that puts the work off", "a.go", "",
			"// とりあえず固定値を返す\n",
			one("// とりあえず固定値を返す")},
		{"a note that gives a reason is reported like any comment", "a.go", "",
			"// " + noteTag + ": the SDK cannot stream, so the body is read whole\n",
			one("// " + noteTag + ": the SDK cannot stream, so the body is read whole")},

		{"an inability without a reason describes behaviour", "a.go", "",
			"// readAll returns an error when the file cannot be read\n", nil},
		{"a state in Japanese with a reason", "a.nix", "",
			"# NixOS には素の Unix ツールが揃っていないため system 側にも置く\n",
			one("# NixOS には素の Unix ツールが揃っていないため system 側にも置く")},
		{"a Japanese inability whose consequence is the next sentence", "a.nix", "",
			"# root でも chmod できない。そのため GC が最初の 1 件で止まる\n",
			one("# root でも chmod できない。そのため GC が最初の 1 件で止まる")},

		{"an inability and a reason in different sentences", "a.go", "",
			"// The list has no order. Callers sort it, so the output is stable.\n", nil},
		{"a purpose in Japanese is not a reason", "a.go", "",
			"// 名前が衝突しないために prefix を付ける\n", nil},
		{"a purpose that ends the sentence", "a.nix", "",
			"# マージ後の push で組み直さないため。\n", nil},
		{"a purpose before a comma", "a.nix", "",
			"# 識別子を平文で置かないため、別のファイルから読む\n", nil},
		{"clauses apart by a semicolon", "a.go", "",
			"// the map has no order; callers sort the keys, so the output is stable\n", nil},
		{"a hash inside a string is not a comment", "a.go", "",
			"fmt.Fprintf(&b, \"  # %s\\n\", hack)\n", nil},
		{"a hash after an escaped quote inside a string", "a.go", "",
			"s := \"a \\\" # hacky\"\n", nil},
		{"a string that is not a comment", "a.go", "",
			"return fmt.Errorf(\"cannot open %s because it is locked\", name)\n", nil},
		{"a comment that was already there", "a.go",
			"// Workaround for the missing webhook\nx := poll()\n",
			"// Workaround for the missing webhook\nx := pollTwice()\n", nil},
		{"a tracked workaround names no excuse of its own", "a.go", "",
			"// " + hack + "\n", nil},
		{"prose is not code", "docs/notes.md", "",
			"# Why we cannot do this, because of the SDK\n", nil},
	} {
		t.Run(tc.name, func(t *testing.T) {
			got := excuses(tc.file, pair{tc.old, tc.new})
			if diff := cmp.Diff(tc.want, got); diff != "" {
				t.Errorf("excuses (-want +got):\n%s", diff)
			}
		})
	}
}
