// This file is part of Background Music.

// Self Include
#include "BGM_RouteMixer.h"

// STL Includes
#include <algorithm>
#include <cstring>


void    BGM_RouteMixer::BeginCycle(Float64 inSampleTime, UInt32 inFrameCount)
{
    UInt32 theFrameCount = ClampFrameCount(inFrameCount);
    if(mCycleStarted && mSampleTime == inSampleTime && mFrameCount == theFrameCount)
    {
        return;
    }

    mSampleTime = inSampleTime;
    mFrameCount = theFrameCount;
    mCycleStarted = true;
    mHasAlternateRouteAudio = false;
    std::fill(mAlternateRouteBuffer.begin(),
              mAlternateRouteBuffer.begin() + (mFrameCount * kChannels),
              0.0f);
}

void    BGM_RouteMixer::AddClientAudio(UInt32 inRouteID,
                                       UInt32 inFrameCount,
                                       const Float32* inStereoInterleavedBuffer)
{
    if(inRouteID != kBGMOutputRoute_Alternate || inStereoInterleavedBuffer == nullptr)
    {
        return;
    }

    UInt32 theFrameCount = ClampFrameCount(inFrameCount);
    UInt32 theSampleCount = theFrameCount * kChannels;
    for(UInt32 i = 0; i < theSampleCount; i++)
    {
        mAlternateRouteBuffer[i] += inStereoInterleavedBuffer[i];
    }

    mHasAlternateRouteAudio = true;
}

void    BGM_RouteMixer::CopyRouteAudio(UInt32 inRouteID,
                                       UInt32 inFrameCount,
                                       Float32* outStereoInterleavedBuffer) const
{
    if(outStereoInterleavedBuffer == nullptr)
    {
        return;
    }

    UInt32 theFrameCount = ClampFrameCount(inFrameCount);
    UInt32 theByteCount = theFrameCount * kChannels * sizeof(Float32);

    if(inRouteID == kBGMOutputRoute_Alternate && mHasAlternateRouteAudio)
    {
        memcpy(outStereoInterleavedBuffer, mAlternateRouteBuffer.data(), theByteCount);
    }
    else
    {
        memset(outStereoInterleavedBuffer, 0, theByteCount);
    }
}

bool    BGM_RouteMixer::HasAudioForRoute(UInt32 inRouteID) const
{
    return inRouteID == kBGMOutputRoute_Alternate && mHasAlternateRouteAudio;
}

UInt32  BGM_RouteMixer::ClampFrameCount(UInt32 inFrameCount) const
{
    return std::min(inFrameCount, static_cast<UInt32>(kMaxFrames));
}
