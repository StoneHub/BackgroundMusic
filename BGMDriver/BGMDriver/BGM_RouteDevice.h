// This file is part of Background Music.

#ifndef BGMDriver__BGM_RouteDevice
#define BGMDriver__BGM_RouteDevice

// SuperClass Includes
#include "BGM_AbstractDevice.h"

// Local Includes
#include "BGM_Stream.h"
#include "BGM_Types.h"

// PublicUtility Includes
#include "CAMutex.h"

// System Includes
#include <pthread.h>


#pragma clang assume_nonnull begin

class BGM_RouteDevice
:
    public BGM_AbstractDevice
{

#pragma mark Construction/Destruction

public:
    static BGM_RouteDevice&     GetInstance();

private:
    static void                 StaticInitializer();

protected:
                                BGM_RouteDevice();
    virtual                     ~BGM_RouteDevice();

public:
    virtual void                Activate();
    virtual void                Deactivate();

#pragma mark Property Operations

public:
    bool                        HasProperty(AudioObjectID inObjectID,
                                            pid_t inClientPID,
                                            const AudioObjectPropertyAddress& inAddress) const;
    bool                        IsPropertySettable(AudioObjectID inObjectID,
                                                   pid_t inClientPID,
                                                   const AudioObjectPropertyAddress& inAddress) const;
    UInt32                      GetPropertyDataSize(AudioObjectID inObjectID,
                                                    pid_t inClientPID,
                                                    const AudioObjectPropertyAddress& inAddress,
                                                    UInt32 inQualifierDataSize,
                                                    const void* __nullable inQualifierData) const;
    void                        GetPropertyData(AudioObjectID inObjectID,
                                                pid_t inClientPID,
                                                const AudioObjectPropertyAddress& inAddress,
                                                UInt32 inQualifierDataSize,
                                                const void* __nullable inQualifierData,
                                                UInt32 inDataSize,
                                                UInt32& outDataSize,
                                                void* outData) const;
    void                        SetPropertyData(AudioObjectID inObjectID,
                                                pid_t inClientPID,
                                                const AudioObjectPropertyAddress& inAddress,
                                                UInt32 inQualifierDataSize,
                                                const void* __nullable inQualifierData,
                                                UInt32 inDataSize,
                                                const void* inData);

#pragma mark IO Operations

public:
    void                        StartIO(UInt32 inClientID);
    void                        StopIO(UInt32 inClientID);

    void                        GetZeroTimeStamp(Float64& outSampleTime,
                                                 UInt64& outHostTime,
                                                 UInt64& outSeed);
    void                        WillDoIOOperation(UInt32 inOperationID,
                                                  bool& outWillDo,
                                                  bool& outWillDoInPlace) const;
    void                        BeginIOOperation(UInt32,
                                                 UInt32,
                                                 const AudioServerPlugInIOCycleInfo&,
                                                 UInt32)
                                    { };
    void                        DoIOOperation(AudioObjectID inStreamObjectID,
                                              UInt32 inClientID,
                                              UInt32 inOperationID,
                                              UInt32 inIOBufferFrameSize,
                                              const AudioServerPlugInIOCycleInfo& inIOCycleInfo,
                                              void* ioMainBuffer,
                                              void* __nullable ioSecondaryBuffer);
    void                        EndIOOperation(UInt32,
                                               UInt32,
                                               const AudioServerPlugInIOCycleInfo&,
                                               UInt32)
                                    { };

#pragma mark Implementation

public:
    CFStringRef                 CopyDeviceUID() const
                                    { return CFSTR(kBGMDeviceUID_AlternateRoute); };

    void                        AddClient(const AudioServerPlugInClientInfo*)
                                    { };
    void                        RemoveClient(const AudioServerPlugInClientInfo*)
                                    { };
    void                        PerformConfigChange(UInt64,
                                                    void* __nullable)
                                    { };
    void                        AbortConfigChange(UInt64,
                                                  void* __nullable)
                                    { };

private:
    static pthread_once_t       sStaticInitializer;
    static BGM_RouteDevice*     sInstance;

    #define kRouteDeviceName    "Background Music (Alternate Route)"

    CAMutex                     mStateMutex;
    CAMutex                     mIOMutex;

    BGM_Stream                  mInputStream;

    UInt32                      mClientsDoingIO = 0;
    Float64                     mHostTicksPerFrame = 0.0;
    UInt64                      mNumberTimeStamps = 0;
    UInt64                      mAnchorHostTime = 0;
};

#pragma clang assume_nonnull end

#endif /* BGMDriver__BGM_RouteDevice */
