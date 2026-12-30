#!/bin/sh
# Each cloud module hands the core every input they share: read from the configuration, as a test of
# a nested module reads the core's outputs alone, which show neither an input left out of the call
# nor an attribute left out of an object's type (OpenTofu drops it silently). Every case prints ok or
# FAIL; the script exits 1 on any FAIL.
set -u
fails=0
ok() { echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; fails=$((fails + 1)); }

names() { sed -n 's/^variable "\([^"]*\)" {$/\1/p' "$1"; }
# The type of variable $2 in file $1, its lines.
type_of() {
	awk -v v="variable \"$2\" {" '$0 == v { f = 1; next } f && /^}/ { exit } f && /^  type/ { t = 1 } t { print } t && /^  (type.*[^{]|}\)+)$/ { exit }' "$1" |
		sed 's/  */ /g'
}

core=$(names variables.tf)
[ -n "$core" ] || fail "the core's inputs are read"
for m in modules/*/; do
	m=${m%/}
	call=$(awk '/^module "core" \{/ { f = 1; next } f && /^}/ { exit } f' "$m/main.tf")
	missing='' types='' n=0
	for v in $(names "$m/variables.tf"); do
		echo "$core" | grep -qxF "$v" || continue
		[ "$v" != network ] || continue # vSphere's is a port group's name, not the core's addressing
		n=$((n + 1))
		case $v in
		# Given as the module works them out: the host's name defaulted, the address without its
		# prefix, the power with the first boot's.
		hostname | address | power) echo "$call" | grep -q "^  $v *= local\." || missing="$missing $v" ;;
		*) echo "$call" | grep -Eq "^  $v *= .*var\.$v([^a-z0-9_]|\$)" || missing="$missing $v" ;;
		esac
		[ "$(type_of "$m/variables.tf" "$v")" = "$(type_of variables.tf "$v")" ] || types="$types $v"
	done
	# What the core takes and the module neither gives nor offers. Scaleway takes one NIC by DHCP, in
	# UTC: the core's defaults of these three (README).
	for v in $core; do
		case $m/$v in modules/scaleway/network | modules/scaleway/interfaces | modules/scaleway/timezone) continue ;; esac
		names "$m/variables.tf" | grep -qxF "$v" || echo "$call" | grep -Eq "^  $v *= " || missing="$missing $v"
	done
	if [ "$n" -gt 0 ] && [ -z "$missing" ]; then ok "$m: the core is given its $n inputs"; else fail "$m: not given to the core:$missing"; fi
	if [ -z "$types" ]; then ok "$m: each has the core's type"; else fail "$m: not of the core's type:$types"; fi
done

if [ "$fails" -gt 0 ]; then
	echo "$fails failed" >&2
	exit 1
fi
echo "all passed"
