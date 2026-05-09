// This file is part of Background Music.

#ifndef __BGMDriver__BGM_RouteMixer__
#define __BGMDriver__BGM_RouteMixer__

// BGMDriver Includes
#include "BGM_Types.h"

// STL Includes
#include <array>

// System Includes
#include <CoreAudio/AudioServerPlugIn.h>


class BGM_RouteMixer
{

public:
    void    BeginCycle(Float64 inSampleTime, UInt32 inFrameCount);
    void    AddClientAudio(UInt32 inRouteID, UInt32 inFrameCount, const Float32* inStereoInterleavedBuffer);
    void    CopyRouteAudio(UInt32 inRouteID, UInt32 inFrameCount, Float32* outStereoInterleavedBuffer) const;
    bool    HasAudioForRoute(UInt32 inRouteID) const;

private:
    enum
    {
        kMaxFrames = 16384,
        kChannels = 2
    };

    UInt32  ClampFrameCount(UInt32 inFrameCount) const;

    Float64 mSampleTime = 0.0;
    UInt32  mFrameCount = 0;
    bool    mCycleStarted = false;
    bool    mHasAlternateRouteAudio = false;
    std::array<Float32, kMaxFrames * kChannels> mAlternateRouteBuffer {};

};

#endif /* __BGMDriver__BGM_RouteMixer__ */
