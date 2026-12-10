#!/bin/sh
# modules/vsphere's power plans, read from `tofu test -verbose` (an assertion cannot tell a replace
# from an update): a power-only plan updates stowage_vm_power in place and neither updates nor
# replaces anything else of the VM's; a change of the VM while off makes stowage_vm_power again
# (replace_triggered_by), so the same apply powers off the VM vSphere's update powered on; and the
# first-boot record of each module waits for what the machine is made from, and modules/truenas's
# stop depends on every device of the VM. Runs tests/vsphere_power_plans.tftest.hcl; TOFU names
# OpenTofu, and the root is initialised (make test). Every case prints ok or FAIL; the script exits
# 1 on any FAIL.
set -u
tofu=${TOFU:-tofu}
out=$(mktemp "${TMPDIR:-/tmp}/power-plans.XXXXXX")
trap 'rm -f "$out"' EXIT
fails=0
ok() { echo "ok   $1"; }
fail() { echo "FAIL $1" >&2; fails=$((fails + 1)); }

if ! "$tofu" test -no-color -verbose -filter=tests/vsphere_power_plans.tftest.hcl >"$out" 2>&1; then
	cat "$out" >&2
	echo "FAIL tofu test -filter=tests/vsphere_power_plans.tftest.hcl" >&2
	exit 1
fi

# The verbose output of run $1: from its status line to the next run's.
plan_of() {
	awk -v r="  run \"$1\"..." 'index($0, r) == 1 { f = 1; next } f && /^  run "/ { exit } f' "$out"
}

p=$(plan_of power_only_plan)
if [ -z "$p" ]; then fail "power-only plan: its plan is printed"; fi
case $p in
*'stowage_vm_power.vm[0] will be updated in-place'*) ok "power-only plan: stowage_vm_power updated in place" ;;
*) fail "power-only plan: stowage_vm_power updated in place" ;;
esac
case $p in
*'vsphere_virtual_machine.vm[0] will be updated'*) fail "power-only plan: the VM unchanged" ;;
*) ok "power-only plan: the VM unchanged" ;;
esac
case $p in
*'will be replaced'* | *'must be replaced'*) fail "power-only plan: nothing replaced" ;;
*) ok "power-only plan: nothing replaced" ;;
esac

p=$(plan_of vm_change_while_off_plan)
if [ -z "$p" ]; then fail "VM change while off: its plan is printed"; fi
case $p in
*'stowage_vm_power.vm[0] will be replaced due to changes in replace_triggered_by'*) ok "VM change while off: stowage_vm_power made again" ;;
*) fail "VM change while off: stowage_vm_power made again" ;;
esac

# Each module's first-boot record is made after what an apply may refuse or fail on before the
# machine is made, so such an apply leaves none and its retry is a first boot still: read from the
# configuration, as a mocked apply cannot be refused after its plan. The record's block of module
# $1, its lines indented once or more.
first_boot_block() {
	awk '/^resource "terraform_data" "first_boot" \{/ { f = 1; next } f && /^}/ { exit } f' "modules/$1/main.tf"
}
# $1 the module, then each item its depends_on must hold, compared whole (trimmed), in any order,
# and nothing else.
first_boot_after() {
	m=$1
	shift
	got=$(first_boot_block "$m" | sed -n 's/^  depends_on = \[\(.*\)\]$/\1/p' | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -v '^$' | sort)
	want=$(printf '%s\n' "$@" | sort)
	if [ -n "$got" ] && [ "$got" = "$want" ]; then
		ok "$m: the first-boot record is made after $*"
	else
		fail "$m: the first-boot record is made after $* (its depends_on: $(echo $got))"
	fi
}
first_boot_after vsphere vsphere_virtual_machine.vm
first_boot_after truenas stowage_truenas_vm_stop.vm
# modules/truenas's stop depends on every device of the VM (a destroy stops the VM before any of
# them goes; TrueNAS refuses to delete a running VM's device): its depends_on, whole, against the
# module's truenas_vm_device resources.
stop_deps=$(awk '/^resource "stowage_truenas_vm_stop" "vm" \{/ { f = 1; next } f && /^}/ { exit } f' modules/truenas/main.tf |
	sed -n 's/^  depends_on *= \[\(.*\)\]$/\1/p' | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -v '^$' | sort)
devices=$(sed -n 's/^resource "truenas_vm_device" "\([^"]*\)" {$/truenas_vm_device.\1/p' modules/truenas/main.tf | sort)
if [ -n "$devices" ] && [ "$stop_deps" = "$devices" ]; then
	ok "truenas: the stop is destroyed before every device of the VM"
else
	fail "truenas: the stop's depends_on ($(echo $stop_deps)) is not every device ($(echo $devices))"
fi
# modules/truenas's power is made after the stop (so the stop's destroy comes after the power's).
if awk '/^resource "truenas_vm_power" "vm" \{/ { f = 1; next } f && /^}/ { exit } f' modules/truenas/main.tf |
	grep -qxF '  depends_on = [stowage_truenas_vm_stop.vm]'; then
	ok "truenas: the power is made after the stop"
else
	fail "truenas: the power is made after the stop"
fi
first_boot_after scaleway terraform_data.size scaleway_instance_image.disk scaleway_instance_security_group.vm scaleway_instance_ip.v4 scaleway_instance_ip.v6
# Scaleway's record waits for the seed by its precondition's reference (depends_on = [module.core]
# would cycle): that line, whole.
if first_boot_block scaleway | grep -qxF '      condition     = local.seed.id != null'; then
	ok "scaleway: the first-boot record is made after the seed"
else
	fail "scaleway: the first-boot record is made after the seed"
fi

if [ "$fails" -gt 0 ]; then
	echo "$fails failed" >&2
	exit 1
fi
echo "all passed"
