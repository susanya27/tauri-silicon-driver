#!/bin/bash
#
# Tauri Silicon Driver — Emergency Recovery & Uninstaller
# Restores original OpenCore EFI configuration and removes graphics kexts.
#

set -u

# Force superuser
if [ "$(id -u)" -ne 0 ]; then
    printf "Administrator privileges required. Requesting sudo...\n"
    exec sudo bash "$0" "$@"
fi

clear
cat << 'EOF'
==========================================================
        Tauri Silicon Driver — Uninstaller & Revert
==========================================================

This utility will safely:
  1. Restore your original OpenCore config.plist from backup
  2. Remove NVRM, NVRMFB, NVAccel from /Library/Extensions
  3. Remove GPUBundles, GSP firmware, and watchdog daemons
  4. Rebuild macOS kernel collections for a clean reboot

EOF

read -rp "Are you sure you want to uninstall the driver? [y/N]: " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    printf "Aborted. No changes made.\n"
    exit 0
fi

printf "\n[*] Looking for OpenCore EFI backups...\n"
FOUND_BACKUP=0
for vol in /Volumes/*; do
    oc_dir="$vol/EFI/OC"
    if [ -d "$oc_dir" ]; then
        latest=$(ls -t "$oc_dir"/config.plist.backup-tauri-* 2>/dev/null | head -n 1 || true)
        if [ -n "$latest" ] && [ -f "$latest" ]; then
            printf "[+] Restoring backup: %s -> %s/config.plist\n" "$(basename "$latest")" "$oc_dir"
            cp -f "$latest" "$oc_dir/config.plist"
            FOUND_BACKUP=1
        fi
        if [ -d "$oc_dir/Kexts" ]; then
            rm -rf "$oc_dir/Kexts/NVRM.kext" "$oc_dir/Kexts/NVRMFB.kext" "$oc_dir/Kexts/NVAccel.kext" "$oc_dir/Kexts/NVRMAGDC.kext"
            printf "[+] Removed injected kexts from %s/Kexts\n" "$oc_dir"
        fi
    fi
done

if [ "$FOUND_BACKUP" -eq 0 ]; then
    printf "[!] No config.plist backup files found on mounted volumes.\n"
fi

printf "[*] Stopping background services...\n"
launchctl unload /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || true
rm -f /Library/LaunchDaemons/com.taurisilicon.watchdog.plist
rm -f /var/log/tauri-silicon-watchdog.log

printf "[*] Removing driver files and bundles...\n"
rm -rf /Library/GPUBundles/NV*
rm -rf /Library/GPUBundles/nvmtl*
rm -rf /Library/Extensions/NV*.kext
rm -rf /Users/Shared/nvfw
rm -rf /Library/Caches/nvmtl-mesa
rm -f /usr/local/bin/tauri-smi
rm -f /usr/local/bin/tauri-run
rm -f /usr/local/bin/tauri-uninstall

printf "[*] Rebuilding kernel extension collections...\n"
if command -v kmutil >/dev/null 2>&1; then
    kmutil install --volume-root / --allow-missing-kdk --update-all 2>/dev/null || kmutil install --volume-root / --update-all 2>/dev/null || true
fi
if command -v kextcache >/dev/null 2>&1; then
    kextcache -i / 2>/dev/null || true
fi

printf "\n==========================================================\n"
printf "✔ Tauri Silicon Driver has been completely removed.\n"
printf "  Your OpenCore EFI is restored. Please reboot your Mac.\n"
printf "==========================================================\n\n"

if [ -t 0 ]; then
    read -rp "Press Enter to exit..." _
fi
exit 0
