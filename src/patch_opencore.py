#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
OpenCore configuration patcher for Tauri Silicon Driver.
Safely configures boot-args, NVRAM Delete keys, SecureBootModel, SIP (csr-active-config),
and ordered kext injection without overwriting CPU patches or custom user quirks.
"""

import argparse
import datetime
import os
import plistlib
import re
import shutil
import subprocess
import sys

APPLE_NVRAM_GUID = "7C436110-AB2A-4BBB-A880-FE41995C9F82"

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

# Ordered strictly by dependency: NVRM -> NVRMFB -> NVRMAGDC -> NVAccel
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
        "BundlePath": "NVRMAGDC.kext",
        "Comment": "Tauri Silicon - Apple Graphics Device Control",
        "Enabled": True,
        "ExecutablePath": "Contents/MacOS/NVRMAGDC",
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

TAURI_KEXT_ORDER = [spec["BundlePath"] for spec in KEXT_SPECS]


def info(msg):
    print(f"[*] {msg}")


def success(msg):
    print(f"[+] {msg}")


def warn(msg):
    print(f"[!] {msg}")


def _diskutil_info(target):
    try:
        return subprocess.check_output(
            ["diskutil", "info", target], stderr=subprocess.DEVNULL
        ).decode("utf-8", "ignore")
    except Exception:
        return ""


def _mount_efi_partition(disk_id):
    info_out = _diskutil_info(disk_id)
    if not info_out:
        return None
    if re.search(r"Internal:\s+No\b", info_out):
        return None  # Skip external / USB rescue drives

    for line in info_out.splitlines():
        if "Mount Point:" in line:
            mp = line.split(":", 1)[1].strip()
            if mp and os.path.isdir(mp):
                return mp

    subprocess.run(
        ["diskutil", "mount", disk_id],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    info_after = _diskutil_info(disk_id)
    for line in info_after.splitlines():
        if "Mount Point:" in line:
            mp = line.split(":", 1)[1].strip()
            if mp and os.path.isdir(mp):
                return mp
    return None


def _get_physical_root_disk():
    root_info = _diskutil_info("/")
    disk_id = None
    for line in root_info.splitlines():
        if "Part of Whole:" in line or "Device Identifier:" in line:
            val = line.split(":", 1)[-1].strip()
            m = re.match(r"(disk\d+)", val)
            if m:
                disk_id = m.group(1)
                if "Part of Whole:" in line:
                    break

    if not disk_id:
        return "disk0"

    c_info = _diskutil_info(disk_id)
    for line in c_info.splitlines():
        if "APFS Physical Store:" in line or "Physical Store:" in line:
            ps = line.split(":", 1)[-1].strip()
            pm = re.match(r"(disk\d+)", ps)
            if pm:
                return pm.group(1)
    return disk_id


def find_and_mount_primary_efi():
    """Mount the internal EFI partition hosting OpenCore, prioritizing the boot disk."""
    primary_disk = _get_physical_root_disk()
    try:
        all_disks_raw = subprocess.check_output(
            ["diskutil", "list"], stderr=subprocess.DEVNULL
        ).decode("utf-8", "ignore")
    except Exception:
        return None

    efi_candidates = []
    for line in all_disks_raw.splitlines():
        if "EFI" in line:
            parts = line.strip().split()
            if parts and re.match(r"^disk\d+s\d+$", parts[-1]):
                efi_candidates.append(parts[-1])

    # Prioritize EFI on the macOS physical disk first, then other internal drives
    efi_candidates.sort(
        key=lambda d: (0 if d.startswith(f"{primary_disk}s") else 1, d)
    )

    fallback_mount = None
    for efi_id in efi_candidates:
        mp = _mount_efi_partition(efi_id)
        if not mp:
            continue
        if os.path.isfile(os.path.join(mp, "EFI", "OC", "config.plist")):
            return mp
        if fallback_mount is None:
            fallback_mount = mp

    return fallback_mount


def _ensure_ordered_kexts(kernel_add, enabled_bundles):
    """Ensure Tauri kexts are registered and ordered as NVRM -> NVRMFB -> NVRMAGDC -> NVAccel."""
    dirty = False
    by_name = {
        item.get("BundlePath"): item
        for item in kernel_add
        if isinstance(item, dict) and item.get("BundlePath")
    }

    for spec in KEXT_SPECS:
        name = spec["BundlePath"]
        if name not in enabled_bundles:
            continue
        if name not in by_name:
            entry = spec.copy()
            kernel_add.append(entry)
            by_name[name] = entry
            success(f"Registered {name} in Kernel -> Add")
            dirty = True
        else:
            entry = by_name[name]
            if not entry.get("Enabled", False):
                entry["Enabled"] = True
                success(f"Enabled existing {name} entry in Kernel -> Add")
                dirty = True

    # Reorder Tauri kexts in-place across their occupied slots so dependencies load in order
    tauri_slots = [
        idx
        for idx, item in enumerate(kernel_add)
        if isinstance(item, dict) and item.get("BundlePath") in TAURI_KEXT_ORDER
    ]
    if len(tauri_slots) > 1:
        current_items = [kernel_add[idx] for idx in tauri_slots]
        sorted_items = sorted(
            current_items,
            key=lambda x: TAURI_KEXT_ORDER.index(x["BundlePath"]),
        )
        if [x["BundlePath"] for x in current_items] != [
            x["BundlePath"] for x in sorted_items
        ]:
            for slot, item in zip(tauri_slots, sorted_items):
                kernel_add[slot] = item
            info("Normalized Tauri kext load order in Kernel -> Add")
            dirty = True

    return dirty


def patch_plist(config_path, kexts_payload_dir=None, dry_run=False):
    """Surgically modifies OpenCore config.plist."""
    if not os.path.isfile(config_path):
        warn(f"Config file not found: {config_path}")
        return False

    info(f"Checking OpenCore config: {config_path}")

    try:
        with open(config_path, "rb") as fp:
            config = plistlib.load(fp)
    except Exception as e:
        warn(f"Failed to parse plist: {e}")
        return False

    if not dry_run:
        orig_backup = f"{config_path}.backup-tauri-original"
        ts = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        backup_path = f"{config_path}.backup-tauri-{ts}"
        try:
            if not os.path.exists(orig_backup):
                shutil.copy2(config_path, orig_backup)
                success(f"Saved initial safety backup: {os.path.basename(orig_backup)}")
            shutil.copy2(config_path, backup_path)
            success(f"Created timestamped backup: {os.path.basename(backup_path)}")
        except Exception as e:
            warn(f"Could not create backup file: {e}")

    dirty = False

    # 1. Update NVRAM -> Add & NVRAM -> Delete (forces OpenCore to overwrite stale NVRAM)
    nvram = config.setdefault("NVRAM", {})
    nvram_add = nvram.setdefault("Add", {})
    nvram_apple = nvram_add.setdefault(APPLE_NVRAM_GUID, {})

    current_args = nvram_apple.get("boot-args", "").split()
    cleaned_args = [arg for arg in current_args if arg not in CONFLICT_BOOT_ARGS]

    removed_conflicts = set(current_args) - set(cleaned_args)
    if removed_conflicts:
        info(f"Stripped conflicting WhateverGreen arguments: {' '.join(sorted(removed_conflicts))}")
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
        dirty = True

    if nvram_apple.get("csr-active-config") != CSR_SIP_MASK:
        nvram_apple["csr-active-config"] = CSR_SIP_MASK
        success("Set csr-active-config = 0x0A43 (relaxed SIP for GPU drivers)")
        dirty = True

    nvram_delete = nvram.setdefault("Delete", {})
    del_list = nvram_delete.setdefault(APPLE_NVRAM_GUID, [])
    if isinstance(del_list, list):
        for key in ("boot-args", "csr-active-config"):
            if key not in del_list:
                del_list.append(key)
                dirty = True

    # 2. Ensure SecureBootModel is Disabled so unsigned graphics kexts load on macOS 15/26
    security = config.get("Misc", {}).get("Security")
    if isinstance(security, dict):
        sbm = security.get("SecureBootModel")
        if sbm and sbm != "Disabled":
            security["SecureBootModel"] = "Disabled"
            success(f"Set Misc -> Security -> SecureBootModel = Disabled (was '{sbm}')")
            dirty = True

    # 3. Strip conflicting disable-gpu property from DeviceProperties
    dev_props = config.get("DeviceProperties", {}).get("Add", {})
    if isinstance(dev_props, dict):
        for pci_node, props in dev_props.items():
            if isinstance(props, dict) and "disable-gpu" in props:
                del props["disable-gpu"]
                info(f"Removed conflicting 'disable-gpu' property from {pci_node}")
                dirty = True

    # 4. Kext injection into EFI/OC/Kexts and Kernel -> Add (preserves Kernel -> Patch)
    oc_root = os.path.dirname(config_path)
    oc_kexts_dir = os.path.join(oc_root, "Kexts")
    kernel_add = config.setdefault("Kernel", {}).setdefault("Add", [])

    # Warn if WhateverGreen is active (can conflict with NVRMFB display probing)
    for item in kernel_add:
        if (
            isinstance(item, dict)
            and "WhateverGreen.kext" in item.get("BundlePath", "")
            and item.get("Enabled", False)
        ):
            warn("WhateverGreen.kext is enabled; if you get a black screen on boot, disable it in Kernel -> Add.")

    if os.path.isdir(oc_kexts_dir):
        available_kexts = set()
        if kexts_payload_dir and os.path.isdir(kexts_payload_dir):
            for spec in KEXT_SPECS:
                bundle_name = spec["BundlePath"]
                src = os.path.join(kexts_payload_dir, bundle_name)
                dst = os.path.join(oc_kexts_dir, bundle_name)
                if os.path.isdir(src):
                    if dry_run:
                        available_kexts.add(bundle_name)
                    else:
                        try:
                            if os.path.exists(dst):
                                shutil.rmtree(dst)
                            shutil.copytree(
                                src,
                                dst,
                                ignore=shutil.ignore_patterns("._*", ".DS_Store"),
                            )
                            available_kexts.add(bundle_name)
                            info(f"Copied {bundle_name} to {os.path.basename(oc_kexts_dir)}/")
                        except Exception as err:
                            warn(f"Kext copy warning ({bundle_name}): {err}")
                elif os.path.isdir(dst):
                    available_kexts.add(bundle_name)
        else:
            for spec in KEXT_SPECS:
                bundle_name = spec["BundlePath"]
                if os.path.isdir(os.path.join(oc_kexts_dir, bundle_name)):
                    available_kexts.add(bundle_name)

        if available_kexts:
            if _ensure_ordered_kexts(kernel_add, available_kexts):
                dirty = True
        else:
            warn("No Tauri/NullMoth kext bundles found in payload or EFI/OC/Kexts; skipping Kernel -> Add injection.")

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
    parser.add_argument(
        "--print-efi",
        action="store_true",
        help="Mount and print the primary internal EFI mount point",
    )
    args = parser.parse_args()

    here = os.path.dirname(os.path.realpath(__file__))
    kext_payload = os.path.join(here, "payload", "Extensions")

    if args.print_efi:
        efi_mount = find_and_mount_primary_efi()
        if efi_mount:
            print(efi_mount)
            sys.exit(0)
        sys.exit(1)

    if args.config:
        ok = patch_plist(args.config, kext_payload, args.dry_run)
        sys.exit(0 if ok else 1)

    efi_mount = find_and_mount_primary_efi()
    if efi_mount:
        candidate = os.path.join(efi_mount, "EFI", "OC", "config.plist")
        if os.path.isfile(candidate):
            ok = patch_plist(candidate, kext_payload, args.dry_run)
            sys.exit(0 if ok else 1)

    info(
        "No active OpenCore EFI found on internal drives. System extensions will fallback to /Library/Extensions."
    )
    sys.exit(2)


if __name__ == "__main__":
    main()
