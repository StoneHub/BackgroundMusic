// This file is part of Background Music.

// Self Include
#include "BGM_RouteDevice.h"

// Local Includes
#include "BGM_Device.h"
#include "BGM_PlugIn.h"

// PublicUtility Includes
#include "CADebugMacros.h"
#include "CADispatchQueue.h"
#include "CAException.h"
#include "CAHostTimeBase.h"
#include "CAPropertyAddress.h"

// System Includes
#include <string.h>


#pragma clang assume_nonnull begin

static const Float64 kSampleRate = 44100.0;
static const UInt32 kZeroTimeStampPeriod = 10000;

pthread_once_t      BGM_RouteDevice::sStaticInitializer = PTHREAD_ONCE_INIT;
BGM_RouteDevice*    BGM_RouteDevice::sInstance = nullptr;

BGM_RouteDevice&    BGM_RouteDevice::GetInstance()
{
    pthread_once(&sStaticInitializer, StaticInitializer);
    return *sInstance;
}

void    BGM_RouteDevice::StaticInitializer()
{
    try
    {
        sInstance = new BGM_RouteDevice;
        sInstance->Activate();
    }
    catch(...)
    {
        DebugMsg("BGM_RouteDevice::StaticInitializer: Failed to create the device");
        delete sInstance;
        sInstance = nullptr;
    }
}

BGM_RouteDevice::BGM_RouteDevice()
:
    BGM_AbstractDevice(kObjectID_Device_AlternateRoute, kAudioObjectPlugInObject),
    mStateMutex("Route Device State"),
    mIOMutex("Route Device IO"),
    mInputStream(kObjectID_Stream_Input_AlternateRoute,
                 kObjectID_Device_AlternateRoute,
                 false,
                 kSampleRate)
{
}

BGM_RouteDevice::~BGM_RouteDevice()
{
}

void    BGM_RouteDevice::Activate()
{
    CAMutex::Locker theStateLocker(mStateMutex);

    if(!IsActive())
    {
        mInputStream.Activate();
        BGM_AbstractDevice::Activate();
        mHostTicksPerFrame = CAHostTimeBase::GetFrequency() / kSampleRate;
    }
}

void    BGM_RouteDevice::Deactivate()
{
    CAMutex::Locker theStateLocker(mStateMutex);
    CAMutex::Locker theIOLocker(mIOMutex);

    mInputStream.Deactivate();
    BGM_AbstractDevice::Deactivate();
}

bool    BGM_RouteDevice::HasProperty(AudioObjectID inObjectID,
                                     pid_t inClientPID,
                                     const AudioObjectPropertyAddress& inAddress) const
{
    if(inObjectID == mInputStream.GetObjectID())
    {
        return mInputStream.HasProperty(inObjectID, inClientPID, inAddress);
    }

    switch(inAddress.mSelector)
    {
        case kAudioObjectPropertyOwnedObjects:
        case kAudioDevicePropertyDeviceCanBeDefaultDevice:
        case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice:
        case kAudioDevicePropertyIsHidden:
            return true;

        default:
            return BGM_AbstractDevice::HasProperty(inObjectID, inClientPID, inAddress);
    }
}

bool    BGM_RouteDevice::IsPropertySettable(AudioObjectID inObjectID,
                                            pid_t inClientPID,
                                            const AudioObjectPropertyAddress& inAddress) const
{
    if(inObjectID == mInputStream.GetObjectID())
    {
        return mInputStream.IsPropertySettable(inObjectID, inClientPID, inAddress);
    }

    return BGM_AbstractDevice::IsPropertySettable(inObjectID, inClientPID, inAddress);
}

UInt32  BGM_RouteDevice::GetPropertyDataSize(AudioObjectID inObjectID,
                                             pid_t inClientPID,
                                             const AudioObjectPropertyAddress& inAddress,
                                             UInt32 inQualifierDataSize,
                                             const void* __nullable inQualifierData) const
{
    if(inObjectID == mInputStream.GetObjectID())
    {
        return mInputStream.GetPropertyDataSize(inObjectID,
                                                inClientPID,
                                                inAddress,
                                                inQualifierDataSize,
                                                inQualifierData);
    }

    switch(inAddress.mSelector)
    {
        case kAudioObjectPropertyOwnedObjects:
            return (inAddress.mScope == kAudioObjectPropertyScopeOutput)
                    ? 0
                    : sizeof(AudioObjectID);

        case kAudioDevicePropertyStreams:
            return (inAddress.mScope == kAudioObjectPropertyScopeOutput)
                    ? 0
                    : sizeof(AudioObjectID);

        case kAudioDevicePropertyAvailableNominalSampleRates:
            return sizeof(AudioValueRange);

        default:
            return BGM_AbstractDevice::GetPropertyDataSize(inObjectID,
                                                           inClientPID,
                                                           inAddress,
                                                           inQualifierDataSize,
                                                           inQualifierData);
    }
}

void    BGM_RouteDevice::GetPropertyData(AudioObjectID inObjectID,
                                         pid_t inClientPID,
                                         const AudioObjectPropertyAddress& inAddress,
                                         UInt32 inQualifierDataSize,
                                         const void* __nullable inQualifierData,
                                         UInt32 inDataSize,
                                         UInt32& outDataSize,
                                         void* outData) const
{
    if(inObjectID == mInputStream.GetObjectID())
    {
        return mInputStream.GetPropertyData(inObjectID,
                                            inClientPID,
                                            inAddress,
                                            inQualifierDataSize,
                                            inQualifierData,
                                            inDataSize,
                                            outDataSize,
                                            outData);
    }

    switch(inAddress.mSelector)
    {
        case kAudioObjectPropertyName:
            ThrowIf(inDataSize < sizeof(CFStringRef),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: name size too small");
            *reinterpret_cast<CFStringRef*>(outData) = CFSTR(kRouteDeviceName);
            outDataSize = sizeof(CFStringRef);
            break;

        case kAudioObjectPropertyManufacturer:
            ThrowIf(inDataSize < sizeof(CFStringRef),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: manufacturer size too small");
            *reinterpret_cast<CFStringRef*>(outData) = CFSTR("Background Music contributors");
            outDataSize = sizeof(CFStringRef);
            break;

        case kAudioDevicePropertyDeviceUID:
            ThrowIf(inDataSize < sizeof(CFStringRef),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: uid size too small");
            *reinterpret_cast<CFStringRef*>(outData) = CFSTR(kBGMDeviceUID_AlternateRoute);
            outDataSize = sizeof(CFStringRef);
            break;

        case kAudioDevicePropertyModelUID:
            ThrowIf(inDataSize < sizeof(CFStringRef),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: model uid size too small");
            *reinterpret_cast<CFStringRef*>(outData) = CFSTR(kBGMDeviceModelUID_AlternateRoute);
            outDataSize = sizeof(CFStringRef);
            break;

        case kAudioObjectPropertyOwnedObjects:
        case kAudioDevicePropertyStreams:
            if(inDataSize >= sizeof(AudioObjectID) &&
               inAddress.mScope != kAudioObjectPropertyScopeOutput)
            {
                reinterpret_cast<AudioObjectID*>(outData)[0] = mInputStream.GetObjectID();
                outDataSize = sizeof(AudioObjectID);
            }
            else
            {
                outDataSize = 0;
            }
            break;

        case kAudioDevicePropertyDeviceCanBeDefaultDevice:
        case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice:
            ThrowIf(inDataSize < sizeof(UInt32),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: default-device size too small");
            *reinterpret_cast<UInt32*>(outData) = 0;
            outDataSize = sizeof(UInt32);
            break;

        case kAudioDevicePropertyIsHidden:
            ThrowIf(inDataSize < sizeof(UInt32),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: hidden size too small");
            *reinterpret_cast<UInt32*>(outData) = 1;
            outDataSize = sizeof(UInt32);
            break;

        case kAudioDevicePropertyDeviceIsRunning:
            ThrowIf(inDataSize < sizeof(UInt32),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: running size too small");
            *reinterpret_cast<UInt32*>(outData) = mClientsDoingIO > 0 ? 1 : 0;
            outDataSize = sizeof(UInt32);
            break;

        case kAudioDevicePropertyNominalSampleRate:
            ThrowIf(inDataSize < sizeof(Float64),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: sample rate size too small");
            *reinterpret_cast<Float64*>(outData) = kSampleRate;
            outDataSize = sizeof(Float64);
            break;

        case kAudioDevicePropertyAvailableNominalSampleRates:
            if(inDataSize >= sizeof(AudioValueRange))
            {
                reinterpret_cast<AudioValueRange*>(outData)[0].mMinimum = kSampleRate;
                reinterpret_cast<AudioValueRange*>(outData)[0].mMaximum = kSampleRate;
                outDataSize = sizeof(AudioValueRange);
            }
            else
            {
                outDataSize = 0;
            }
            break;

        case kAudioDevicePropertyZeroTimeStampPeriod:
            ThrowIf(inDataSize < sizeof(UInt32),
                    CAException(kAudioHardwareBadPropertySizeError),
                    "BGM_RouteDevice::GetPropertyData: timestamp period size too small");
            *reinterpret_cast<UInt32*>(outData) = kZeroTimeStampPeriod;
            outDataSize = sizeof(UInt32);
            break;

        default:
            BGM_AbstractDevice::GetPropertyData(inObjectID,
                                                inClientPID,
                                                inAddress,
                                                inQualifierDataSize,
                                                inQualifierData,
                                                inDataSize,
                                                outDataSize,
                                                outData);
            break;
    }
}

void    BGM_RouteDevice::SetPropertyData(AudioObjectID inObjectID,
                                         pid_t inClientPID,
                                         const AudioObjectPropertyAddress& inAddress,
                                         UInt32 inQualifierDataSize,
                                         const void* __nullable inQualifierData,
                                         UInt32 inDataSize,
                                         const void* inData)
{
    if(inObjectID == mInputStream.GetObjectID())
    {
        mInputStream.SetPropertyData(inObjectID,
                                     inClientPID,
                                     inAddress,
                                     inQualifierDataSize,
                                     inQualifierData,
                                     inDataSize,
                                     inData);
    }
    else
    {
        BGM_AbstractDevice::SetPropertyData(inObjectID,
                                            inClientPID,
                                            inAddress,
                                            inQualifierDataSize,
                                            inQualifierData,
                                            inDataSize,
                                            inData);
    }
}

void    BGM_RouteDevice::StartIO(UInt32 inClientID)
{
    #pragma unused(inClientID)

    CAMutex::Locker theStateLocker(mStateMutex);

    if(mClientsDoingIO == 0)
    {
        mNumberTimeStamps = 0;
        mAnchorHostTime = CAHostTimeBase::GetTheCurrentTime();

        CADispatchQueue::GetGlobalSerialQueue().Dispatch(false, ^{
            AudioObjectPropertyAddress theChangedProperty[] = {
                CAPropertyAddress(kAudioDevicePropertyDeviceIsRunning)
            };
            BGM_PlugIn::Host_PropertiesChanged(kObjectID_Device_AlternateRoute,
                                               1,
                                               theChangedProperty);
        });
    }

    mClientsDoingIO++;
}

void    BGM_RouteDevice::StopIO(UInt32 inClientID)
{
    #pragma unused(inClientID)

    CAMutex::Locker theStateLocker(mStateMutex);

    ThrowIf(mClientsDoingIO == 0,
            CAException(kAudioHardwareIllegalOperationError),
            "BGM_RouteDevice::StopIO: Underflowed mClientsDoingIO");

    mClientsDoingIO--;

    if(mClientsDoingIO == 0)
    {
        CADispatchQueue::GetGlobalSerialQueue().Dispatch(false, ^{
            AudioObjectPropertyAddress theChangedProperty[] = {
                CAPropertyAddress(kAudioDevicePropertyDeviceIsRunning)
            };
            BGM_PlugIn::Host_PropertiesChanged(kObjectID_Device_AlternateRoute,
                                               1,
                                               theChangedProperty);
        });
    }
}

void    BGM_RouteDevice::GetZeroTimeStamp(Float64& outSampleTime,
                                          UInt64& outHostTime,
                                          UInt64& outSeed)
{
    CAMutex::Locker theIOLocker(mIOMutex);

    UInt64 theCurrentHostTime = CAHostTimeBase::GetTheCurrentTime();
    Float64 theHostTicksPerPeriod = mHostTicksPerFrame * static_cast<Float64>(kZeroTimeStampPeriod);
    Float64 theHostTickOffset = static_cast<Float64>(mNumberTimeStamps + 1) * theHostTicksPerPeriod;
    UInt64 theNextHostTime = mAnchorHostTime + static_cast<UInt64>(theHostTickOffset);

    if(theNextHostTime <= theCurrentHostTime)
    {
        mNumberTimeStamps++;
    }

    Float64 theHostTicksSinceAnchor =
            static_cast<Float64>(mNumberTimeStamps) * theHostTicksPerPeriod;

    outSampleTime =
            static_cast<Float64>(mNumberTimeStamps) * static_cast<Float64>(kZeroTimeStampPeriod);
    outHostTime = static_cast<UInt64>(static_cast<Float64>(mAnchorHostTime) +
                                      theHostTicksSinceAnchor);
    outSeed = 1;
}

void    BGM_RouteDevice::WillDoIOOperation(UInt32 inOperationID,
                                           bool& outWillDo,
                                           bool& outWillDoInPlace) const
{
    outWillDo = inOperationID == kAudioServerPlugInIOOperationReadInput;
    outWillDoInPlace = true;
}

void    BGM_RouteDevice::DoIOOperation(AudioObjectID inStreamObjectID,
                                       UInt32 inClientID,
                                       UInt32 inOperationID,
                                       UInt32 inIOBufferFrameSize,
                                       const AudioServerPlugInIOCycleInfo& inIOCycleInfo,
                                       void* ioMainBuffer,
                                       void* __nullable ioSecondaryBuffer)
{
    #pragma unused(inClientID, inIOCycleInfo, ioSecondaryBuffer)

    if(inOperationID != kAudioServerPlugInIOOperationReadInput)
    {
        return;
    }

    ThrowIf(inStreamObjectID != mInputStream.GetObjectID(),
            CAException(kAudioHardwareBadObjectError),
            "BGM_RouteDevice::DoIOOperation: bad stream object ID");

    BGM_Device::GetInstance().CopyRouteOutputData(kBGMOutputRoute_Alternate,
                                                  inIOBufferFrameSize,
                                                  ioMainBuffer);
}

#pragma clang assume_nonnull end
