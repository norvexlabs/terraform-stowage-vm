#!/bin/sh
# The modules' shell steps, run for real, offline: modules/truenas's seed-upload.sh (the seed ISO's
# build and upload) and modules/vsphere's seed-iso.sh (the seed ISO's build). Every case prints ok
# or FAIL; the script exits 1 on any FAIL. Needs xorriso (seed-upload.sh's) and perl.
set -u
here=$(cd "$(dirname "$0")" && pwd)
upload=$here/../modules/truenas/seed-upload.sh
build=$here/../modules/vsphere/seed-iso.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/steps.XXXXXX")
trap 'chmod -R u+w "$work"; find "$work" -depth -delete' EXIT
fails=0
ok() { echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; fails=$((fails + 1)); }
check() { if [ "$2" -eq 0 ]; then ok "$1"; else fail "$1"; fi; }

# ---------------------------------------------------------------- seed-upload.sh

# An installer that takes the seed: it copies SEED to $1 and records SEED_PATH in $1.path; $2=fail
# makes it fail after the copy.
taker() {
	printf '#!/bin/sh\n[ "$*" = "vm truenas seed" ] || exit 9\ncp "$SEED" "%s" && echo "$SEED_PATH" >"%s.path"\n%s\n' "$1" "$1" "$([ "${2:-}" = fail ] && echo 'exit 3' || echo 'exit 0')" >"$work/taker"
	chmod +x "$work/taker"
}
# The step's temporary directory: empty after it, whatever happened.
tmp=$work/tmp
mkdir -p "$tmp"
clean() { [ -z "$(find "$tmp" -mindepth 1 2>/dev/null)" ]; }

taker "$work/got.iso"
TMPDIR=$tmp USER_DATA='#cloud-config
key: secret' META_DATA='instance-id: a' SEED_PATH=/mnt/t/seed-1.iso CTL=$work/taker "$upload" 2>/dev/null &&
	[ "$(cat "$work/got.iso.path" 2>/dev/null)" = /mnt/t/seed-1.iso ] &&
	xorriso -indev "$work/got.iso" -osirrox on -extract /user-data "$work/user-data" -extract /meta-data "$work/meta-data" >/dev/null 2>&1 &&
	[ "$(cat "$work/user-data")" = '#cloud-config
key: secret' ] && [ "$(cat "$work/meta-data")" = 'instance-id: a' ] &&
	xorriso -indev "$work/got.iso" -pvd_info 2>/dev/null | grep -q "^Volume Id *: cidata$"
check "the seed ISO is a NoCloud seed (volume cidata, user-data, meta-data) uploaded to SEED_PATH" $?
clean
check "nothing of the seed stays in the temporary directory after its upload" $?

taker "$work/got2.iso" fail
TMPDIR=$tmp USER_DATA=u META_DATA=m SEED_PATH=/mnt/t/seed-2.iso CTL=$work/taker "$upload" 2>/dev/null
[ $? -eq 3 ] && clean
check "a failed upload fails the step with its status and leaves nothing of the seed" $?

(
	unset USER_DATA
	TMPDIR=$tmp META_DATA=m SEED_PATH=/x CTL=$work/taker "$upload"
) 2>/dev/null
[ $? -ne 0 ]
check "no user-data is refused" $?

# During a long upload, then stopped: the step is the installer itself (exec), so a signal, KILL
# included, stops the upload, and its ISO was off the disk before the upload started. A background
# job of a shell ignores INT from its start: perl starts the step with INT at its default, as
# OpenTofu starts it.
printf '#!/bin/sh\necho $$ >"$MARK.tmp" && mv "$MARK.tmp" "$MARK"\nexec sleep 30\n' >"$work/slow"
chmod +x "$work/slow"
for sig in INT TERM HUP KILL; do
	mark=$work/started-$sig
	TMPDIR=$tmp MARK=$mark USER_DATA=u META_DATA=m SEED_PATH=/x CTL=$work/slow \
		perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV or die' "$upload" 2>/dev/null &
	bg=$!
	i=0
	while [ ! -e "$mark" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
	clean
	check "$sig: nothing of the seed is on this machine's disk while it uploads" $?
	[ "$(cat "$mark")" = "$bg" ]
	check "$sig: the step's process is the installer's" $?
	start=$(date +%s)
	kill -"$sig" "$bg"
	wait "$bg"
	rc=$?
	took=$(($(date +%s) - start))
	sleep 0.2
	[ "$rc" -ne 0 ] && [ "$took" -lt 5 ] && clean && ! kill -0 "$(cat "$mark")" 2>/dev/null
	check "$sig during the upload: the upload stops at once, and nothing stays" $?
done

# ---------------------------------------------------------------- vsphere's seed-iso.sh

iso=$work/seeds/new/demo1-seed-1.iso
USER_DATA='#cloud-config
key: secret' META_DATA='instance-id: a' ISO=$iso "$build" 2>/dev/null &&
	xorriso -indev "$iso" -osirrox on -extract /user-data "$work/v-user-data" -extract /meta-data "$work/v-meta-data" >/dev/null 2>&1 &&
	[ "$(cat "$work/v-user-data")" = '#cloud-config
key: secret' ] && [ "$(cat "$work/v-meta-data")" = 'instance-id: a' ] &&
	xorriso -indev "$iso" -pvd_info 2>/dev/null | grep -q "^Volume Id *: cidata$"
check "vsphere: the seed ISO is a NoCloud seed (volume cidata, user-data, meta-data) written at ISO" $?
[ "$(stat -c %a "$iso")" = 600 ] && [ "$(stat -c %a "$(dirname "$iso")")" = 700 ] &&
	[ "$(find "$(dirname "$iso")" -mindepth 1)" = "$iso" ]
check "vsphere: the ISO is 0600 in a directory made 0700, and nothing else stays there" $?

USER_DATA=u2 META_DATA=m2 ISO=$iso "$build" 2>/dev/null &&
	xorriso -indev "$iso" -osirrox on -extract /user-data "$work/v-user-data2" >/dev/null 2>&1 &&
	[ "$(cat "$work/v-user-data2")" = u2 ]
check "vsphere: a build again replaces the ISO whole" $?

mkdir -p "$work/nox"
printf '#!/bin/sh\nexit 7\n' >"$work/nox/xorriso"
chmod +x "$work/nox/xorriso"
PATH=$work/nox:$PATH USER_DATA=u META_DATA=m ISO=$work/seeds/fail/s.iso "$build" 2>/dev/null
[ $? -ne 0 ] && [ ! -e "$work/seeds/fail/s.iso" ] && [ -z "$(find "$work/seeds/fail" -mindepth 1)" ]
check "vsphere: a failed build fails the step and leaves nothing" $?

(cd "$work" && USER_DATA=u META_DATA=m ISO=rel/s.iso "$build") 2>/dev/null
[ $? -ne 0 ] && [ ! -e "$work/rel" ]
check "vsphere: a relative ISO is refused" $?

(
	unset USER_DATA
	META_DATA=m ISO=$work/seeds/x.iso "$build"
) 2>/dev/null
[ $? -ne 0 ] && [ ! -e "$work/seeds/x.iso" ]
check "vsphere: no user-data is refused" $?

[ "$fails" -eq 0 ] || { echo "$fails failed" >&2; exit 1; }
echo "all passed"
