#!/bin/sh
# modules/truenas's seed step: the NoCloud seed ISO (volume `cidata`: user-data, meta-data) of
# USER_DATA and META_DATA, uploaded to the host at SEED_PATH by `<installer> vm truenas seed` (CTL).
# It is built in a private directory of the system's temporary directory (mktemp -d: $TMPDIR, else
# /tmp), opened on descriptor 3, and the directory removed before the upload starts: the installer,
# which this script becomes (exec), reads it as SEED=/dev/fd/3, and the system frees it when the
# installer ends, however it ends. So the one-time host key it holds stays on disk only while the ISO
# is built (under a second), and the process OpenTofu runs and stops is the installer itself.
# Needs xorriso, and /dev/fd (on Linux, /proc mounted).
set -eu
: "${USER_DATA:?USER_DATA is not set}" "${META_DATA:?META_DATA is not set}"
: "${SEED_PATH:?SEED_PATH is not set}" "${CTL:?CTL is not set}"
command -v xorriso >/dev/null || { echo "seed-upload.sh: xorriso is not on this machine (apt install xorriso)" >&2; exit 1; }
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
trap 'rm -rf -- "$work"; exit 130' INT
trap 'rm -rf -- "$work"; exit 143' TERM
trap 'rm -rf -- "$work"; exit 129' HUP
mkdir "$work/src"
printf '%s' "$USER_DATA" >"$work/src/user-data"
printf '%s' "$META_DATA" >"$work/src/meta-data"
xorriso -no_rc -report_about SORRY -outdev "$work/seed.iso" \
	-volid cidata -joliet on -rockridge on -map "$work/src" / \
	-chown_r 0 / -- -chgrp_r 0 / -- -chmod_r a=r / -- -chmod 0555 / -- >&2
exec 3<"$work/seed.iso"
# The installer reads it as /dev/fd/3, which Linux serves from /proc.
[ -r /dev/fd/3 ] || { echo "seed-upload.sh: /dev/fd/3 cannot be read on this machine (on Linux: /proc is not mounted); run OpenTofu where it is" >&2; exit 1; }
rm -rf -- "$work"
trap - EXIT INT TERM HUP
SEED=/dev/fd/3 SEED_PATH=$SEED_PATH exec "$CTL" vm truenas seed
