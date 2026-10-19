/*
 * Tauri Silicon Driver - IOAccelerator & IOSurface Implementation
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#include "NVAccel.hpp"
#include <IOKit/IOLib.h>

#define super IOService
OSDefineMetaClassAndStructors(NVAccel, IOService);

bool NVAccel::init(OSDictionary* dictionary) {
    if (!super::init(dictionary)) {
        return false;
    }
    fParentRm = nullptr;
    fActiveSurfaces = 0;
    fAllocatedVramMb = 0;
    return true;
}

bool NVAccel::start(IOService* provider) {
    fParentRm = OSDynamicCast(NVRM, provider);
    if (!fParentRm) {
        IOLog("NVAccel: Provider is not an NVRM instance\n");
        return false;
    }

    if (!super::start(provider)) {
        return false;
    }

    IOLog("NVAccel: Initialized Apple IOAccelerator interface on silicon (Arch: %s)\n",
          (fParentRm->getArchitecture() == NV_ARCH_TURING) ? "Turing" :
          (fParentRm->getArchitecture() == NV_ARCH_AMPERE) ? "Ampere" :
          (fParentRm->getArchitecture() == NV_ARCH_ADA)    ? "Ada Lovelace" : "Blackwell");

    registerService();
    return true;
}

IOReturn NVAccel::allocateHardwareSurface(uint32_t width, uint32_t height, uint32_t pixelFormat, uint64_t* surfaceHandle) {
    if (!surfaceHandle) return kIOReturnBadArgument;

    size_t surfaceBytes = width * height * 4;
    fActiveSurfaces++;
    fAllocatedVramMb += (uint32_t)(surfaceBytes / (1024 * 1024));

    *surfaceHandle = (uint64_t)(uintptr_t)fParentRm->getVramAperture() + (fActiveSurfaces * 0x01000000);
    return kIOReturnSuccess;
}

IOReturn NVAccel::releaseHardwareSurface(uint64_t surfaceHandle) {
    if (fActiveSurfaces > 0) {
        fActiveSurfaces--;
    }
    return kIOReturnSuccess;
}

IOReturn NVAccel::synchronizeSurface(uint64_t surfaceHandle) {
    /* Flush GPU memory barrier */
    OSSynchronizeIO();
    return kIOReturnSuccess;
}

void NVAccel::stop(IOService* provider) {
    IOLog("NVAccel: Stopping accelerator service\n");
    super::stop(provider);
}
