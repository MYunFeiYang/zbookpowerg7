#!/bin/sh
#
# timer-coalesce.sh - sysctl-only awake-idle power tuning (no reboot needed).
#
# Source: HP-Envy-X360-13bf0xxx-EFI/scripts/macos/hp-power-tuning.sh and
# local measurement in docs/deepidle-power-audit-2026-11-12.md:1662
# (3.01 W -> 2.33 W awake idle on this ZBook Power G7; does not change
#  sleep floor or PC3->PC10 behaviour).
#
# Real-time threads and hardware interrupts (audio, display) are NOT
# coalesced. Every value is a standard kern.timer_coalesce_* sysctl and
# reverts on reboot unless the LaunchDaemon is installed.

set -u

for t in kt fp ts tier0; do
    sysctl -w "kern.timer_coalesce_${t}_scale=1" "kern.timer_coalesce_${t}_ns_max=10000000"
done
sysctl -w kern.timer_coalesce_tier1_ns_max=20000000

exit 0
