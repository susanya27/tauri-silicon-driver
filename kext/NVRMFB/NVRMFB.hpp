/*
 * Tauri Silicon Driver - Framebuffer & Dynamic EDID Controller
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#ifndef NVRMFB_HPP
#define NVRMFB_HPP

#include <IOKit/graphics/IOFramebuffer.h>
#include "../NVRM/NVRM.hpp"

class NVRMFB : public IOFramebuffer {
    OSDeclareDefaultStructors(NVRMFB);

private:
    NVRM*                   fParentRm;
    IOMemoryMap*            fFramebufferMap;
    void*                   fFbBaseVirtual;
    IOPhysicalAddress       fFbBasePhysical;
    size_t                  fFbSize;
    
    uint32_t                fCurrentWidth;
    uint32_t                fCurrentHeight;
    uint32_t                fCurrentRefreshRateHz;
    uint8_t                 fEdidData[128];
    bool                    fEdidValid;

    bool parseDisplayEdid();
    bool configureDisplayTimings(uint32_t width, uint32_t height, uint32_t refreshHz);

public:
    virtual bool init(OSDictionary* dictionary = 0) override;
    virtual bool start(IOService* provider) override;
    virtual void stop(IOService* provider) override;

    virtual IOReturn enableController(void) override;
    virtual IODeviceMemory* getApertureRange(IOPixelAperture aperture) override;
    virtual const char* getPixelFormats(void) override;
    
    virtual UInt32 getDisplayModeCount(void) override;
    virtual IOReturn getDisplayModes(IODisplayModeID* allModes) override;
    virtual IOReturn getInformationForDisplayMode(IODisplayModeID mode, IODisplayModeInformation* info) override;
    virtual IOReturn getCurrentDisplayMode(IODisplayModeID* mode, IOIndex* depth) override;
    virtual IOReturn setDisplayMode(IODisplayModeID mode, IOIndex depth) override;

    virtual IOReturn getPixelInformation(IODisplayModeID displayMode, IOIndex depth,
                                         IOPixelAperture aperture,
                                         IOPixelInformation* pixelInfo) override;
    virtual IOReturn getAttributeForConnection(IOIndex connectIndex, IOSelect attribute, uintptr_t* value) override;
};

#endif /* NVRMFB_HPP */
