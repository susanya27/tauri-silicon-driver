# Tauri Silicon Driver (Public Beta)

[![macOS](https://img.shields.io/badge/macOS-15_Sequoia_%7C_26_Tahoe-black?logo=apple)](https://apple.com)
[![Graphics](https://img.shields.io/badge/API-Metal_3_%7C_Vulkan_1.3-orange)](https://developer.apple.com/metal/)
[![Architecture](https://img.shields.io/badge/Architecture-Turing_%7C_Ampere_%7C_Ada_%7C_Blackwell-green)](https://nvidia.com)
[![Status](https://img.shields.io/badge/Release-v2.0.0--beta1-blue)](https://github.com)
[![License](https://img.shields.io/badge/License-MIT-lightgrey.svg)](LICENSE)

**Tauri Silicon Driver** brings modern NVIDIA GPU hardware acceleration back to macOS 15 (Sequoia) and macOS 26 (Tahoe). By integrating the NVIDIA GSP firmware engine, native macOS kernel extensions, Mesa NVK (Vulkan 1.3), and a Metal 3 translation runtime, this driver delivers 2D WindowServer acceleration, 3D gaming, and compute support for NVIDIA GPUs ranging from the GTX 16xx series up to the RTX 50xx series.

---

## 🚀 Key Features

* **Universal Chip Auto-Detection:** Dynamically probes `NV_PMC_BOOT_0` to select firmware and configure shader targets without hardcoded machine defaults.
* **Full GPU Generation Support:**
  * **Turing (SM_75):** GTX 1650, 1660, 1660 SUPER, 1660 Ti, RTX 2060, 2070, 2080.
  * **Ampere (SM_86 / SM_87):** RTX 3050, 3060, 3070, 3080, 3090.
  * **Ada Lovelace (SM_89):** RTX 4060, 4060 Ti, 4070, 4080, 4090.
  * **Blackwell (SM_120):** RTX 5060, 5060 Ti, 5070, 5080, 5090.
* **Dynamic EDID Display Pipeline:** Resolves full monitor resolutions (1080p, 1440p 2K, 4K) and high refresh rates (120Hz, 144Hz, 240Hz) dynamically over DisplayPort and HDMI.
* **Automated VRAM Pool Allocation:** Measures physical GPU VRAM via IOKit and automatically scales working buffers (256MB to 2048MB) to prevent out-of-memory crashes on 4GB cards while maximizing performance on 16GB+ cards.
* **Isolated Architecture Caches:** Compiles and organizes shader caches into generation-specific directories (`cache_sm75/`, `cache_sm86/`, `cache_sm89/`, `cache_sm120/`) to prevent SASS instruction corruption.
* **Non-Destructive OpenCore Patcher:**
  * Automatically creates timestamped backups of `config.plist`.
  * Removes conflicting WhateverGreen flags (`-wegnoegpu`, `nv_disable=1`, `disable-gpu`).
  * Injects required boot-args and SIP relaxation (`0x0A43`) while leaving all CPU patches (Intel, AMD Vanilla) 100% intact.
* **System Update Watchdog:** Background daemon (`com.taurisilicon.watchdog`) restores driver symlinks and rebuilds kernel collections silently after minor macOS updates.
* **CLI Power Tools Included:**
  * `tauri-smi`: Real-time terminal GPU monitoring dashboard (clocks, VRAM, temperature, processes).
  * `tauri-run <app>`: Forces legacy OpenGL applications and games to run via high-performance Mesa Zink on Vulkan.
  * `tauri-uninstall`: One-click emergency rollback script that restores original OpenCore settings and clears extensions.

---

## 🛠 System Requirements

1. **Operating System:** macOS 15.0 - 15.8.x (Sequoia) or macOS 26.0+ (Tahoe).
2. **Bootloader:** OpenCore 0.9.0+ or newer.
3. **Hardware:** x86_64 Mac or Hackintosh (Intel Coffee Lake/Comet Lake/Alder Lake or AMD Ryzen 3000/5000/7000/9000).
4. **SIP Configuration:** `csr-active-config` set to `0x0A43` (`<430a0000>`) with AMFI relaxed (`amfi=0x80 amfi_get_out_of_my_way=0x1`).

---

## 📦 Installation Guide

### Option 1: 1-Click GUI Installer (Recommended)
1. Download **`Tauri_Silicon_Driver.dmg`** from [Releases](https://github.com).
2. Double-click the DMG to mount it.
3. Double-click **`Install Tauri Silicon Driver.app`** and click **Установить** (Install).
4. Enter your administrator password when prompted.
5. Once completed, reboot your system.

### Option 2: Terminal / Automated Install
```bash
# Mount the disk image
hdiutil attach Tauri_Silicon_Driver.dmg

# Run the installer with administrator privileges
sudo bash "/Volumes/Tauri Silicon Driver/Install Tauri Silicon Driver.app/Contents/Resources/install.sh"

# Reboot
sudo reboot
```

---

## 📊 Included Command-Line Tools

### 1. `tauri-smi` (GPU Status & Process Inspector)
Provides a live terminal dashboard of your graphics card:
```bash
tauri-smi         # One-shot status view
tauri-smi -l 1    # Live auto-refreshing monitor (1 sec loop)
tauri-smi -q      # Key-value query for menu bar widgets
```

```text
+-----------------------------------------------------------------------------+
| Tauri Silicon Driver SMI v2.0.0                      macOS 15.8.1           |
| GPU Mode: Metal 3 / Vulkan NVK                       Arch: Turing (SM_75)    |
|-------------------------------+----------------------+----------------------|
| GPU  Name        Persistence-M| Bus-Id        Disp.A | Volatile Uncorr. ECC |
| Fan  Temp  Perf          Pwr:Usage/Cap|         Memory-Usage | GPU-Util  Compute M. |
|                               |                      |               MIG M. |
|===============================+======================+======================|
|   0  NVIDIA GeForce GTX 166..  On  | 00000000:01:00.0  On |                  N/A |
| 36%   39C    P0             28W / 125W |   197MiB /  6144MiB |     7%      Default  |
|                               |                      |                  N/A |
+-------------------------------+----------------------+----------------------+
```

### 2. `tauri-run` (Mesa Zink OpenGL / Vulkan Wrapper)
Runs any OpenGL game or application directly through Vulkan 1.3:
```bash
tauri-run ./game_executable
```

### 3. `tauri-uninstall` (Emergency Revert / Clean Removal)
If you ever experience a black screen or want to remove the driver cleanly:
```bash
sudo tauri-uninstall
```
*(Also accessible via `Uninstall_Tauri_Silicon.command` in the DMG or macOS Recovery Terminal).*

---

## ⚠️ Troubleshooting & FAQ

<details>
<summary><b>Q: I get a black screen after the Apple boot logo!</b></summary>
Boot with the OpenCore flag <code>-x</code> (Safe Mode) or <code>nv_disable=1</code>, open Terminal, and run:

```bash
sudo tauri-uninstall
```
This restores your previous <code>config.plist</code> from backup and purges all kernel extensions.
</details>

<details>
<summary><b>Q: My GPU is not recognized by the installer.</b></summary>
Ensure that your OpenCore configuration does not contain <code>-wegnoegpu</code> in <code>boot-args</code> or <code>disable-gpu</code> in <code>DeviceProperties</code>. The installer automatically cleans these, but if WhateverGreen is injected manually, verify that your discrete GPU is not disabled in ACPI (SSDT-dGPU-Off).
</details>

---

## 📄 License
This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
All NVIDIA firmware binaries remain property of NVIDIA Corporation.
