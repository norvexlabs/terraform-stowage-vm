#!/bin/sh
# modules/vsphere's seed step: the NoCloud seed ISO (volume `cidata`: user-data, meta-data) of
# USER_DATA and META_DATA, written at ISO (an absolute path), 0600, its directory made 0700 if
# missing, for vsphere_file to upload. It is built in a private directory beside ISO (mktemp -d)
# and moved into place whole, so ISO is never a partial file; the private directory is removed
# however the step ends. The one-time host key it holds stays on disk until the module's
# terraform_data.seed_uploaded removes ISO after the upload. Needs xorriso.
set -eu
: "${USER_DATA:?USER_DATA is not set}" "${META_DATA:?META_DATA is not set}" "${ISO:?ISO is not set}"
case $ISO in
/*) ;;
*) echo "seed-iso.sh: ISO ($ISO) is not an absolute path" >&2; exit 1 ;;
esac
command -v xorriso >/dev/null || { echo "seed-iso.sh: xorriso is not on this machine (apt install xorriso)" >&2; exit 1; }
umask 077
dir=$(dirname -- "$ISO")
mkdir -p -- "$dir"
work=$(mktemp -d "$dir/.seed.XXXXXX")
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
mv -f -- "$work/seed.iso" "$ISO"
