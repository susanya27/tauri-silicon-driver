/*
 * Tauri Silicon Driver - NVRM Kernel Extension Header
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#ifndef NVRM_HPP
#define NVRM_HPP

#include <IOKit/IOService.h>
#include <IOKit/pci/IOPCIDevice.h>
#include <IOKit/IOMemoryMap.h>
#include <IOKit/IOInterruptEventSource.h>
#include <IOKit/IOWorkLoop.h>

#include "../include/nv_reg.h"
#include "../include/nv_arch.h"

class NVRM : public IOService {
    OSDeclareDefaultStructors(NVRM);

private:
    IOPCIDevice*            fPciDevice;
    IOMemoryMap*            fBar0Map;
    IOMemoryMap*            fBar1Map;
    volatile uint32_t*      fMmioBase;
    volatile void*          fVramBase;
    
    uint32_t                fChipId;
    nv_architecture_t       fArch;
    uint64_t                fVramSizeBytes;
    uint32_t                fVramPoolMb;
    
    IOWorkLoop*             fWorkLoop;
    IOInterruptEventSource* fInterruptSource;

    /* GSP Coprocessor Communication */
    bool initGspEngine();
    bool loadGspFirmware(const char* fwPath);
    bool executeGspRpc(uint32_t cmd, void* params, size_t size);

public:
    virtual bool init(OSDictionary* dictionary = 0) override;
    virtual void free(void) override;
    virtual IOService* probe(IOService* provider, SInt32* score) override;
    virtual bool start(IOService* provider) override;
    virtual void stop(IOService* provider) override;

    /* MMIO Register Access */
    inline uint32_t readReg(uint32_t offset) {
        return fMmioBase ? fMmioBase[offset >> 2] : 0;
    }

    inline void writeReg(uint32_t offset, uint32_t value) {
        if (fMmioBase) {
            fMmioBase[offset >> 2] = value;
        }
    }

    /* Public Service Methods for Child Framebuffer and Accelerator */
    nv_architecture_t getArchitecture() const { return fArch; }
    uint64_t getVramSize() const { return fVramSizeBytes; }
    uint32_t getVramPoolMb() const { return fVramPoolMb; }
    volatile void* getVramAperture() const { return fVramBase; }
};

#endif /* NVRM_HPP */
