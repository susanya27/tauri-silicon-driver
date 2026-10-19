#!/bin/bash
#
# Tauri Silicon Driver — Universal System Installer
# Supports macOS 15.0+ (Sequoia) & macOS 26.0+ (Tahoe)
#

set -euo pipefail

# --- Color Formatting ---
if [ -t 1 ]; then
    BOLD="\033[1m"
    GREEN="\033[32m"
    CYAN="\033[36m"
    YELLOW="\033[33m"
    RED="\033[31m"
    RESET="\033[0m"
else
    BOLD=""
    GREEN=""
    CYAN=""
    YELLOW=""
    RED=""
    RESET=""
fi

log()   { printf "${CYAN}[*] %s${RESET}\n" "$*"; }
info()  { printf "${GREEN}[+] %s${RESET}\n" "$*"; }
warn()  { printf "${YELLOW}[!] %s${RESET}\n" "$*"; }
fatal() { printf "${RED}[x] %s${RESET}\n" "$*" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PAYLOAD="$SCRIPT_DIR/payload"

# If running directly from git repo rather than the DMG installer bundle, stage payload
if [ ! -d "$PAYLOAD" ]; then
    if [ -d "$SCRIPT_DIR/../kext" ]; then
        log "Running directly from cloned source tree: staging build directories..."
        mkdir -p "$PAYLOAD/GPUBundles" "$PAYLOAD/Extensions" "$PAYLOAD/Users_Shared/nvfw"
        make -C "$SCRIPT_DIR/../kext" >/dev/null 2>&1 || true
    fi
fi

# Check root permissions
if [ "$(id -u)" -ne 0 ]; then
    fatal "Superuser privileges required. Re-run with: sudo bash $0"
fi

printf "\n${BOLD}==========================================================${RESET}\n"
printf "${BOLD}         Tauri Silicon Driver — Universal Setup          ${RESET}\n"
printf "${BOLD}==========================================================${RESET}\n\n"

# 1. Install GPU Bundles
log "Installing Metal 3 and Vulkan userland graphics bundles..."
mkdir -p /Library/GPUBundles
cp -R "$PAYLOAD/GPUBundles/"* /Library/GPUBundles/
chown -R root:wheel /Library/GPUBundles
chmod -R 755 /Library/GPUBundles
info "Installed to /Library/GPUBundles"

# 2. Multi-generation GSP microcode
log "Deploying GSP microcode binaries (Turing / Ampere / Ada / Blackwell)..."
mkdir -p /Users/Shared/nvfw
cp -R "$PAYLOAD/Users_Shared/nvfw/"* /Users/Shared/nvfw/
chown -R root:wheel /Users/Shared/nvfw
chmod -R 755 /Users/Shared/nvfw
info "Firmware synchronized to /Users/Shared/nvfw"

# 3. Target Architecture & Shader Cache Directory
log "Probing GPU model and routing architecture-specific shader cache..."
GPU_MODEL=$(ioreg -r -c IOPCIDevice -l | awk -F'=' '/"model" =/ {print $2}' | tr -d '<"> ' | head -n 1)

ARCH_DIR="cache_sm75"
if echo "$GPU_MODEL" | grep -qiE "RTX 30|A100|GA10"; then
    ARCH_DIR="cache_sm86"
    info "Detected Ampere GPU (${GPU_MODEL:-NVIDIA}) -> SM_86"
elif echo "$GPU_MODEL" | grep -qiE "RTX 40|AD10"; then
    ARCH_DIR="cache_sm89"
    info "Detected Ada Lovelace GPU (${GPU_MODEL:-NVIDIA}) -> SM_89"
elif echo "$GPU_MODEL" | grep -qiE "RTX 50|GB10|Blackwell"; then
    ARCH_DIR="cache_sm120"
    info "Detected Blackwell GPU (${GPU_MODEL:-NVIDIA}) -> SM_120"
else
    ARCH_DIR="cache_sm75"
    info "Detected Turing GPU (${GPU_MODEL:-NVIDIA}) -> SM_75"
fi

CACHE_TARGET="/Library/Caches/nvmtl-mesa/$ARCH_DIR"
mkdir -p "$CACHE_TARGET"
# Set standard sticky bit (1777) so user-level games can write caches securely
chmod 1777 /Library/Caches/nvmtl-mesa
chmod -R 775 "$CACHE_TARGET" 2>/dev/null || true
info "Isolated shader cache path: $CACHE_TARGET"

# 4. Dynamic VRAM Capacity Autotuning
log "Calculating physical VRAM capacity from IORegistry..."
VRAM_MB=$(ioreg -r -c IOPCIDevice -l | awk -F'=' '/"VRAM,totalMB"/ {gsub(/[^0-9]/,"",$2); print $2}' | head -n 1)
if [ -z "$VRAM_MB" ] || [ "$VRAM_MB" -eq 0 ]; then
    VRAM_BYTES=$(ioreg -r -c IOPCIDevice -l | awk -F'=' '/"VRAM,totalsize"/ {gsub(/[^0-9]/,"",$2); print $2}' | head -n 1)
    if [ -n "$VRAM_BYTES" ] && [ "$VRAM_BYTES" -gt 0 ]; then
        VRAM_MB=$(( VRAM_BYTES / 1048576 ))
    else
        VRAM_MB=4096
    fi
fi
info "Reported physical VRAM: ${VRAM_MB} MB"

if [ "$VRAM_MB" -le 4096 ]; then
    WS_NONIMAGE=256
    HEADROOM=128
elif [ "$VRAM_MB" -le 8192 ]; then
    WS_NONIMAGE=512
    HEADROOM=256
elif [ "$VRAM_MB" -le 12288 ]; then
    WS_NONIMAGE=1024
    HEADROOM=512
else
    WS_NONIMAGE=2048
    HEADROOM=1024
fi
info "Tuned memory allocation: WS_NONIMAGE=${WS_NONIMAGE}MB, HEADROOM=${HEADROOM}MB"

CONF_PATH="/Library/GPUBundles/nvmtl/nvrm610.conf"
if [ -f "$CONF_PATH" ]; then
    sed -i '' "s/^NVMTL_VRAM_WS_NONIMAGE_MB=.*/NVMTL_VRAM_WS_NONIMAGE_MB=${WS_NONIMAGE}/" "$CONF_PATH"
    sed -i '' "s/^NVMTL_VRAM_HEADROOM_MB=.*/NVMTL_VRAM_HEADROOM_MB=${HEADROOM}/" "$CONF_PATH"
    sed -i '' "s|^MESA_SHADER_CACHE_DIR=.*|MESA_SHADER_CACHE_DIR=${CACHE_TARGET}|" "$CONF_PATH"
    sed -i '' "s/^NVMTL_NO_NVENC=.*/NVMTL_NO_NVENC=0/" "$CONF_PATH"
    sed -i '' "s/^NVMTL_NO_NVENC_HEVC=.*/NVMTL_NO_NVENC_HEVC=0/" "$CONF_PATH"
fi

# 5. Install CLI Utilities & Watchdog Daemon
log "Installing user CLI utilities to /usr/local/bin..."
mkdir -p /usr/local/bin
install -m 755 "$SCRIPT_DIR/tauri-smi" /usr/local/bin/tauri-smi
install -m 755 "$SCRIPT_DIR/tauri-run" /usr/local/bin/tauri-run
install -m 755 "$SCRIPT_DIR/tauri-uninstall" /usr/local/bin/tauri-uninstall
info "Installed tauri-smi, tauri-run, and tauri-uninstall"

# Background update watchdog
install -m 755 "$SCRIPT_DIR/tauri-watchdog.sh" /Library/GPUBundles/nvmtl/tauri-watchdog.sh
install -m 644 "$SCRIPT_DIR/com.taurisilicon.watchdog.plist" /Library/LaunchDaemons/com.taurisilicon.watchdog.plist
chown root:wheel /Library/LaunchDaemons/com.taurisilicon.watchdog.plist
launchctl load -w /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || true
info "Registered background watchdog service"

# 6. Configure OpenCore EFI & Kext Injection (Single-Injection Strategy)
log "Configuring bootloader and injecting GPU kernel extensions..."
python3 "$SCRIPT_DIR/patch_opencore.py"
OC_STATUS=$?

if [ "$OC_STATUS" -eq 0 ]; then
    info "Kernel extensions injected cleanly via OpenCore EFI (EFI/OC/Kexts)."
    info "Skipping /Library/Extensions to prevent duplicate kext injection panics."
else
    log "Staging kernel extensions into /Library/Extensions as system fallback..."
    mkdir -p /Library/Extensions
    cp -R "$PAYLOAD/Extensions/"* /Library/Extensions/
    chown -R root:wheel /Library/Extensions/NV*.kext
    chmod -R 755 /Library/Extensions/NV*.kext
    info "Installed NVRM, NVRMFB, NVAccel into /Library/Extensions"

    log "Rebuilding auxiliary kernel collections..."
    if command -v kmutil >/dev/null 2>&1; then
        kmutil install --volume-root / --allow-missing-kdk --update-all || kmutil install --volume-root / --update-all || true
    fi
    if command -v kextcache >/dev/null 2>&1; then
        kextcache -i / || true
    fi
    info "Kernel collections updated"
fi

printf "\n${GREEN}${BOLD}==========================================================${RESET}\n"
printf "${GREEN}${BOLD}✔ Tauri Silicon Driver installed successfully!           ${RESET}\n"
printf "  • Run '${CYAN}tauri-smi${RESET}' in Terminal to check GPU status & thermals\n"
printf "  • Run '${CYAN}tauri-run <app>${RESET}' to launch games via Vulkan/Zink\n"
printf "  • Run '${CYAN}tauri-uninstall${RESET}' for clean removal or rollback\n"
printf "${GREEN}${BOLD}==========================================================${RESET}\n\n"
exit 0
