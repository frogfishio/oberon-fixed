#!/bin/sh
# readme.sh PROGRAM SOURCE N: the Nth whole program in README.md is SOURCE, and the next block of text after it is what PROGRAM prints. What
# PROGRAM says on standard error does not count.
work=$(mktemp -d) || exit 1
awk -v want="$3" -v dir="$work" '
  /^```/ { inside = !inside; first = inside; code = $0 == "```oberon"; out = ""; if (inside && $0 == "```text" && n == want && !done++) out = dir "/text"; next }
  first { first = 0; if (code && $0 == "MODULE Main;" && ++n == want) out = dir "/source" }
  inside && out { print > out }' README.md
"$1" >"$work/printed" && [ -s "$work/source" ] && [ -s "$work/text" ] && diff "$work/source" "$2" && diff "$work/text" "$work/printed"
status=$?
rm -f "$work/source" "$work/text" "$work/printed"; rmdir "$work"
exit $status
