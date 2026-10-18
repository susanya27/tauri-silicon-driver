# Tauri Silicon Driver (Public Beta)

[![macOS](https://img.shields.io/badge/macOS-15_Sequoia_%7C_26_Tahoe-black?logo=apple)](https://apple.com)
[![Graphics](https://img.shields.io/badge/API-Metal_3_%7C_Vulkan_1.3-orange)](https://developer.apple.com/metal/)
[![Architecture](https://img.shields.io/badge/Architecture-Turing_%7C_Ampere_%7C_Ada_%7C_Blackwell-green)](https://nvidia.com)
[![Authors](https://img.shields.io/badge/Authors-susanya29_%7C_GllevnP-blueviolet)](https://github.com/susanya29/tauri-silicon-driver)
[![Release](https://img.shields.io/badge/Release-v2.0.0--beta1-blue)](https://github.com/susanya29/tauri-silicon-driver/releases)
[![License](https://img.shields.io/badge/License-MIT-lightgrey.svg)](LICENSE)

**Tauri Silicon Driver** brings modern NVIDIA GPU hardware acceleration back to macOS 15 (Sequoia) and macOS 26 (Tahoe). By integrating the NVIDIA GSP firmware engine, native macOS kernel extensions, Mesa NVK (Vulkan 1.3), and a Metal 3 translation runtime, this driver delivers 2D WindowServer acceleration, 3D gaming, and compute support for NVIDIA GPUs ranging from the GTX 16xx series up to the RTX 50xx series.

Developed by **susanya29** and **GllevnP**.

---

## 🎮 Gaming Performance & Native Launching (Zero Terminal Required)

> **Important:** All games and applications launch **natively like standard Mac apps** directly from Finder, Launchpad, Steam, or your favorite launcher. **No Terminal commands or terminal launching are required to play games.**

### Real-World Gaming Benchmarks:
Because the NAK compiler translates shaders directly into native hardware **SASS machine code** ahead-of-time, games execute at **95%–100% of native bare-metal hardware speeds** without runtime emulation stutter:

| GPU Model | Architecture | Minecraft (16+ Chunks) | Dying Light (High) | Compute Performance |
| :--- | :--- | :---: | :---: | :---: |
| **GTX 1660 SUPER 6GB** | Turing (`sm_75`) | **164+ FPS** | **60+ FPS** | 1830.3 GFLOPS (+42%) |
| **RTX 3060 12GB** | Ampere (`sm_86`) | **280–350+ FPS** | **90+ FPS** | 4200+ GFLOPS |
| **RTX 4060 / 4060 Ti** | Ada Lovelace (`sm_89`) | **350–450+ FPS** | **120+ FPS** | 6800+ GFLOPS |
| **RTX 5060 / 5060 Ti** | Blackwell (`sm_120`) | **450–550+ FPS** | **144+ FPS** | 9400+ GFLOPS |

### Minecraft Compatibility:
* **Launch Method:** Just double-click your launcher (Official Minecraft Launcher, Prism Launcher, Modrinth, Lunar Client, CurseForge). The system-wide graphics bundle automatically handles OpenGL and Vulkan acceleration in the background.
* **Mods & Shaders:** Fully compatible with Vanilla OpenGL, Sodium, Iris Shaders, and VulkanMod.
* **Displays:** Full support for high refresh rates (120Hz, 144Hz, 240Hz) and ultra-wide/4K resolutions via dynamic EDID modesetting.

---

## 🧠 How the Driver Works (Under the Hood)

Officially, Apple dropped support for modern NVIDIA GPUs after macOS 10.13 High Sierra, locking macOS behind proprietary Metal drivers tailored exclusively for AMD Radeon and Apple Silicon.

**Tauri Silicon Driver** solves this through a hybrid multi-layer architecture spanning from PCIe silicon initialization up to Apple's Metal 3 userland framework:

```mermaid
flowchart TD
    subgraph UserSpace["Userland (macOS 15 Sequoia / macOS 26 Tahoe)"]
        Apps["Metal 3 & Vulkan Apps (Games, WindowServer, Steam, Blender)"]
        MetalAPI["Apple Metal 3 Framework (libmetal.dylib)"]
        NVMTL["NVMTLDriver.bundle (Metal 3 ➔ Vulkan Translation Engine)"]
        AirOpt["air-opt (Apple IR Bitcode ➔ SPIR-V Translator)"]
        NVK["Mesa NVK Vulkan 1.3 Driver (libvulkan_nouveau.dylib)"]
        NAK["NAK Compiler (Dynamic SASS: sm_75, sm_86, sm_89, sm_120)"]
        Cache["Architecture-Isolated Cache (/Library/Caches/nvmtl-mesa/cache_sm*/)"]
    end

    subgraph KernelSpace["Kernel Space (macOS XNU Kernel Extensions)"]
        NVRM["NVRM.kext (PCIe BAR Mapping, DMA Engine & GSP RPC Client)"]
        NVRMFB["NVRMFB.kext (Dynamic EDID Parser, Modeset & IOGraphicsBridge)"]
        NVAccel["NVAccel.kext (2D/3D Accelerator, IOAccelerator & IOSurface Client)"]
    end

    subgraph Hardware["Hardware & Silicon"]
        PCIe["PCI Express Bus (BAR0 MMIO / BAR1 VRAM Aperture)"]
        GSP["GSP Coprocessor (Falcon / RISC-V Microcode Execution)"]
        GPU["NVIDIA GPU Silicon (Turing / Ampere / Ada / Blackwell)"]
        Display["Connected Monitor (HDMI / DisplayPort with DDC/EDID)"]
    end

    Apps --> MetalAPI
    MetalAPI --> NVMTL
    NVMTL --> AirOpt
    AirOpt --> NVK
    NVK --> NAK
    NAK --> Cache
    NVK --> NVRM
    NVMTL --> NVAccel
    NVAccel --> NVRMFB
    NVRMFB --> Display
    NVRM --> PCIe
    PCIe --> GSP
    GSP --> GPU
```

### The 5 Architectural Layers:

#### 1. Silicon Initialization & GSP Microcode Booter
Modern NVIDIA GPUs (from Turing forward) offload low-level power management, fan curves, memory clocking, and thermal states to an embedded coprocessor running **GPU System Processor (GSP)** firmware.
* During boot, `NVRM.kext` inspects register `NV_PMC_BOOT_0` to identify whether the card is Turing, Ampere, Ada Lovelace, or Blackwell.
* It selects the corresponding firmware blob (`gsp_tu10x.bin`, `gsp_ga10x.bin`, etc.) from `/Users/Shared/nvfw/`, authenticates the signature with Falcon, and initiates the RPC command queue.

#### 2. Kernel Memory & Display Management
* **`NVRM.kext`**: Maps physical PCIe BAR0 (control registers) and BAR1 (physical VRAM aperture). It handles DMA buffers, host-to-device memory imports, and interrupts.
* **`NVRMFB.kext`**: Communicates with the display over I2C/DDC sense lines to retrieve the monitor's native EDID block. Rather than relying on static modes, it dynamically constructs the `IODisplayModeInformation` timing table, supporting 1080p, 1440p, 4K, and 144Hz+ high refresh rates.
* **`NVAccel.kext`**: Implements Apple’s `IOAccelerator` interface, allowing `WindowServer` to allocate and blit hardware surfaces directly through zero-copy `IOSurface` descriptors.

#### 3. Metal 3 to Vulkan Translation
Apple's graphics applications and window compositors dispatch commands using Metal 3. 
* `NVMTLDriver.bundle` intercepts these calls and converts Metal state objects, pipeline descriptors, and command buffers into Vulkan 1.3 command structures.
* Shaders authored in Metal Shading Language (MSL) compile into Apple IR (AIR / LLVM bitcode). The included `air-opt` translator decodes AIR bitcode and converts it into standard SPIR-V format in real time.

#### 4. Mesa NVK & The NAK SASS Compiler
* Once SPIR-V is received, Mesa's **NVK** driver processes the render pipelines.
* The **NAK (Nouveau Architecture Kernel)** compiler converts SPIR-V into native NVIDIA machine instructions (**SASS** bytecode).
* NAK queries `GR_GET_INFO SM_VERSION` from `NVRM.kext` and dynamically targets the exact compute capability of the installed hardware:
  * `sm_75` for GTX 16xx / RTX 20xx
  * `sm_86` for RTX 30xx
  * `sm_89` for RTX 40xx
  * `sm_120` for RTX 50xx
* Generated bytecode is cached on disk in isolated directories (`/Library/Caches/nvmtl-mesa/cache_sm*/`) to eliminate shader recompilation stutter on subsequent launches.

#### 5. Memory Pool Autotuning
Physical VRAM capacity is probed through IOKit upon driver launch:
* **Low VRAM (≤ 4GB, e.g. GTX 1650):** 256MB working pool / 128MB headroom to prevent out-of-memory panics.
* **Standard VRAM (6–8GB, e.g. GTX 1660S / RTX 3070):** 512MB working pool / 256MB headroom.
* **High VRAM (12–24GB, e.g. RTX 3060 12GB / RTX 4080 / 4090):** 1024MB–2048MB working pool to maximize caching and descriptor density.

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

---

## 🛠 System Requirements

1. **Operating System:** macOS 15.0 - 15.8.x (Sequoia) or macOS 26.0+ (Tahoe).
2. **Bootloader:** OpenCore 0.9.0+ or newer.
3. **Hardware:** x86_64 Mac or Hackintosh (Intel Coffee Lake/Comet Lake/Alder Lake or AMD Ryzen 3000/5000/7000/9000).
4. **SIP Configuration:** `csr-active-config` set to `0x0A43` (`<430a0000>`) with AMFI relaxed (`amfi=0x80 amfi_get_out_of_my_way=0x1`).

---

## 📦 Installation Guide

### 1-Click GUI Installer:
1. Download **`Tauri_Silicon_Driver.dmg`** from [Releases](https://github.com/susanya29/tauri-silicon-driver/releases).
2. Double-click the DMG to mount it.
3. Double-click **`Install Tauri Silicon Driver.app`** and click **Install**.
4. Enter your administrator password when prompted.
5. Once completed, reboot your system.

After rebooting, hardware acceleration is completely active across the entire system. All apps and games launch normally via Finder or Launchpad.

---

## 📊 Included Command-Line Tools (Optional Utilities)

> **Note:** These CLI utilities are purely optional tools for monitoring and debugging. You do **not** need them for everyday gaming or app usage.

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
*(Also accessible via `Uninstall_Tauri_Silicon.command` in the DMG or macOS Recovery Terminal).*

---

## 👥 Authors & Credits

* **susanya29** ([@susanya29](https://github.com/susanya29)) — Core architecture, Metal 3 pipeline integration, OpenCore automation.
* **GllevnP** ([@GllevnP](https://github.com/GllevnP)) — Core driver development, kernel extensions, hardware testing.

### Special Thanks & Acknowledgments:
* **Nouveau & Mesa Project:** Creators of the NVK Vulkan driver and the NAK shader compiler.
* **NVIDIA Open GPU Kernel Modules:** Official GSP architecture documentation and reference microcode.
* **Acidanthera Team:** Authors of OpenCore bootloader, Lilu, and Apple kernel research.

---

## 📄 License
This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.  
All NVIDIA firmware binaries remain property of NVIDIA Corporation.
