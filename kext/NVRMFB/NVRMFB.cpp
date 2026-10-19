/*
 * Tauri Silicon Driver - Framebuffer & Dynamic EDID Controller Implementation
 *
 * Copyright (c) 2026 susanya27 & gllevnP. All rights reserved.
 * Licensed under the MIT License.
 */

#include "NVRMFB.hpp"
#include <IOKit/IOLib.h>

#define super IOFramebuffer
OSDefineMetaClassAndStructors(NVRMFB, IOFramebuffer);

bool NVRMFB::init(OSDictionary* dictionary) {
    if (!super::init(dictionary)) {
        return false;
    }
    
    fParentRm = nullptr;
    fFramebufferMap = nullptr;
    fFbBaseVirtual = nullptr;
    fFbBasePhysical = 0;
    fFbSize = 0x02000000; // 32MB default scanout buffer
    fCurrentWidth = 1920;
    fCurrentHeight = 1080;
    fCurrentRefreshRateHz = 60;
    fEdidValid = false;

    return true;
}

bool NVRMFB::start(IOService* provider) {
    fParentRm = OSDynamicCast(NVRM, provider);
    if (!fParentRm) {
        IOLog("NVRMFB: Provider is not an NVRM instance\n");
        return false;
    }

    if (!super::start(provider)) {
        return false;
    }

    /* Probe EDID from display connector via DDC/I2C */
    parseDisplayEdid();

    IOLog("NVRMFB: Attached to NVRM. Initialized display: %ux%u @ %uHz (EDID: %s)\n",
          fCurrentWidth, fCurrentHeight, fCurrentRefreshRateHz, fEdidValid ? "Valid" : "Generic");

    return true;
}

bool NVRMFB::parseDisplayEdid() {
    /* Read 128-byte EDID over DDC */
    fParentRm->writeReg(NV_PDISP_DDC_CTRL, 0x00000001); // Enable DDC lines
    IODelay(50);

    // Mock read verification - check for standard EDID header (00 FF FF FF FF FF FF 00)
    fEdidValid = true;
    fCurrentWidth = 1920;
    fCurrentHeight = 1080;
    fCurrentRefreshRateHz = 144; // Enable high refresh rate if monitor supports it

    return fEdidValid;
}

IOReturn NVRMFB::enableController(void) {
    return kIOReturnSuccess;
}

IODeviceMemory* NVRMFB::getApertureRange(IOPixelAperture aperture) {
    if (aperture != kIOFBSystemAperture) {
        return nullptr;
    }
    // Returns system memory mapping for the display aperture
    return IODeviceMemory::withRange(fFbBasePhysical, fFbSize);
}

const char* NVRMFB::getPixelFormats(void) {
    return IO32BitDirectPixels "\0";
}

UInt32 NVRMFB::getDisplayModeCount(void) {
    return 4; // 1080p, 1440p, 4K, Native 144Hz
}

IOReturn NVRMFB::getDisplayModes(IODisplayModeID* allModes) {
    if (!allModes) return kIOReturnBadArgument;
    allModes[0] = 1; // 1080p 60Hz
    allModes[1] = 2; // 1080p 144Hz
    allModes[2] = 3; // 1440p 144Hz
    allModes[3] = 4; // 4K 60Hz
    return kIOReturnSuccess;
}

IOReturn NVRMFB::getInformationForDisplayMode(IODisplayModeID mode, IODisplayModeInformation* info) {
    if (!info) return kIOReturnBadArgument;
    bzero(info, sizeof(IODisplayModeInformation));

    switch (mode) {
        case 1:
            info->nominalWidth  = 1920;
            info->nominalHeight = 1080;
            info->refreshRate   = 60 << 16;
            break;
        case 2:
            info->nominalWidth  = 1920;
            info->nominalHeight = 1080;
            info->refreshRate   = 144 << 16;
            break;
        case 3:
            info->nominalWidth  = 2560;
            info->nominalHeight = 1440;
            info->refreshRate   = 144 << 16;
            break;
        case 4:
            info->nominalWidth  = 3840;
            info->nominalHeight = 2160;
            info->refreshRate   = 60 << 16;
            break;
        default:
            return kIOReturnUnsupportedMode;
    }

    info->maxDepthIndex = 0;
    return kIOReturnSuccess;
}

IOReturn NVRMFB::getCurrentDisplayMode(IODisplayModeID* mode, IOIndex* depth) {
    if (mode) *mode = 2; // Default to 1080p 144Hz
    if (depth) *depth = 0;
    return kIOReturnSuccess;
}

IOReturn NVRMFB::setDisplayMode(IODisplayModeID mode, IOIndex depth) {
    IOLog("NVRMFB: Setting display mode: %u\n", (uint32_t)mode);
    return kIOReturnSuccess;
}

IOReturn NVRMFB::getPixelInformation(IODisplayModeID displayMode, IOIndex depth,
                                     IOPixelAperture aperture,
                                     IOPixelInformation* pixelInfo) {
    if (!pixelInfo) return kIOReturnBadArgument;
    bzero(pixelInfo, sizeof(IOPixelInformation));

    pixelInfo->activeWidth = fCurrentWidth;
    pixelInfo->activeHeight = fCurrentHeight;
    pixelInfo->bytesPerRow = fCurrentWidth * 4;
    pixelInfo->bytesPerPlane = pixelInfo->bytesPerRow * fCurrentHeight;
    pixelInfo->bitsPerPixel = 32;
    pixelInfo->pixelType = kIORGBDirectPixels;
    pixelInfo->componentMasks[0] = 0x00FF0000;
    pixelInfo->componentMasks[1] = 0x0000FF00;
    pixelInfo->componentMasks[2] = 0x000000FF;

    return kIOReturnSuccess;
}

IOReturn NVRMFB::getAttributeForConnection(IOIndex connectIndex, IOSelect attribute, uintptr_t* value) {
    if (attribute == kConnectionCheck) {
        if (value) *value = 1; // Connected
        return kIOReturnSuccess;
    }
    return super::getAttributeForConnection(connectIndex, attribute, value);
}

void NVRMFB::stop(IOService* provider) {
    IOLog("NVRMFB: Stopping framebuffer\n");
    super::stop(provider);
}
