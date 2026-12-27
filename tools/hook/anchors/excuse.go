package anchors

import (
	"path/filepath"
	"regexp"
	"strings"
	"unicode"
)

// proseExt lists the files whose lines are prose: there an inability and
// its reason are the subject, not a comment on code.
var proseExt = map[string]bool{
	".md": true, ".mdx": true, ".markdown": true, ".txt": true,
	".rst": true, ".adoc": true, ".org": true,
}

var (
	// commentRe finds where a comment starts: a leader that opens the line,
	// or `//` or `#` after code and a space (the second group).
	commentRe = regexp.MustCompile(`^\s*(?://|#|--|;|%|/\*|\*|<!--)|\s(//|#)\s`)

	// An inability counts only with a reason in the same sentence: alone it
	// also describes behaviour ("returns an error when the file is missing").
	cannotRe   = regexp.MustCompile(`(?i)\b(can'?t|cannot|can not|couldn'?t|could not|unable to|not possible|impossible|no way to|not supported|unsupported|not available|won'?t work|(does|do|did|is|are|was)(n't| not) (yet )?(support|work|allow|expose|provide|exist|available)\w*|(has|have|there is|there are) no)\b`)
	reasonRe   = regexp.MustCompile(`(?i)\b(because|since|due to|therefore|hence|thus|instead|which is why|that is why|as a result)\b|, so\b|\bso (we|i|it|this|the)\b`)
	sentenceRe = regexp.MustCompile(`[.!?;]\s+`)

	// excuseRe holds the phrases that excuse the implementation on their
	// own: a limit the code goes around, or work put off. The lowercase word
	// for a crude fix is matched apart from the tracked anchor in capitals.
	excuseRe = regexp.MustCompile(`(?i:\b(work(s|ed|ing)?[- ]?around|unfortunately|for now|for the time being|temporarily|stopgap|limitation|ideally|kludge|simplified|for simplicity|for brevity|(as|just) a placeholder|placeholder (implementation|for now|until)|not (yet )?implemented|unimplemented|proper implementation|real implementation|in a real \w+|in production,? (this|you|we|it)|should be replaced|quick and dirty)\b)|\b[Hh]ack(y|ish)?\b`)

	// jaRe is the same in Japanese. A negative before ので / から is a
	// reason. Before ため it is one only for a potential or a state
	// (できない, 読めない, 揃っていない, 〜がない): 置かないため is a purpose.
	jaRe = regexp.MustCompile(`(ない|ません)[、。]?(その|この)?(ので|から|以上)` +
		`|(でき|[えけげせてねべめれ]|てい|[がはも])(ない|ません)(。その|。この)?ため([^にの]|$)` +
		`|(不可能|非対応|未対応)(な|の)?(ので|ため|から)` +
		`|回避策|暫定|仕方なく|仕方がない|やむを得|とりあえず|ひとまず|いったん|仮実装|仮置き|簡易|手抜き|未実装|本来は|本当は|後で(直|対応|実装)|ハードコード|ベタ書き`)
)

// excuses returns the comments an edit adds to file that excuse the
// implementation, as one line of each: either a reason why something is out
// of reach, or work put off. Consecutive added comment lines are one
// comment, and the reason may sit on the line after the inability.
func excuses(file string, p pair) []string {
	if proseExt[strings.ToLower(filepath.Ext(file))] {
		return nil
	}
	old := map[string]bool{}
	for l := range strings.SplitSeq(p.old, "\n") {
		old[l] = true
	}
	var found, lines, texts []string
	flush := func() {
		if isExcuse(strings.Join(texts, " ")) {
			found = append(found, telling(lines, texts))
		}
		lines, texts = nil, nil
	}
	for l := range strings.SplitSeq(p.new, "\n") {
		text := comment(l)
		if old[l] || text == "" {
			flush()
			continue
		}
		lines = append(lines, strings.TrimLeftFunc(l, unicode.IsSpace))
		texts = append(texts, text)
	}
	flush()
	return found
}

// comment returns the text of the comment on line, "" when it has none. A
// leader after code with an odd number of unescaped double quotes before it
// is inside a string.
func comment(line string) string {
	loc := commentRe.FindStringSubmatchIndex(line)
	if loc == nil {
		return ""
	}
	if after := loc[2] >= 0; after {
		code := line[:loc[0]]
		if (strings.Count(code, `"`)-strings.Count(code, `\"`))%2 == 1 {
			return ""
		}
	}
	return strings.TrimSpace(line[loc[1]:])
}

func isExcuse(text string) bool {
	if excuseRe.MatchString(text) || jaRe.MatchString(text) {
		return true
	}
	for _, s := range sentenceRe.Split(text, -1) {
		if cannotRe.MatchString(s) && reasonRe.MatchString(s) {
			return true
		}
	}
	return false
}

// telling returns the line of a comment that shows the excuse: the first
// whose text holds one of the phrases, or the comment's first line when a
// phrase is split across two.
func telling(lines, texts []string) string {
	for i, text := range texts {
		if excuseRe.MatchString(text) || jaRe.MatchString(text) || cannotRe.MatchString(text) {
			return lines[i]
		}
	}
	return lines[0]
}
