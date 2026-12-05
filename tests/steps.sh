#!/bin/sh
# The modules' shell steps, run for real, offline: modules/truenas's stop.sh (the destroy's stop)
# and seed-upload.sh (the seed ISO's build and upload), and modules/vsphere's seed-iso.sh (the
# seed ISO's build). The OS stop.sh runs on is played by a fake
# `uname` first in PATH, and another machine's build by an installer that exits 126, as one that
# cannot execute does. Every case prints ok or FAIL; the
# script exits 1 on any FAIL. Needs xorriso (seed-upload.sh's) and perl.
set -u
here=$(cd "$(dirname "$0")" && pwd)
stop=$here/../modules/truenas/stop.sh
upload=$here/../modules/truenas/seed-upload.sh
build=$here/../modules/vsphere/seed-iso.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/steps.XXXXXX")
trap 'chmod -R u+w "$work"; find "$work" -depth -delete' EXIT
fails=0
ok() { echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; fails=$((fails + 1)); }
check() { if [ "$2" -eq 0 ]; then ok "$1"; else fail "$1"; fi; }

# ---------------------------------------------------------------- stop.sh

# A machine of kernel $1: a fake uname first in PATH (stop.sh reads `uname -s` for the cache).
machine() {
	mkdir -p "$work/bin-$1"
	printf '#!/bin/sh\ncase $1 in -s) echo %s ;; *) exit 1 ;; esac\n' "$1" >"$work/bin-$1/uname"
	chmod +x "$work/bin-$1/uname"
	echo "$work/bin-$1:$PATH"
}

# An installer at $1 that records its call (the step and the VM) in $2 and exits ${3:-0}.
installer() {
	mkdir -p "$(dirname "$1")"
	printf '#!/bin/sh\necho "$*|$VM_ID" >"%s"\nexit %s\n' "$2" "${3:-0}" >"$1"
	chmod +x "$1"
}

home=$work/home
c=$home/.cache/terraform-provider-stowage/installers
run_stop() { # kernel, VM id, digest; XDG_CACHE_HOME unset
	(
		unset XDG_CACHE_HOME
		PATH=$(machine "$1") HOME=$home VM_ID=$2 CTL=installer:$3/ex-stow "$stop"
	)
}

installer "$c/dg1/linux-amd64/ex-stow" "$work/called1"
run_stop Linux 1 dg1 2>/dev/null && [ "$(cat "$work/called1" 2>/dev/null)" = "vm truenas stop|1" ]
check "Linux: the installer is found in ~/.cache/…/<digest>/linux-*/ and stops the VM" $?

installer "$home/Library/Caches/terraform-provider-stowage/installers/dg2/darwin-arm64/ex-stow" "$work/called2"
PATH=$(machine Darwin) HOME=$home XDG_CACHE_HOME=$work/xdg VM_ID=2 CTL=installer:dg2/ex-stow "$stop" 2>/dev/null &&
	[ "$(cat "$work/called2" 2>/dev/null)" = "vm truenas stop|2" ]
check "macOS: the installer is found in ~/Library/Caches/…/darwin-*/, XDG_CACHE_HOME aside" $?

installer "$work/xdg/terraform-provider-stowage/installers/dg3/linux-arm64/ex-stow" "$work/called3"
PATH=$(machine Linux) HOME=$home XDG_CACHE_HOME=$work/xdg VM_ID=3 CTL=installer:dg3/ex-stow "$stop" 2>/dev/null &&
	[ "$(cat "$work/called3" 2>/dev/null)" = "vm truenas stop|3" ]
check "Linux: XDG_CACHE_HOME is the cache when it is set" $?

# Another machine's build exits 126 (it cannot execute here): the next is tried.
installer "$c/dg4/linux-amd64/ex-stow" "$work/called4-foreign" 126
installer "$c/dg4/linux-arm64/ex-stow" "$work/called4"
run_stop Linux 4 dg4 2>/dev/null && [ "$(cat "$work/called4" 2>/dev/null)" = "vm truenas stop|4" ]
check "a build that cannot execute here (126) gives way to the next, which stops the VM" $?

installer "$c/dg5/linux-amd64/ex-stow" "$work/called5" 5
installer "$c/dg5/linux-arm64/ex-stow" "$work/called5-next"
run_stop Linux 5 dg5 2>/dev/null
[ $? -eq 5 ] && [ -e "$work/called5" ] && [ ! -e "$work/called5-next" ]
check "a build that runs and fails decides the step with its status: no other is tried" $?

installer "$c/dg6/linux-amd64/ex-stow" "$work/called6a" 126
installer "$c/dg6/linux-arm64/ex-stow" "$work/called6b" 127
msg=$(run_stop Linux 6 dg6 2>&1)
[ $? -ne 0 ] && printf '%s' "$msg" | grep -q "tried: linux-amd64/ex-stow linux-arm64/ex-stow" &&
	printf '%s' "$msg" | grep -q "tofu apply -refresh-only" && printf '%s' "$msg" | grep -q "noexec" &&
	printf '%s' "$msg" | grep -q "TRUENAS_VM_STOPPED=6"
check "no build runs here: refused, naming each tried, the refresh, noexec and TRUENAS_VM_STOPPED" $?

installer "$c/dg7/linux-amd64/ex-stow" "$work/called7"
chmod -x "$c/dg7/linux-amd64/ex-stow"
msg=$(run_stop Linux 7 dg7 2>&1)
[ $? -ne 0 ] && [ ! -e "$work/called7" ] && printf '%s' "$msg" | grep -q "permissions" && printf '%s' "$msg" | grep -q "TRUENAS_VM_STOPPED=7"
check "a build without its execute permission: refused, naming permissions" $?

msg=$(run_stop Linux 8 missing 2>&1)
[ $? -ne 0 ] && printf '%s' "$msg" | grep -q "is not under" && printf '%s' "$msg" | grep -q "tofu apply -refresh-only" && printf '%s' "$msg" | grep -q "TRUENAS_VM_STOPPED=8"
check "a missing installer: refused, naming the refresh and TRUENAS_VM_STOPPED for this VM" $?

msg=$(PATH=$(machine Linux) HOME=$home XDG_CACHE_HOME=relative/cache VM_ID=9 CTL=installer:dg1/ex-stow "$stop" 2>&1)
[ $? -ne 0 ] && printf '%s' "$msg" | grep -q "XDG_CACHE_HOME (relative/cache) is not an absolute path" && ! printf '%s' "$msg" | grep -q "refresh-only"
check "a relative XDG_CACHE_HOME is refused, naming it rather than the refresh" $?

msg=$( (
	unset XDG_CACHE_HOME HOME
	PATH=$(machine Linux) VM_ID=10 CTL=installer:dg1/ex-stow "$stop"
) 2>&1)
[ $? -ne 0 ] && printf '%s' "$msg" | grep -q "Neither XDG_CACHE_HOME nor HOME is set" && printf '%s' "$msg" | grep -q "TRUENAS_VM_STOPPED=10"
check "HOME and XDG_CACHE_HOME unset: refused, naming them, never a shell error" $?

msg=$(PATH=$(machine FreeBSD) HOME=$home VM_ID=11 CTL=installer:dg1/ex-stow "$stop" 2>&1)
[ $? -ne 0 ] && printf '%s' "$msg" | grep -q "Linux and macOS alone" && printf '%s' "$msg" | grep -q "TRUENAS_VM_STOPPED=11"
check "another OS is refused, naming TRUENAS_VM_STOPPED" $?

installer "$work/elsewhere/ex-stow" "$work/called12"
msg=$(HOME=$home VM_ID=12 CTL=$work/elsewhere/ex-stow "$stop" 2>&1)
[ $? -ne 0 ] && [ ! -e "$work/called12" ] && printf '%s' "$msg" | grep -q "is not installer:<digest>/<short>-stow" && printf '%s' "$msg" | grep -q "TRUENAS_VM_STOPPED=12"
check "an installer recorded as a path is refused, never run, naming TRUENAS_VM_STOPPED" $?

run_stop Linux 14 missing 2>/dev/null
[ $? -ne 0 ]
check "without TRUENAS_VM_STOPPED, a missing installer fails the step" $?
(
	unset XDG_CACHE_HOME
	PATH=$(machine Linux) HOME=$home TRUENAS_VM_STOPPED=15 VM_ID=15 CTL=installer:missing/ex-stow "$stop"
) 2>/dev/null
check "TRUENAS_VM_STOPPED naming this VM skips the step" $?
(
	unset XDG_CACHE_HOME
	PATH=$(machine Linux) HOME=$home TRUENAS_VM_STOPPED=99 VM_ID=16 CTL=installer:missing/ex-stow "$stop"
) 2>/dev/null
[ $? -ne 0 ]
check "TRUENAS_VM_STOPPED naming another VM skips nothing" $?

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
