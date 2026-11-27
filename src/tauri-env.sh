#!/bin/bash
#
# Propagates Tauri Silicon performance flags from nvrm610.conf into launchd
# so GUI applications launched via Steam, CrossOver, Finder, or Dock inherit them.
#

CONF_PATH="/Library/GPUBundles/nvmtl/nvrm610.conf"

if [ -f "$CONF_PATH" ]; then
    while IFS='=' read -r key val || [ -n "$key" ]; do
        # Trim whitespace
        key="$(printf '%s' "$key" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        val="$(printf '%s' "$val" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        [ -z "$key" ] && continue
        case "$key" in
            \#*) continue ;;
            NVMTL_*|NVRM_*|NVK_*|MESA_*|NAK_*)
                launchctl setenv "$key" "$val" 2>/dev/null || true
                ;;
        esac
    done < "$CONF_PATH"
fi

if [ -f "/Library/GPUBundles/nvmtl/nvk_icd.json" ]; then
    launchctl setenv VK_ICD_FILENAMES "/Library/GPUBundles/nvmtl/nvk_icd.json" 2>/dev/null || true
fi

exit 0
