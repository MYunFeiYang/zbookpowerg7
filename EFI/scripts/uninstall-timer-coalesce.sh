#!/bin/bash
#
# 卸载 timer coalescing 调优，并恢复 macOS 默认 sysctl 值（无需重启）

set -euo pipefail

DEST_SH="/Library/Scripts/timer-coalesce.sh"
DEST_PLIST="/Library/LaunchDaemons/com.thinkway.timer-coalesce.plist"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Re-running with sudo..."
  exec sudo bash "$0" "$@"
fi

launchctl bootout system "$DEST_PLIST" 2>/dev/null || true
launchctl unload "$DEST_PLIST" 2>/dev/null || true
rm -f "$DEST_PLIST" "$DEST_SH"

for t in kt fp ts tier0; do
    sysctl -w "kern.timer_coalesce_${t}_scale=3" "kern.timer_coalesce_${t}_ns_max=1000000"
done
sysctl -w kern.timer_coalesce_tier1_ns_max=5000000

echo "==> Uninstalled; sysctls restored to observed macOS defaults."
