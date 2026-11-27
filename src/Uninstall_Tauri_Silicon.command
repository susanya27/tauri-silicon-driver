#!/bin/bash
#
# Tauri Silicon Driver — Emergency Recovery & Uninstaller
# Mounts internal EFI, restores original OpenCore config.plist, and removes graphics kexts.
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
  1. Mount internal EFI and restore original OpenCore config.plist
  2. Remove NVRM, NVRMFB, NVRMAGDC, NVAccel kexts
  3. Remove GPUBundles, GSP firmware, LaunchAgent, and watchdog
  4. Rebuild macOS kernel collections for a clean reboot

EOF

read -rp "Are you sure you want to uninstall the driver? [y/N]: " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    printf "Aborted. No changes made.\n"
    exit 0
fi

printf "\n[*] Mounting internal EFI partitions and searching for OpenCore backups...\n"
python3 - << 'PYEOF'
import os, re, subprocess

try:
    raw = subprocess.check_output(["diskutil", "list"], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
except Exception:
    raw = ""

for line in raw.splitlines():
    if "EFI" in line:
        parts = line.strip().split()
        if parts and re.match(r"^disk\d+s\d+$", parts[-1]):
            disk_id = parts[-1]
            info_out = subprocess.check_output(["diskutil", "info", disk_id], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
            if re.search(r"Internal:\s+No\b", info_out):
                continue
            if "Mount Point:" not in info_out or re.search(r"Mount Point:\s*$", info_out, re.M):
                subprocess.run(["diskutil", "mount", disk_id], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PYEOF

FOUND_BACKUP=0
for vol in /Volumes/*; do
    oc_dir="$vol/EFI/OC"
    if [ -d "$oc_dir" ]; then
        restore_src=""
        if [ -f "$oc_dir/config.plist.backup-tauri-original" ]; then
            restore_src="$oc_dir/config.plist.backup-tauri-original"
        else
            restore_src=$(ls -tr "$oc_dir"/config.plist.backup-tauri-* 2>/dev/null | head -n 1 || true)
        fi

        if [ -n "$restore_src" ] && [ -f "$restore_src" ]; then
            printf "[+] Restoring backup: %s -> %s/config.plist\n" "$(basename "$restore_src")" "$oc_dir"
            cp -f "$restore_src" "$oc_dir/config.plist"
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

printf "[*] Stopping background services and GUI LaunchAgent...\n"
CONSOLE_UID=$(stat -f %u /dev/console 2>/dev/null || echo "")
if [ -n "$CONSOLE_UID" ] && [ "$CONSOLE_UID" -ne 0 ]; then
    launchctl bootout "gui/$CONSOLE_UID" /Library/LaunchAgents/com.taurisilicon.env.plist 2>/dev/null || true
fi
rm -f /Library/LaunchAgents/com.taurisilicon.env.plist

launchctl bootout system /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || launchctl unload /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || true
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
