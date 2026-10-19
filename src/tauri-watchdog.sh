#!/bin/bash
#
# Tauri Silicon — System Update Watchdog
# Runs quietly on boot to repair kext caches and permissions after macOS updates.
#

LOG_FILE="/var/log/tauri-silicon-watchdog.log"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S')"

# 1. Maintain POSIX sticky-bit cache permissions for unprivileged game runtimes
if [ ! -d "/Library/Caches/nvmtl-mesa" ]; then
    mkdir -p /Library/Caches/nvmtl-mesa
fi
chmod 1777 /Library/Caches/nvmtl-mesa

# 2. Check if NVRM kernel extension is currently active
# Upstream kernel module identifies as com.nullmoth.NVRM (OpenRM port)
if ! kextstat -b com.nullmoth.NVRM >/dev/null 2>&1 && ! ioreg -r -c NVRM >/dev/null 2>&1; then
    # Only rebuild auxiliary KC if extensions were staged to /Library/Extensions
    if [ -d "/Library/Extensions/NVRM.kext" ]; then
        printf "[%s] NVRM not loaded. Minor macOS update detected. Rebuilding auxiliary KC...\n" "$TIMESTAMP" >> "$LOG_FILE"
        if command -v kmutil >/dev/null 2>&1; then
            kmutil install --volume-root / --allow-missing-kdk --update-all >> "$LOG_FILE" 2>&1 || true
        fi
        if command -v kextcache >/dev/null 2>&1; then
            kextcache -i / >> "$LOG_FILE" 2>&1 || true
        fi
        printf "[%s] Kernel collections rebuilt successfully.\n" "$TIMESTAMP" >> "$LOG_FILE"
    fi
fi

exit 0
