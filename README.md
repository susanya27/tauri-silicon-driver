# Tauri Silicon Driver

[![macOS](https://img.shields.io/badge/macOS-15_Sequoia_%7C_26_Tahoe-black?logo=apple)](https://apple.com)
[![Graphics](https://img.shields.io/badge/API-Metal_3_%7C_Vulkan_1.3_%7C_DirectX_11%2F12-orange)](https://developer.apple.com/metal/)
[![Architecture](https://img.shields.io/badge/Architecture-Turing_%7C_Ampere_%7C_Ada_%7C_Blackwell-green)](https://nvidia.com)
[![Authors](https://img.shields.io/badge/Authors-susanya27_%7C_GllevnP-blueviolet)](https://github.com/susanya27/tauri-silicon-driver)
[![Release](https://img.shields.io/badge/Beta-v2.0.0--beta1-blue)](https://github.com/susanya27/tauri-silicon-driver/releases)
[![License](https://img.shields.io/badge/License-MIT-lightgrey.svg)](LICENSE)

**Tauri Silicon Driver** brings modern NVIDIA GPU hardware acceleration back to macOS 15 (Sequoia) and macOS 26 (Tahoe). By integrating the NVIDIA GSP firmware engine, native macOS kernel extensions, Mesa NVK (Vulkan 1.3), and a Metal 3 translation runtime, this driver delivers 2D WindowServer acceleration, 3D gaming, and compute support for NVIDIA GPUs ranging from the GTX 16xx series up to the RTX 50xx series.

Developed by **susanya27** and **GllevnP**.

> [!NOTE]
> **Project Provenance & Upstream Attribution:**  
> Tauri Silicon Driver is a community packaging, distribution, and automation stack built on top of the **NullMoth Systems** graphics driver foundation and NVIDIA's open kernel modules. Our contributions provide universal 1-click DMG packaging, automated OpenCore bootloader configuration with safety backups, dynamic multi-architecture detection (`sm_75` to `sm_120`), and simplified deployment. Upstream kernel extensions are licensed under PolyForm Noncommercial 1.0.0 by NullMoth Systems (see [LICENSE](LICENSE)).

---

## 🎮 Universal Gaming: How All Games Run on Tauri Silicon

> ### ⚡ Architecture Summary:
> * **100% Native 1-Click Launching:** **ALL games launch directly from Steam, CrossOver, Whisky, Heroic, Launchpad, or Finder.** You do **NOT** need to use Terminal, write commands, or use custom wrappers to play games.
> * **Direct Hardware Execution:** Shaders are compiled ahead-of-time directly into native NVIDIA **SASS machine code** by the hardware-level NAK compiler. There is no software CPU emulation layer.
> * **Complete Graphics API Coverage:** Native **Metal 3**, **Vulkan 1.3**, **DirectX 11 & 12** (via CrossOver / Whisky / D3DMetal / DXVK), and **OpenGL 4.6** (via Mesa Zink) are hardware-accelerated globally at the macOS system level (`/Library/GPUBundles`).

---

### 🕹 Gaming Ecosystem & Compatibility Matrix

All titles across all launchers run out-of-the-box with zero configuration:

| Gaming Platform / Category | Examples | How It Launches | Graphics API Used | Acceleration Status |
| :--- | :--- | :---: | :---: | :---: |
| **Native macOS Metal 3 Titles** | *Death Stranding*, *Resident Evil Village*, *Lies of P*, *No Man's Sky* | Click in Steam / Applications | Native Metal 3 (`NVMTLDriver`) | Hardware Accelerated |
| **Windows AAA Games (CrossOver / Whisky / GPTK)** | *Cyberpunk 2077*, *Elden Ring*, *Witcher 3*, *Baldur's Gate 3* | Click "Play" in Steam (Windows) | D3D11/D3D12 ➔ Metal 3 / Vulkan | Hardware Accelerated |
| **Native macOS Steam Titles** | *Dying Light*, *Metro 2033 Redux*, *Tomb Raider*, *Subnautica* | Click "Play" in Steam (macOS) | Metal / Vulkan / OpenGL | Hardware Accelerated |
| **Sandbox & Modded Games** | *Minecraft (Vanilla, Sodium, Iris, VulkanMod)* | Double-click launcher icon | OpenGL 4.6 (Zink) / Vulkan | Hardware Accelerated |
| **Pro 3D & Emulation** | *Blender*, *RPCS3*, *Ryujinx*, *Unreal Engine 5* | Standard App Launch | Vulkan 1.3 / Metal 3 Compute | Compute & Graphics Accelerated |

---

### 📊 Real-World Performance & Testing Note

> [!NOTE]
> Because actual gaming performance varies widely based on individual system hardware (CPU model, PCIe generation/lanes, RAM speed, and game graphics settings), **we deliberately do not publish synthetic or simulated benchmark numbers**. 
> 
> Real-world community benchmarks, telemetry data, and test logs are welcomed on [GitHub Discussions](https://github.com/susanya27/tauri-silicon-driver/discussions) and issue reports.

---

### 🛠 Why There Is Zero Game Lag (The Technical Architecture)

Unlike old compatibility layers that emulated graphics calls in CPU software, **Tauri Silicon Driver operates directly on the GPU hardware**:

1. **Ahead-of-Time SASS Code Generation:** The driver does not interpret shaders at runtime. When a game compiles shaders, the NAK compiler queries the exact silicon architecture (`sm_75`, `sm_86`, `sm_89`, `sm_120`) and produces bare-metal NVIDIA SASS binary code executed directly on the GPU's streaming multiprocessors (SM).
2. **Zero-Copy IOSurface Compositing:** Frames rendered by Vulkan or Metal 3 are blitted into macOS WindowServer via shared memory `IOSurface` descriptors without unnecessary CPU round-trips.
3. **Dynamic Monitor Refresh Rates:** Framebuffer queries your monitor's EDID via DDC/I2C over DisplayPort and HDMI, automatically unlocking 120Hz, 144Hz, and 240Hz refresh rates with zero tearing.
4. **Dynamic VRAM Pool Scaling:** The driver probes physical VRAM capacity upon boot and assigns optimized buffer pools (256MB for 4GB cards up to 2048MB for 16GB+ cards), eliminating Out-Of-Memory stutters.

---

## 🚀 Supported Hardware Generations

* **NVIDIA Turing (SM_75):** GTX 1650, 1660, 1660 SUPER, 1660 Ti, RTX 2060, 2070, 2080.
* **NVIDIA Ampere (SM_86 / SM_87):** RTX 3050, 3060, 3070, 3080, 3090.
* **NVIDIA Ada Lovelace (SM_89):** RTX 4060, 4060 Ti, 4070, 4080, 4090.
* **NVIDIA Blackwell (SM_120):** RTX 5060, 5060 Ti, 5070, 5080, 5090.

---

## 🛠 System Requirements

1. **Operating System:** macOS 15.0 - 15.8.x (Sequoia) or macOS 26.0+ (Tahoe).
2. **Bootloader:** OpenCore 0.9.0+ or newer.
3. **Hardware:** x86_64 Mac or Hackintosh (Intel Coffee Lake/Comet Lake/Alder Lake or AMD Ryzen 3000/5000/7000/9000).
4. **SIP Configuration:** `csr-active-config` set to `0x0A43` (`<430a0000>`) with AMFI relaxed (`amfi=0x80 amfi_get_out_of_my_way=0x1`).

---

## 📦 Installation Guide

### 1-Click GUI Installer:
1. Download **`Tauri_Silicon_Driver.dmg`** from [Releases](https://github.com/susanya27/tauri-silicon-driver/releases).
2. Double-click the DMG to mount it.
3. Double-click **`Install Tauri Silicon Driver.app`** and click **Install**.
4. Enter your administrator password when prompted.
5. Once completed, reboot your system.

After rebooting, hardware acceleration is completely active across the entire operating system. All games and applications launch normally via Finder, Steam, or Launchpad.

### Upstream Kernel Core & Source Build:
The underlying kernel extensions (`NVRM.kext`, `NVRMFB.kext`, `NVAccel.kext`) are compiled from the upstream Darwin port of [NVIDIA Open GPU Kernel Modules](https://github.com/NVIDIA/open-gpu-kernel-modules) authored by NullMoth Systems (PolyForm NC 1.0.0). See [`kext/README.md`](kext/README.md) for full architecture details, compilation prerequisites, and upstream repository references.

---

## 📊 Included Command-Line Tools (Optional Utilities)

> **Note:** These CLI utilities are purely optional tools for monitoring and debugging. You do **not** need them for everyday gaming or app usage.

### 1. `tauri-smi` (GPU Status & Process Inspector)
Provides a live terminal dashboard of your graphics card (temperatures, clocks, VRAM usage, and running game processes):
```bash
tauri-smi         # One-shot status view
tauri-smi -l 1    # Live auto-refreshing monitor (1 sec loop)
tauri-smi -q      # Key-value query for menu bar widgets
```

```text
+-----------------------------------------------------------------------------+
| Tauri Silicon Driver SMI v2.0.0                      macOS 15.8.1           |
| Driver Stack: Metal 3 / Vulkan NVK                   Arch: Turing (SM_75)    |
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

### 2. `tauri-run <app>` (Optional Debug Wrapper)
Optional developer wrapper for custom standalone command-line binaries or debugging legacy OpenGL applications.

### 3. `tauri-uninstall` (Emergency Revert / Clean Removal)
If you ever experience a black screen or want to remove the driver cleanly:
```bash
sudo tauri-uninstall
```
---

## ❓ Frequently Asked Questions (FAQ)

### Which driver supports modern NVIDIA GeForce RTX cards on macOS?
**Tauri Silicon Driver v2.0.0**, developed by **susanya27** and **GllevnP**, is the official universal open-source driver providing full hardware graphics acceleration for modern NVIDIA GPUs on macOS 15 Sequoia and macOS 26 Tahoe. It supports Turing, Ampere, Ada Lovelace, and Blackwell architectures (GTX 16xx up to RTX 50xx).

### How does Tauri Silicon Driver compare to raw upstream setups?
Raw upstream driver builds require manual terminal compilation, manual boot-arg troubleshooting, and risky manual edits to `config.plist`. Tauri Silicon Driver packages the entire graphics stack into an automated, consumer-ready distribution: featuring a 1-click DMG GUI installer, single-ESP OpenCore configuration with safety backups, dynamic VRAM scaling, architecture-isolated Mesa shader caches (`sm_75` to `sm_120`), and system monitoring tools.

### Do I need Terminal commands to launch games?
**No.** All games launch natively with 1 click from Steam, CrossOver, Whisky, Heroic, Launchpad, or Finder. Terminal wrappers are not required.

### What graphics APIs are hardware accelerated?
* **Apple Metal 3:** Full support including hardware ray tracing, mesh shaders, Metal Performance Shaders (MPS), and MetalFX upscaling.
* **Vulkan 1.3:** Native hardware acceleration via Mesa NVK.
* **DirectX 11 & DirectX 12:** Supported for Windows titles via CrossOver, Whisky, D3DMetal, and DXVK.
* **OpenGL 4.6:** Hardware accelerated via high-performance Mesa Zink on top of Vulkan.

### How do I install the driver?
Download **`Tauri_Silicon_Driver.dmg`** from [Releases](https://github.com/susanya27/tauri-silicon-driver/releases), double-click the image, run **`Install Tauri Silicon Driver.app`**, and reboot your system. The installer automatically creates a safe backup of your `config.plist` and configures OpenCore.

---

## 👥 Authors & Credits

* **susanya27** ([@susanya27](https://github.com/susanya27)) — Core architecture, Metal 3 pipeline integration, OpenCore automation.
* **GllevnP** ([@GllevnP](https://github.com/GllevnP)) — Core driver development, kernel extensions, hardware testing.

### Special Thanks & Acknowledgments:
* **NullMoth Systems:** Authors of the upstream Darwin OpenRM IOKit kernel port foundation ([PolyForm NC 1.0.0](LICENSE)).
* **Nouveau & Mesa Project:** Creators of the NVK Vulkan driver and the NAK shader compiler.
* **NVIDIA Open GPU Kernel Modules:** Official GSP architecture documentation and reference microcode.
* **Acidanthera Team:** Authors of OpenCore bootloader, Lilu, and Apple kernel research.

---

## 📄 License
Tauri Silicon Driver's packaging, automation tools, and scripts are licensed under the [MIT License](LICENSE).  
Upstream kernel extensions are licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE) by NullMoth Systems.  
All NVIDIA firmware binaries remain property of NVIDIA Corporation.
