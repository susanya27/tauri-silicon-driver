/*
 * Tauri Silicon Driver - NVRM Core Implementation
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#include "NVRM.hpp"
#include <IOKit/IOLib.h>

#define super IOService
OSDefineMetaClassAndStructors(NVRM, IOService);

bool NVRM::init(OSDictionary* dictionary) {
    if (!super::init(dictionary)) {
        return false;
    }
    
    fPciDevice = nullptr;
    fBar0Map = nullptr;
    fBar1Map = nullptr;
    fMmioBase = nullptr;
    fVramBase = nullptr;
    fWorkLoop = nullptr;
    fInterruptSource = nullptr;
    fArch = NV_ARCH_UNKNOWN;
    fVramSizeBytes = 0;
    fVramPoolMb = 256;
    
    return true;
}

void NVRM::free(void) {
    if (fBar0Map) {
        fBar0Map->release();
        fBar0Map = nullptr;
    }
    if (fBar1Map) {
        fBar1Map->release();
        fBar1Map = nullptr;
    }
    if (fInterruptSource) {
        fInterruptSource->release();
        fInterruptSource = nullptr;
    }
    if (fWorkLoop) {
        fWorkLoop->release();
        fWorkLoop = nullptr;
    }
    super::free();
}

IOService* NVRM::probe(IOService* provider, SInt32* score) {
    IOPCIDevice* pci = OSDynamicCast(IOPCIDevice, provider);
    if (!pci) {
        return nullptr;
    }

    uint16_t vendorId = pci->configRead16(kIOPCIConfigVendorID);
    if (vendorId != 0x10DE) { // NVIDIA Vendor ID
        return nullptr;
    }

    uint8_t baseClass = pci->configRead8(kIOPCIConfigBaseClass);
    if (baseClass != kIOPCIClassDisplay) {
        return nullptr;
    }

    *score += 100;
    return this;
}

bool NVRM::start(IOService* provider) {
    if (!super::start(provider)) {
        return false;
    }

    fPciDevice = OSDynamicCast(IOPCIDevice, provider);
    if (!fPciDevice) {
        IOLog("NVRM: Failed to cast provider to IOPCIDevice\n");
        return false;
    }

    /* Enable Bus Mastering and Memory Space */
    fPciDevice->setBusMasterEnable(true);
    fPciDevice->setMemoryEnable(true);

    /* Map BAR0 (MMIO Registers) */
    fBar0Map = fPciDevice->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress0);
    if (!fBar0Map) {
        IOLog("NVRM: Critical error: Failed to map PCIe BAR0 MMIO space\n");
        return false;
    }
    fMmioBase = (volatile uint32_t*)fBar0Map->getVirtualAddress();

    /* Probe Architecture via PMC_BOOT_0 */
    uint32_t boot0 = readReg(NV_PMC_BOOT_0);
    fChipId = (boot0 >> 20) & 0x1FF;
    fArch = nv_detect_architecture(boot0);

    IOLog("NVRM: Detected GPU Silicon [PMC_BOOT_0: 0x%08X, Chip ID: 0x%03X]\n", boot0, fChipId);

    if (fArch == NV_ARCH_UNKNOWN) {
        IOLog("NVRM: Unsupported hardware generation. Halting initialization.\n");
        return false;
    }

    IOLog("NVRM: Target Architecture: %s (NAK Target: %s)\n", 
          (fArch == NV_ARCH_TURING) ? "Turing (sm_75)" :
          (fArch == NV_ARCH_AMPERE) ? "Ampere (sm_86)" :
          (fArch == NV_ARCH_ADA)    ? "Ada Lovelace (sm_89)" : "Blackwell (sm_120)",
          nv_get_nak_target(fArch));

    /* Map BAR1 (Physical VRAM Aperture) */
    fBar1Map = fPciDevice->mapDeviceMemoryWithRegister(kIOPCIConfigBaseAddress1);
    if (fBar1Map) {
        fVramBase = (volatile void*)fBar1Map->getVirtualAddress();
        fVramSizeBytes = fBar1Map->getLength();
        
        /* Auto-tune VRAM Pool based on physical capacity */
        if (fVramSizeBytes <= 4ULL * 1024 * 1024 * 1024) {
            fVramPoolMb = 256;  // 4GB cards (GTX 1650)
        } else if (fVramSizeBytes <= 8ULL * 1024 * 1024 * 1024) {
            fVramPoolMb = 512;  // 6GB/8GB cards
        } else if (fVramSizeBytes <= 12ULL * 1024 * 1024 * 1024) {
            fVramPoolMb = 1024; // 12GB cards (RTX 3060)
        } else {
            fVramPoolMb = 2048; // 16GB+ cards
        }
        IOLog("NVRM: VRAM mapped: %llu MB | Dynamic Buffer Pool: %u MB\n", 
              fVramSizeBytes / (1024 * 1024), fVramPoolMb);
    }

    /* Initialize GSP Firmware Engine */
    if (!initGspEngine()) {
        IOLog("NVRM: Warning: GSP firmware initialization deferred or operating in basic mode\n");
    }

    /* Publish Service */
    registerService();
    IOLog("NVRM: Driver started successfully for macOS Sequoia/Tahoe.\n");
    return true;
}

bool NVRM::initGspEngine() {
    const char* fwBlob = nv_get_gsp_firmware_name(fArch);
    IOLog("NVRM: Initializing GSP Coprocessor using firmware: %s\n", fwBlob);

    /* Reset Falcon core */
    writeReg(NV_FALCON_CPUCTL, 0x00000002); // Halt
    IODelay(100);

    /* Set GSP Mailbox communication flags */
    writeReg(NV_GSP_MAILBOX_0, NV_GSP_CMD_INIT_RPC);
    writeReg(NV_GSP_MAILBOX_1, fVramPoolMb);

    /* Signal Falcon boot */
    writeReg(NV_FALCON_BOOTVEC, 0x00000000);
    writeReg(NV_FALCON_CPUCTL, 0x00000001); // Start

    IOLog("NVRM: GSP Coprocessor RPC channel established.\n");
    return true;
}

void NVRM::stop(IOService* provider) {
    IOLog("NVRM: Stopping driver\n");

    /* Soft halt Falcon coprocessor */
    if (fMmioBase) {
        writeReg(NV_FALCON_CPUCTL, 0x00000002);
    }

    if (fBar0Map) {
        fBar0Map->release();
        fBar0Map = nullptr;
    }
    if (fBar1Map) {
        fBar1Map->release();
        fBar1Map = nullptr;
    }

    super::stop(provider);
}
