#!/bin/bash
#
# 安装 timer coalescing 清醒 idle 调优（LaunchDaemon，立即生效，无需重启/睡眠）
# 卸载：./uninstall-timer-coalesce.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_SH="${SCRIPT_DIR}/timer-coalesce.sh"
SRC_PLIST="${SCRIPT_DIR}/com.thinkway.timer-coalesce.plist"
DEST_SH="/Library/Scripts/timer-coalesce.sh"
DEST_PLIST="/Library/LaunchDaemons/com.thinkway.timer-coalesce.plist"
LABEL="com.thinkway.timer-coalesce"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Re-running with sudo..."
  exec sudo bash "$0" "$@"
fi

echo "==> Installing ${DEST_SH}"
mkdir -p /Library/Scripts
install -m 755 "$SRC_SH" "$DEST_SH"
chown root:wheel "$DEST_SH"

echo "==> Installing ${DEST_PLIST}"
install -m 644 "$SRC_PLIST" "$DEST_PLIST"
chown root:wheel "$DEST_PLIST"

launchctl bootout system "$DEST_PLIST" 2>/dev/null || true
launchctl unload "$DEST_PLIST" 2>/dev/null || true
if launchctl bootstrap system "$DEST_PLIST" 2>/dev/null; then
  echo "    loaded via launchctl bootstrap"
elif launchctl load -w "$DEST_PLIST" 2>/dev/null; then
  echo "    loaded via launchctl load"
else
  echo "Failed to load LaunchDaemon." >&2
  exit 1
fi

echo "==> Applied sysctls:"
sysctl kern.timer_coalesce_kt_scale kern.timer_coalesce_kt_ns_max \
       kern.timer_coalesce_fp_scale kern.timer_coalesce_fp_ns_max \
       kern.timer_coalesce_ts_scale kern.timer_coalesce_ts_ns_max \
       kern.timer_coalesce_tier0_scale kern.timer_coalesce_tier0_ns_max \
       kern.timer_coalesce_tier1_ns_max
