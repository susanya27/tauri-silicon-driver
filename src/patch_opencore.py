#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
OpenCore configuration patcher for Tauri Silicon Driver.
Safely configures boot-args, SIP (csr-active-config), and kext injection
without overwriting CPU patches or custom user quirks.
"""

import argparse
import datetime
import os
import plistlib
import shutil
import subprocess
import sys

# Boot-args required for driver initialization and memory uncoupling
TAURI_BOOT_ARGS = [
    "nvfb=1",
    "nvaccel=1",
    "nvfbheads=4",
    "-nvkmsnosmooth",
    "amfi_get_out_of_my_way=0x1",
    "amfi=0x80",
    "ipc_control_port_options=0",
]

# WhateverGreen flags that force disable modern NVIDIA dGPUs
CONFLICT_BOOT_ARGS = {
    "-wegnoegpu",
    "nv_disable=1",
    "nv_disable=0x1",
}

# SIP 0x0A43 (CSR_ALLOW_UNTRUSTED_KEXTS | CSR_ALLOW_UNRESTRICTED_FS | CSR_ALLOW_TASK_FOR_PID)
# Required to load custom auxiliary graphics driver collections on macOS 15+
CSR_SIP_MASK = b"\x43\x0a\x00\x00"

KEXT_SPECS = [
    {
        "Arch": "x86_64",
        "BundlePath": "NVRM.kext",
        "Comment": "Tauri Silicon - Core NVRM Driver",
        "Enabled": True,
        "ExecutablePath": "Contents/MacOS/NVRM",
        "MaxKernel": "",
        "MinKernel": "23.0.0",
        "PlistPath": "Contents/Info.plist",
    },
    {
        "Arch": "x86_64",
        "BundlePath": "NVRMFB.kext",
        "Comment": "Tauri Silicon - Display Engine Framebuffer",
        "Enabled": True,
        "ExecutablePath": "Contents/MacOS/NVRMFB",
        "MaxKernel": "",
        "MinKernel": "23.0.0",
        "PlistPath": "Contents/Info.plist",
    },
    {
        "Arch": "x86_64",
        "BundlePath": "NVAccel.kext",
        "Comment": "Tauri Silicon - Metal 3 Accelerator",
        "Enabled": True,
        "ExecutablePath": "Contents/MacOS/NVAccel",
        "MaxKernel": "",
        "MinKernel": "23.0.0",
        "PlistPath": "Contents/Info.plist",
    },
]

def info(msg):
    print(f"[*] {msg}")

def success(msg):
    print(f"[+] {msg}")

def warn(msg):
    print(f"[!] {msg}")

def find_and_mount_primary_efi():
    """Mount ONLY the primary internal boot drive EFI system partition, strictly ignoring USB/rescue drives."""
    try:
        root_info = subprocess.check_output(["diskutil", "info", "/"], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
        disk_id = None
        for line in root_info.splitlines():
            if "Device Identifier:" in line or "Part of Whole:" in line:
                disk_id = line.split(":")[-1].strip()
                break

        physical_disk = None
        if disk_id:
            m = re.match(r"(disk\d+)", disk_id)
            if m:
                container_id = m.group(1)
                try:
                    c_info = subprocess.check_output(["diskutil", "info", container_id], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
                    for line in c_info.splitlines():
                        if "APFS Physical Store:" in line or "Physical Store:" in line:
                            ps = line.split(":")[-1].strip()
                            pm = re.match(r"(disk\d+)", ps)
                            if pm:
                                physical_disk = pm.group(1)
                                break
                except Exception:
                    pass
                if not physical_disk:
                    physical_disk = container_id

        if not physical_disk:
            physical_disk = "disk0"

        raw = subprocess.check_output(["diskutil", "list", physical_disk], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
    except Exception:
        return None

    for line in raw.splitlines():
        if "EFI" in line:
            parts = line.strip().split()
            disk_id = parts[-1]
            if disk_id.startswith("disk"):
                try:
                    info_out = subprocess.check_output(["diskutil", "info", disk_id], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
                    if "Internal:" in info_out and "No" in info_out:
                        continue # Skip external / USB rescue drives!
                except Exception:
                    pass

                # Check if already mounted
                for l in info_out.splitlines():
                    if "Mount Point:" in l:
                        mp = l.split(":", 1)[1].strip()
                        if mp and os.path.isdir(mp):
                            return mp

                # Attempt mount
                subprocess.run(["diskutil", "mount", disk_id], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                try:
                    info_after = subprocess.check_output(["diskutil", "info", disk_id], stderr=subprocess.DEVNULL).decode("utf-8", "ignore")
                    for l in info_after.splitlines():
                        if "Mount Point:" in l:
                            mp = l.split(":", 1)[1].strip()
                            if mp and os.path.isdir(mp):
                                return mp
                except Exception:
                    pass
    return None

def patch_plist(config_path, kexts_payload_dir=None, dry_run=False):
    """Surgically modifies OpenCore config.plist."""
    if not os.path.isfile(config_path):
        warn(f"Config file not found: {config_path}")
        return False

    info(f"Checking OpenCore config: {config_path}")

    # Create safety backup before touching anything
    ts = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    backup_path = f"{config_path}.backup-tauri-{ts}"
    if not dry_run:
        try:
            shutil.copy2(config_path, backup_path)
            success(f"Created safety backup at {os.path.basename(backup_path)}")
        except Exception as e:
            warn(f"Could not create backup file: {e}")

    try:
        with open(config_path, "rb") as fp:
            config = plistlib.load(fp)
    except Exception as e:
        warn(f"Failed to parse plist: {e}")
        return False

    dirty = False

    # 1. Update NVRAM boot-args & csr-active-config
    nvram_apple = (
        config.setdefault("NVRAM", {})
        .setdefault("Add", {})
        .setdefault("7C436110-AB2A-4BBB-A880-FE41995C9F82", {})
    )

    current_args = nvram_apple.get("boot-args", "").split()
    cleaned_args = [arg for arg in current_args if arg not in CONFLICT_BOOT_ARGS]

    removed_conflicts = set(current_args) - set(cleaned_args)
    if removed_conflicts:
        info(f"Stripped conflicting WhateverGreen arguments: {' '.join(removed_conflicts)}")
        dirty = True

    final_args = list(cleaned_args)
    for req in TAURI_BOOT_ARGS:
        if req not in final_args:
            final_args.append(req)
            dirty = True

    new_args_str = " ".join(final_args).strip()
    if nvram_apple.get("boot-args") != new_args_str:
        nvram_apple["boot-args"] = new_args_str
        success(f"Configured boot-args: {new_args_str}")

    # Set SIP relaxation mask
    if nvram_apple.get("csr-active-config") != CSR_SIP_MASK:
        nvram_apple["csr-active-config"] = CSR_SIP_MASK
        success("Set csr-active-config = 0x0A43 (relaxed SIP for GPU drivers)")
        dirty = True

    # 2. Strip conflicting disable-gpu property from DeviceProperties
    dev_props = config.get("DeviceProperties", {}).get("Add", {})
    for pci_node, props in dev_props.items():
        if isinstance(props, dict) and "disable-gpu" in props:
            del props["disable-gpu"]
            info(f"Removed conflicting 'disable-gpu' property from {pci_node}")
            dirty = True

    # 3. Kext injection into EFI/OC/Kexts and Kernel -> Add (preserves Kernel -> Patch)
    oc_root = os.path.dirname(config_path)
    oc_kexts_dir = os.path.join(oc_root, "Kexts")

    if os.path.isdir(oc_kexts_dir) and kexts_payload_dir and os.path.isdir(kexts_payload_dir):
        # Sync kext bundles to EFI
        for spec in KEXT_SPECS:
            bundle_name = spec["BundlePath"]
            src = os.path.join(kexts_payload_dir, bundle_name)
            dst = os.path.join(oc_kexts_dir, bundle_name)
            if os.path.exists(src):
                try:
                    if os.path.exists(dst):
                        shutil.rmtree(dst)
                    shutil.copytree(src, dst)
                    info(f"Copied {bundle_name} to {os.path.basename(oc_kexts_dir)}/")
                except Exception as err:
                    warn(f"Kext copy warning ({bundle_name}): {err}")

        # Register in Kernel -> Add
        kernel_add = config.setdefault("Kernel", {}).setdefault("Add", [])
        existing = {item.get("BundlePath") for item in kernel_add if isinstance(item, dict)}

        for spec in KEXT_SPECS:
            name = spec["BundlePath"]
            if name not in existing:
                kernel_add.append(spec.copy())
                success(f"Registered {name} in Kernel -> Add")
                dirty = True
            else:
                for entry in kernel_add:
                    if entry.get("BundlePath") == name and not entry.get("Enabled", False):
                        entry["Enabled"] = True
                        success(f"Enabled existing {name} entry in Kernel -> Add")
                        dirty = True

    if dry_run:
        info("Dry-run requested. No files written.")
        return True

    if dirty:
        try:
            with open(config_path, "wb") as fp:
                plistlib.dump(config, fp)
            success(f"OpenCore configuration saved: {config_path}")
            return True
        except Exception as e:
            warn(f"Failed to save changes to {config_path}: {e}")
            return False
    else:
        info("Configuration already optimal; no modifications needed.")
        return True

def main():
    parser = argparse.ArgumentParser(description="Tauri Silicon OpenCore Patcher")
    parser.add_argument("--config", help="Explicit path to OpenCore config.plist")
    parser.add_argument("--dry-run", action="store_true", help="Inspect without modifying")
    args = parser.parse_args()

    here = os.path.dirname(os.path.realpath(__file__))
    kext_payload = os.path.join(here, "payload", "Extensions")

    if args.config:
        ok = patch_plist(args.config, kext_payload, args.dry_run)
        sys.exit(0 if ok else 1)

    efi_mount = find_and_mount_primary_efi()
    if efi_mount:
        candidate = os.path.join(efi_mount, "EFI", "OC", "config.plist")
        if os.path.isfile(candidate):
            ok = patch_plist(candidate, kext_payload, args.dry_run)
            sys.exit(0 if ok else 1)

    info("No active OpenCore EFI found on internal boot drive. System extensions will fallback to /Library/Extensions.")
    sys.exit(2)

if __name__ == "__main__":
    main()
