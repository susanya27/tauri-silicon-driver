# Tauri Silicon Driver v2.0.0-beta1 (Public Beta)

We are thrilled to announce the first universal **Public Beta** of **Tauri Silicon Driver**, bringing modern NVIDIA graphics support to macOS 15 (Sequoia) and macOS 26 (Tahoe).

Developed by **susanya29** ([@susanya29](https://github.com/susanya29)) and **GllevnP** ([@GllevnP](https://github.com/GllevnP)).

### 🌟 What's New in v2.0.0-beta1
* **Universal Multi-Architecture Support:**
  * NVIDIA Turing (`sm_75`): GTX 1650, 1660, 1660 SUPER, 1660 Ti, RTX 2060, 2070, 2080
  * NVIDIA Ampere (`sm_86` / `sm_87`): RTX 3050, 3060, 3070, 3080, 3090
  * NVIDIA Ada Lovelace (`sm_89`): RTX 4060, 4060 Ti, 4070, 4080, 4090
  * NVIDIA Blackwell (`sm_120`): RTX 5060, 5060 Ti, 5070, 5080, 5090
* **Multi-Firmware GSP Engine:** Bundles official NVIDIA GSP microcode blobs (`gsp_tu10x.bin`, `gsp_ga10x.bin`, `gsp_ad10x.bin`, `gsp_bl10x.bin`) with dynamic hardware registration.
* **Architecture-Isolated Cache:** Prevents SASS bytecode collisions by routing shader caches to `/Library/Caches/nvmtl-mesa/cache_sm*/`.
* **Dynamic VRAM Scaling:** Probes physical GPU memory to assign optimal memory headroom (256MB on 4GB cards up to 2048MB on 16GB+ cards).
* **Dynamic Display Engine:** Native EDID parsing over HDMI and DisplayPort supporting 1080p, 1440p, 4K, and high refresh rates (120Hz/144Hz/240Hz).
* **Safe OpenCore Patcher:** Automatically creates `config.plist.backup-tauri-*` and safely cleans conflicting WhateverGreen flags (`-wegnoegpu`, `nv_disable=1`, `disable-gpu`) while keeping all CPU kernel patches untouched.
* **CLI Power Tools:**
  * `tauri-smi`: Real-time GPU telemetry, temperatures, VRAM usage, and active processes.
  * `tauri-run`: Run legacy OpenGL and Vulkan games through high-performance Mesa Zink.
  * `tauri-uninstall`: Emergency one-click recovery and clean driver uninstaller.
* **macOS Update Watchdog:** Background service (`com.taurisilicon.watchdog`) automatically restores driver symlinks after minor macOS updates.

---

### 📦 Checksums (SHA-256)
```text
9c789ccbe96511cde635f80400dce8fc0c36161666aaac1a1726ab13e6bfcbd3  Tauri_Silicon_Driver.dmg
de36d1a66260a0df562e27953dbc5cb8c33adf7cb05f6e8a0b12b50ba4dc9b86  Tauri_Silicon_Driver.dmg.zip
```

### 📥 Getting Started
1. Download `Tauri_Silicon_Driver.dmg` attached below.
2. Open the image, launch `Install Tauri Silicon Driver.app`, and click **Install**.
3. Reboot your computer.
