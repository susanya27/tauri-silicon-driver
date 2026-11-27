#!/bin/bash
#
# Tauri Silicon — System Update Watchdog
# Runs quietly on boot to repair shader cache permissions and auxiliary KC if needed.
#

LOG_FILE="/var/log/tauri-silicon-watchdog.log"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S')"

# Rotate log if over 512 KB
if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE" 2>/dev/null || echo 0)" -gt 524288 ]; then
    tail -n 100 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv -f "${LOG_FILE}.tmp" "$LOG_FILE"
fi

# 1. Maintain world-writable sticky permissions across shader cache root & arch subdirs
mkdir -p /Library/Caches/nvmtl-mesa
chmod 1777 /Library/Caches/nvmtl-mesa
for d in /Library/Caches/nvmtl-mesa/cache_sm*; do
    if [ -d "$d" ]; then
        chmod -R a+rwX "$d" 2>/dev/null || true
        chmod 1777 "$d" 2>/dev/null || true
    fi
done

# 2. Check if NVRM / NVAccel kernel extensions are active via IORegistry
if ! ioreg -r -c NVRM >/dev/null 2>&1 || [ -z "$(ioreg -r -c NVRM 2>/dev/null)" ]; then
    # Only rebuild auxiliary KC if extensions were staged to /Library/Extensions
    if [ -d "/Library/Extensions/NVRM.kext" ]; then
        printf "[%s] NVRM not active. Rebuilding auxiliary KC...\n" "$TIMESTAMP" >> "$LOG_FILE"
        if command -v kmutil >/dev/null 2>&1; then
            kmutil install --volume-root / --allow-missing-kdk --update-all >> "$LOG_FILE" 2>&1 || true
        elif command -v kextcache >/dev/null 2>&1; then
            kextcache -i / >> "$LOG_FILE" 2>&1 || true
        fi
        printf "[%s] Kernel collections check finished.\n" "$TIMESTAMP" >> "$LOG_FILE"
    fi
fi

exit 0
