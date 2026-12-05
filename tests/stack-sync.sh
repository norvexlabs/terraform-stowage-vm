#!/bin/sh
# The parts this repository shares with Stowage, compared byte for byte with a Stowage checkout
# (STOWAGE_DIR, default ../stowage): README.md's stack block (between <!-- stack:begin and
# <!-- stack:end -->) and docs/img/stack.svg. Prints PASS, or each difference and the copy that
# fixes it.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
# STOWAGE_DIR as given, relative to where the script was run; the default beside this repository.
stowage=${STOWAGE_DIR:-$here/../stowage}
case $stowage in /*) ;; *) stowage=$(pwd)/$stowage ;; esac
cd "$here"
if [ ! -f "$stowage/README.md" ] || [ ! -f "$stowage/docs/img/stack.svg" ]; then
	echo "stack-sync: $stowage is not a Stowage checkout: set STOWAGE_DIR to one" >&2
	exit 1
fi
stowage=$(cd "$stowage" && pwd)
fail=0
block() { sed -n '/^<!-- stack:begin/,/^<!-- stack:end -->$/p' "$1"; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
block README.md >"$tmp/ours"
block "$stowage/README.md" >"$tmp/theirs"
if [ ! -s "$tmp/theirs" ]; then
	echo "stack-sync: $stowage/README.md has no stack block" >&2
	fail=1
elif ! cmp -s "$tmp/ours" "$tmp/theirs"; then
	echo "stack-sync: README.md's stack block differs from $stowage/README.md's: copy that block here" >&2
	diff -u "$tmp/theirs" "$tmp/ours" >&2 || true
	fail=1
fi
if ! cmp -s docs/img/stack.svg "$stowage/docs/img/stack.svg"; then
	echo "stack-sync: docs/img/stack.svg differs from $stowage/docs/img/stack.svg (or is missing): cp '$stowage/docs/img/stack.svg' '$here/docs/img/stack.svg'" >&2
	fail=1
fi
[ "$fail" = 0 ] || exit 1
echo PASS
