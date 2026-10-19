/*
 * Tauri Silicon Driver - Core NVIDIA Hardware Register Definitions
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#ifndef NV_REG_H
#define NV_REG_H

#include <stdint.h>

/* PCIe BAR0 MMIO Offsets */
#define NV_PMC_BOOT_0                  0x00000000
#define NV_PMC_BOOT_0_ARCH_MASK        0x000001F0
#define NV_PMC_BOOT_0_CHIP_MASK        0x1FFFFFFF

/* Architecture Identifiers */
#define NV_CHIP_TURING_MIN             0x160
#define NV_CHIP_TURING_MAX             0x16F
#define NV_CHIP_AMPERE_MIN             0x170
#define NV_CHIP_AMPERE_MAX             0x17F
#define NV_CHIP_ADA_MIN                0x190
#define NV_CHIP_ADA_MAX                0x19F
#define NV_CHIP_BLACKWELL_MIN          0x1B0
#define NV_CHIP_BLACKWELL_MAX          0x1CF

/* PMC Engine Control */
#define NV_PMC_ENABLE                  0x00000200
#define NV_PMC_ENABLE_DEVICE           0x00000001
#define NV_PMC_INTR_0                  0x00000100
#define NV_PMC_INTR_EN_0               0x00000140

/* Falcon & GSP RISC-V Coprocessor MMIO Registers */
#define NV_FALCON_IRQSIG               0x00110000
#define NV_FALCON_CPUCTL               0x00110100
#define NV_FALCON_BOOTVEC              0x00110104
#define NV_FALCON_DMACTL               0x00110110
#define NV_FALCON_DMATRFBASE           0x00110114
#define NV_FALCON_DMATRFMOFF           0x00110118
#define NV_FALCON_DMATRFCMD            0x0011011C
#define NV_FALCON_DMATRFFBOFF          0x00110120

/* GSP Mailbox & RPC Registers */
#define NV_GSP_MAILBOX_0               0x00110040
#define NV_GSP_MAILBOX_1               0x00110044
#define NV_GSP_RPC_STATUS              0x00110048
#define NV_GSP_STATUS_READY            0x5555AAAA
#define NV_GSP_CMD_INIT_RPC            0x00000001
#define NV_GSP_CMD_SET_POWER_STATE     0x00000002
#define NV_GSP_CMD_MAP_VRAM            0x00000003

/* Display Controller / DDC / I2C */
#define NV_PDISP_FE_EVT_STAT           0x00610000
#define NV_PDISP_DDC_CTRL              0x00610800
#define NV_PDISP_DDC_DATA              0x00610804
#define NV_PDISP_DDC_STATUS            0x00610808

#endif /* NV_REG_H */
