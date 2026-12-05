#!/bin/sh
# modules/truenas's stop step, run at the VM's destroy before its devices go (TrueNAS refuses to
# delete a running VM's device): `<installer> vm truenas stop` for VM_ID. The state holds this
# script itself, which the destroy runs. CTL is the installer as the state records it:
# `installer:<digest>/<short>-stow`, found in this user's cache as the stowage provider lays it out
# (Go's user cache directory — $XDG_CACHE_HOME or ~/.cache on Linux, ~/Library/Caches on macOS —
# then terraform-provider-stowage/installers/<digest>/<GOOS>-<GOARCH>/), so every operator's state
# holds the same value. Each build there is tried in turn: one that cannot
# execute on this machine (exit 126 or 127: another machine's, a noexec mount) gives way to the
# next; the first that runs decides the step, its failure included.
# TRUENAS_VM_STOPPED=<VM_ID> skips the step: the operator stopped that VM on TrueNAS.
set -eu
: "${VM_ID:?VM_ID is not set}" "${CTL:?CTL is not set}"
hint="or stop VM $VM_ID on TrueNAS yourself and destroy with TRUENAS_VM_STOPPED=$VM_ID"
if [ "${TRUENAS_VM_STOPPED:-}" = "$VM_ID" ]; then
	echo "VM $VM_ID: stopped on TrueNAS by the operator (TRUENAS_VM_STOPPED); the stop step is skipped." >&2
	exit 0
fi
case $CTL in
installer:*/*)
	id=${CTL#installer:}
	digest=${id%%/*} short=${id#*/}
	# Go's os.UserCacheDir: no cache without an absolute XDG_CACHE_HOME or HOME, and then the
	# provider kept no installer, which no refresh fetches again.
	case $(uname -s) in
	Linux)
		os=linux
		if [ -n "${XDG_CACHE_HOME:-}" ]; then
			case $XDG_CACHE_HOME in
			/*) cache=$XDG_CACHE_HOME ;;
			*) echo "XDG_CACHE_HOME ($XDG_CACHE_HOME) is not an absolute path: give the one OpenTofu ran with, then destroy again; $hint." >&2; exit 1 ;;
			esac
		elif [ -n "${HOME:-}" ]; then
			cache=$HOME/.cache
		else
			echo "Neither XDG_CACHE_HOME nor HOME is set: give the ones OpenTofu ran with, then destroy again; $hint." >&2
			exit 1
		fi
		;;
	Darwin)
		os=darwin
		[ -n "${HOME:-}" ] || { echo "HOME is not set: give the one OpenTofu ran with, then destroy again; $hint." >&2; exit 1; }
		cache=$HOME/Library/Caches
		;;
	*) echo "The stop step finds the release's installer on Linux and macOS alone, not on $(uname -s): $hint." >&2; exit 1 ;;
	esac
	dir=$cache/terraform-provider-stowage/installers/$digest
	tried=
	for p in "$dir/$os"-*/"$short"; do
		[ -f "$p" ] || continue
		rc=0
		"$p" vm truenas stop || rc=$?
		case $rc in
		126 | 127) tried="$tried ${p#"$dir"/}" ;;
		*) exit "$rc" ;;
		esac
	done
	if [ -z "$tried" ]; then
		echo "The release's installer is not under $dir on this machine: run 'tofu apply -refresh-only' (the seed's refresh fetches it again into this user's cache), then destroy again; $hint." >&2
	else
		echo "No build of the release's installer under $dir runs on this machine (tried:$tried): it may be another machine's (refresh here: 'tofu apply -refresh-only' fetches this machine's build), or the cache's mount forbids running programs (noexec) or its files their execution (permissions); fix that, then destroy again; $hint." >&2
	fi
	exit 1
	;;
esac
echo "CTL ($CTL) is not installer:<digest>/<short>-stow, as modules/truenas records it: $hint." >&2
exit 1
