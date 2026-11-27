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

# Check root permissions
if [ "$(id -u)" -ne 0 ]; then
    fatal "Superuser privileges required. Re-run with: sudo bash $0"
fi

# Build from source if Makefile exists and payload directory is absent
if [ ! -d "$PAYLOAD" ]; then
    if [ -f "$SCRIPT_DIR/../kext/Makefile" ]; then
        log "Building kernel extensions and GPU bundles from ../kext..."
        mkdir -p "$PAYLOAD/GPUBundles" "$PAYLOAD/Extensions" "$PAYLOAD/Users_Shared/nvfw"
        make -C "$SCRIPT_DIR/../kext"
    else
        fatal "Binary payload directory not found ($PAYLOAD).
    This Git repository contains installer scripts and OpenCore tooling only.
    Download Tauri_Silicon_Driver.dmg from Releases or place GPUBundles/, Extensions/, and Users_Shared/nvfw/ under src/payload/."
    fi
fi

# Verify payload has actual contents before modifying system directories
if [ ! -d "$PAYLOAD/GPUBundles" ] || [ -z "$(ls -A "$PAYLOAD/GPUBundles" 2>/dev/null)" ]; then
    fatal "Payload GPUBundles directory is missing or empty: $PAYLOAD/GPUBundles"
fi

printf "\n${BOLD}==========================================================${RESET}\n"
printf "${BOLD}         Tauri Silicon Driver — Universal Setup          ${RESET}\n"
printf "${BOLD}==========================================================${RESET}\n\n"

# 1. Install GPU Bundles
log "Installing Metal 3 and Vulkan userland graphics bundles..."
mkdir -p /Library/GPUBundles /Library/GPUBundles/nvmtl
cp -R "$PAYLOAD/GPUBundles/"* /Library/GPUBundles/
chown -R root:wheel /Library/GPUBundles
chmod -R 755 /Library/GPUBundles
info "Installed to /Library/GPUBundles"

# 2. Multi-generation GSP microcode
if [ -d "$PAYLOAD/Users_Shared/nvfw" ] && [ -n "$(ls -A "$PAYLOAD/Users_Shared/nvfw" 2>/dev/null)" ]; then
    log "Deploying GSP microcode binaries (Turing / Ampere / Ada / Blackwell)..."
    mkdir -p /Users/Shared/nvfw
    cp -R "$PAYLOAD/Users_Shared/nvfw/"* /Users/Shared/nvfw/
    chown -R root:wheel /Users/Shared/nvfw
    chmod -R 755 /Users/Shared/nvfw
    info "Firmware synchronized to /Users/Shared/nvfw"
else
    warn "No GSP firmware files found in $PAYLOAD/Users_Shared/nvfw; skipping firmware sync."
fi

# 3. Probe NVIDIA PCI device accurately (strictly vendor-id 0x10de, never matching iGPU/audio)
log "Probing NVIDIA GPU model and physical VRAM via IORegistry..."
GPU_INFO=$(python3 - << 'PYEOF'
import re, subprocess

try:
    raw = subprocess.check_output(["ioreg", "-r", "-c", "IOPCIDevice", "-l"], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
except Exception:
    raw = ""

# Split IORegistry into device blocks and find NVIDIA (vendor-id <de100000> or 0x10de)
blocks = re.split(r'\+-o\s+', raw)
nv_block = ""
for b in blocks:
    if re.search(r'"vendor-id"\s*=\s*(?:<de100000>|0x10de\b)', b, re.IGNORECASE):
        # Prefer VGA/3D display controller class (0300/0302) over HDA audio on same card
        if re.search(r'"class-code"\s*=\s*<00000300|<00020300', b, re.IGNORECASE):
            nv_block = b
            break
        if not nv_block:
            nv_block = b

model = "NVIDIA GPU"
m_model = re.search(r'"model"\s*=\s*<"([^"]+)">', nv_block)
if not m_model:
    m_model = re.search(r'"IOName"\s*=\s*"([^"]+)"', nv_block)
if m_model:
    model = m_model.group(1).strip()

vram_mb = 0
m_mb = re.search(r'"VRAM,totalMB"\s*=\s*(\d+)', nv_block)
if m_mb:
    vram_mb = int(m_mb.group(1))
else:
    m_bytes = re.search(r'"VRAM,totalsize"\s*=\s*<([0-9a-fA-F]+)>', nv_block)
    if m_bytes:
        raw_bytes = bytes.fromhex(m_bytes.group(1))
        vram_mb = int.from_bytes(raw_bytes, "little") // 1048576
    else:
        m_int = re.search(r'"VRAM,totalsize"\s*=\s*(\d+)', nv_block)
        if m_int:
            vram_mb = int(m_int.group(1)) // 1048576

if vram_mb <= 0:
    vram_mb = 4096

print(f"{model}\n{vram_mb}")
PYEOF
)

GPU_MODEL="$(printf '%s\n' "$GPU_INFO" | sed -n '1p')"
VRAM_MB="$(printf '%s\n' "$GPU_INFO" | sed -n '2p')"
VRAM_MB="${VRAM_MB:-4096}"

ARCH_DIR="cache_sm75"
if echo "$GPU_MODEL" | grep -qiE "RTX ?30|A100|GA10"; then
    ARCH_DIR="cache_sm86"
    info "Detected Ampere GPU (${GPU_MODEL}) -> SM_86"
elif echo "$GPU_MODEL" | grep -qiE "RTX ?40|AD10"; then
    ARCH_DIR="cache_sm89"
    info "Detected Ada Lovelace GPU (${GPU_MODEL}) -> SM_89"
elif echo "$GPU_MODEL" | grep -qiE "RTX ?50|GB10|GB20|Blackwell"; then
    ARCH_DIR="cache_sm120"
    info "Detected Blackwell GPU (${GPU_MODEL}) -> SM_120"
else
    ARCH_DIR="cache_sm75"
    info "Detected Turing GPU (${GPU_MODEL}) -> SM_75"
fi

CACHE_TARGET="/Library/Caches/nvmtl-mesa/$ARCH_DIR"
mkdir -p "$CACHE_TARGET"
# Sticky bit 1777 on both parent and arch cache directory so games/CrossOver can always write caches
chmod -R a+rwX "$CACHE_TARGET" 2>/dev/null || true
chmod 1777 /Library/Caches/nvmtl-mesa "$CACHE_TARGET"
info "Isolated shader cache path: $CACHE_TARGET"

# 4. Dynamic VRAM Capacity Autotuning & Full High-Performance nvrm610.conf Upsert
info "Reported physical VRAM: ${VRAM_MB} MB"

if [ "$VRAM_MB" -le 4096 ]; then
    WS_NONIMAGE=256
    HEADROOM=128
    SHARED_BUDGET=512
elif [ "$VRAM_MB" -le 8192 ]; then
    WS_NONIMAGE=512
    HEADROOM=256
    SHARED_BUDGET=1024
elif [ "$VRAM_MB" -le 12288 ]; then
    WS_NONIMAGE=1024
    HEADROOM=512
    SHARED_BUDGET=2048
else
    WS_NONIMAGE=2048
    HEADROOM=1024
    SHARED_BUDGET=4096
fi
info "Tuned memory allocation: WS_NONIMAGE=${WS_NONIMAGE}MB, HEADROOM=${HEADROOM}MB, SHARED_BUDGET=${SHARED_BUDGET}MB"

CONF_PATH="/Library/GPUBundles/nvmtl/nvrm610.conf"
python3 - "$CONF_PATH" "$WS_NONIMAGE" "$HEADROOM" "$SHARED_BUDGET" "$CACHE_TARGET" << 'PYEOF'
import os, sys

conf_path, ws_nonimg, headroom, shared_budget, cache_dir = sys.argv[1:6]

desired = {
    "NVMTL_VRAM_WS_NONIMAGE_MB": ws_nonimg,
    "NVMTL_VRAM_HEADROOM_MB": headroom,
    "NVMTL_SHARED_VRAM_BUDGET_MB": shared_budget,
    "NVMTL_RES2_WS": "1",
    "NVMTL_GSUB_HOSTPTR_LIFT": "1",
    "NVMTL_NAK_ARR_SCRATCH": "0",
    "NVMTL_SHARED_POOL_VRAM": "1",
    "NVMTL_SHARED_VRAM": "1",
    "NVMTL_ASYNC_COMMIT": "1",
    "NVMTL_ASYNC_TEX_UPLOAD": "1",
    "NVMTL_DESC_BATCH": "1",
    "NVMTL_DONTCARE_CLEARS": "1",
    "NVMTL_NVK_MESSAGES": "0",
    "NVMTL_NO_NVENC": "0",
    "NVMTL_NO_NVENC_HEVC": "0",
    "NVRM_ASYNC": "1",
    "NVK_HOST_IMPORT": "1",
    "NVK_L2_TAIL": "1",
    "MESA_SHADER_CACHE_DIR": cache_dir,
    "MESA_SHADER_CACHE_MAX_SIZE": "4G",
}

lines = []
if os.path.isfile(conf_path):
    with open(conf_path, "r", encoding="utf-8", errors="ignore") as f:
        lines = f.read().splitlines()
else:
    lines = ["# Tauri Silicon High-Performance Configuration"]

seen = set()
out = []
for line in lines:
    stripped = line.strip()
    if stripped and not stripped.startswith("#") and "=" in stripped:
        k = stripped.split("=", 1)[0].strip()
        if k in desired:
            out.append(f"{k}={desired[k]}")
            seen.add(k)
            continue
    out.append(line)

for k, v in desired.items():
    if k not in seen:
        out.append(f"{k}={v}")

os.makedirs(os.path.dirname(conf_path), exist_ok=True)
with open(conf_path, "w", encoding="utf-8") as f:
    f.write("\n".join(out) + "\n")
PYEOF
chmod 644 "$CONF_PATH"
info "Applied full async/zero-copy/VRAM tuning profile to $CONF_PATH"

# 5. Install CLI Utilities, GUI LaunchAgent & Watchdog Daemon
log "Installing user CLI utilities to /usr/local/bin..."
mkdir -p /usr/local/bin
install -m 755 "$SCRIPT_DIR/tauri-smi" /usr/local/bin/tauri-smi
install -m 755 "$SCRIPT_DIR/tauri-run" /usr/local/bin/tauri-run
install -m 755 "$SCRIPT_DIR/tauri-uninstall" /usr/local/bin/tauri-uninstall
info "Installed tauri-smi, tauri-run, and tauri-uninstall"

# Global GUI environment propagation (so Steam/CrossOver/Finder apps inherit NVK/NVRM/Mesa flags)
install -m 755 "$SCRIPT_DIR/tauri-env.sh" /Library/GPUBundles/nvmtl/tauri-env.sh
mkdir -p /Library/LaunchAgents
install -m 644 "$SCRIPT_DIR/com.taurisilicon.env.plist" /Library/LaunchAgents/com.taurisilicon.env.plist
chown root:wheel /Library/LaunchAgents/com.taurisilicon.env.plist

CONSOLE_UID=$(stat -f %u /dev/console 2>/dev/null || echo "")
if [ -n "$CONSOLE_UID" ] && [ "$CONSOLE_UID" -ne 0 ]; then
    launchctl bootout "gui/$CONSOLE_UID" /Library/LaunchAgents/com.taurisilicon.env.plist 2>/dev/null || true
    launchctl bootstrap "gui/$CONSOLE_UID" /Library/LaunchAgents/com.taurisilicon.env.plist 2>/dev/null || true
fi
bash /Library/GPUBundles/nvmtl/tauri-env.sh || true
info "Registered GUI LaunchAgent (com.taurisilicon.env)"

# Background update watchdog
install -m 755 "$SCRIPT_DIR/tauri-watchdog.sh" /Library/GPUBundles/nvmtl/tauri-watchdog.sh
install -m 644 "$SCRIPT_DIR/com.taurisilicon.watchdog.plist" /Library/LaunchDaemons/com.taurisilicon.watchdog.plist
chown root:wheel /Library/LaunchDaemons/com.taurisilicon.watchdog.plist
launchctl bootout system /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || launchctl unload -w /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || true
launchctl bootstrap system /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || launchctl load -w /Library/LaunchDaemons/com.taurisilicon.watchdog.plist 2>/dev/null || true
info "Registered background watchdog service"

# 6. Configure OpenCore EFI & Kext Injection (Single-Injection Strategy)
log "Configuring bootloader and injecting GPU kernel extensions..."
if python3 "$SCRIPT_DIR/patch_opencore.py"; then
    info "Kernel extensions injected cleanly via OpenCore EFI (EFI/OC/Kexts)."
    info "Skipping /Library/Extensions to prevent duplicate kext injection panics."
else
    if [ -d "$PAYLOAD/Extensions" ] && [ -n "$(ls -A "$PAYLOAD/Extensions" 2>/dev/null)" ]; then
        log "Staging kernel extensions into /Library/Extensions as system fallback..."
        mkdir -p /Library/Extensions
        cp -R "$PAYLOAD/Extensions/"* /Library/Extensions/
        chown -R root:wheel /Library/Extensions/NV*.kext
        chmod -R 755 /Library/Extensions/NV*.kext
        info "Installed NVIDIA kernel extensions into /Library/Extensions"

        log "Rebuilding auxiliary kernel collections..."
        if command -v kmutil >/dev/null 2>&1; then
            kmutil install --volume-root / --allow-missing-kdk --update-all || kmutil install --volume-root / --update-all || true
        fi
        if command -v kextcache >/dev/null 2>&1; then
            kextcache -i / || true
        fi
        info "Kernel collections updated"
    else
        warn "OpenCore EFI was not patched and $PAYLOAD/Extensions is empty; no kexts were installed."
    fi
fi

printf "\n${GREEN}${BOLD}==========================================================${RESET}\n"
printf "${GREEN}${BOLD}✔ Tauri Silicon Driver installed successfully!           ${RESET}\n"
printf "  • Reboot your Mac so OpenCore loads the updated kexts and NVRAM flags\n"
printf "  • Run '${CYAN}tauri-smi${RESET}' in Terminal to check GPU status & VRAM\n"
printf "  • Run '${CYAN}tauri-run <app>${RESET}' to launch OpenGL/legacy apps via Zink\n"
printf "  • Run '${CYAN}tauri-uninstall${RESET}' for clean removal or rollback\n"
printf "${GREEN}${BOLD}==========================================================${RESET}\n\n"
exit 0
