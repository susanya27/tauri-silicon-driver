/*
 * Tauri Silicon Driver - IOAccelerator & IOSurface Hardware Bridge
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#ifndef NVACCEL_HPP
#define NVACCEL_HPP

#include <IOKit/IOService.h>
#include <IOKit/IOUserClient.h>
#include "../NVRM/NVRM.hpp"

class NVAccel : public IOService {
    OSDeclareDefaultStructors(NVAccel);

private:
    NVRM*                   fParentRm;
    uint32_t                fActiveSurfaces;
    uint32_t                fAllocatedVramMb;

public:
    virtual bool init(OSDictionary* dictionary = 0) override;
    virtual bool start(IOService* provider) override;
    virtual void stop(IOService* provider) override;

    /* Hardware 2D/3D Acceleration Interfaces */
    IOReturn allocateHardwareSurface(uint32_t width, uint32_t height, uint32_t pixelFormat, uint64_t* surfaceHandle);
    IOReturn releaseHardwareSurface(uint64_t surfaceHandle);
    IOReturn synchronizeSurface(uint64_t surfaceHandle);

    /* Telemetry for tauri-smi */
    uint32_t getActiveSurfaceCount() const { return fActiveSurfaces; }
    uint32_t getAllocatedVramMb() const { return fAllocatedVramMb; }
};

#endif /* NVACCEL_HPP */
