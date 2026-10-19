# Kernel Extension Binaries & Upstream Foundation

The kernel extensions provided in Tauri Silicon Driver releases (`NVRM.kext`, `NVRMFB.kext`, `NVAccel.kext`, and `NVRMAGDC.kext`) are built upon the macOS Darwin port of NVIDIA's Open GPU Kernel Modules ([open-gpu-kernel-modules](https://github.com/NVIDIA/open-gpu-kernel-modules)), authored and maintained by **NullMoth Systems** ([@nullmoth](https://github.com/nullmoth)), and licensed under the **PolyForm Noncommercial License 1.0.0**.

### Upstream Kernel Core:
- **Upstream Source Tree:** [NVIDIA Open GPU Kernel Modules (OpenRM)](https://github.com/NVIDIA/open-gpu-kernel-modules)
- **Darwin IOKit Layer:** Maintained by NullMoth Systems (Release baseline 2.3.7, OpenRM 610.57.04)
- **Bundle Identifiers:** `com.nullmoth.NVRM`, `com.nullmoth.NVRMFB`, `com.nullmoth.NVAccel`, `com.nullmoth.NVRMAGDC`
- **Upstream License:** [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0/)

### Tauri Silicon's Architectural Role:
Tauri Silicon Driver does **not** claim or attempt to maintain an independent in-house rewrite of the ~16.8MB monolithic OpenRM kernel module. 

Instead, Tauri Silicon provides the universal deployment and automation layer that turns raw upstream kernel modules into an accessible consumer distribution:
1. **Universal 1-Click GUI Installer (.dmg):** Eliminates the complex manual installation steps, manual boot-arg troubleshooting, and command-line compilation previously required by raw upstream releases.
2. **Safe Automated OpenCore Injection:** Mounts exclusively the primary internal boot drive EFI, surgically configures `config.plist` boot-args and SIP relaxation masks, creates timestamped backups of existing configurations, and injects kexts directly into `EFI/OC/Kexts` without polluting `/Library/Extensions` (preventing double-injection kernel panics).
3. **Dynamic VRAM Scaling:** Probes physical GPU memory capacity via IORegistry and calculates optimal buffer pool allocations across Turing, Ampere, Ada, and Blackwell architectures.
4. **Architecture-Specific Shader Routing:** Automatically partitions Mesa/NVK shader cache directories based on detected silicon architecture (`cache_sm75`, `cache_sm86`, `cache_sm89`, `cache_sm120`) with secure POSIX permissions (mode 1777).
5. **System Management Tooling:** Provides userland status monitoring (`tauri-smi`), debug launch wrapper (`tauri-run`), and complete emergency rollback restoration (`tauri-uninstall`).
