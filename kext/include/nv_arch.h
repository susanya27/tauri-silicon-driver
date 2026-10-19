/*
 * Tauri Silicon Driver - Silicon Architecture & Microcode Dispatch
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#ifndef NV_ARCH_H
#define NV_ARCH_H

#include <stdint.h>

typedef enum {
    NV_ARCH_UNKNOWN   = 0,
    NV_ARCH_TURING    = 1, /* sm_75: GTX 16xx, RTX 20xx */
    NV_ARCH_AMPERE    = 2, /* sm_86 / sm_87: RTX 30xx */
    NV_ARCH_ADA       = 3, /* sm_89: RTX 40xx */
    NV_ARCH_BLACKWELL = 4  /* sm_120: RTX 50xx */
} nv_architecture_t;

typedef struct {
    uint32_t           chip_id;
    nv_architecture_t  arch;
    const char*        arch_name;
    const char*        nak_target;
    const char*        gsp_firmware_blob;
    uint32_t           default_vram_pool_mb;
} nv_chip_descriptor_t;

static inline nv_architecture_t nv_detect_architecture(uint32_t boot_0) {
    uint32_t chip = (boot_0 >> 20) & 0x1FF;
    
    if (chip >= 0x160 && chip <= 0x16F) return NV_ARCH_TURING;
    if (chip >= 0x170 && chip <= 0x17F) return NV_ARCH_AMPERE;
    if (chip >= 0x190 && chip <= 0x19F) return NV_ARCH_ADA;
    if (chip >= 0x1B0 && chip <= 0x1CF) return NV_ARCH_BLACKWELL;
    
    return NV_ARCH_UNKNOWN;
}

static inline const char* nv_get_nak_target(nv_architecture_t arch) {
    switch (arch) {
        case NV_ARCH_TURING:    return "sm_75";
        case NV_ARCH_AMPERE:    return "sm_86";
        case NV_ARCH_ADA:       return "sm_89";
        case NV_ARCH_BLACKWELL: return "sm_120";
        default:                return "sm_75";
    }
}

static inline const char* nv_get_gsp_firmware_name(nv_architecture_t arch) {
    switch (arch) {
        case NV_ARCH_TURING:    return "gsp_tu10x.bin";
        case NV_ARCH_AMPERE:    return "gsp_ga10x.bin";
        case NV_ARCH_ADA:       return "gsp_ad10x.bin";
        case NV_ARCH_BLACKWELL: return "gsp_bl10x.bin";
        default:                return "gsp_tu10x.bin";
    }
}

#endif /* NV_ARCH_H */
