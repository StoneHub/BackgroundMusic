// This file is part of Background Music.

#import "BGMRoutePlayThroughManager.h"

// Local Includes
#import "BGMAudioDevice.h"
#import "BGMPlayThrough.h"
#import "BGM_Types.h"

// PublicUtility Includes
#import "CAException.h"

// STL Includes
#import <map>
#import <memory>


#pragma clang assume_nonnull begin

@interface BGMRoutePlayThroughManager ()
- (BGMAudioDevice) inputDeviceForRoute:(UInt32)routeID;
- (AudioObjectID) inputStreamObjectIDForRoute:(UInt32)routeID;
@end

@implementation BGMRoutePlayThroughManager {
    BGMBackgroundMusicDevice* bgmDevice;
    std::map<UInt32, std::unique_ptr<BGMPlayThrough>> playThroughs;
    std::map<UInt32, AudioObjectID> outputDevicesByRoute;
}

- (void) setBGMDevice:(BGMBackgroundMusicDevice*)inBGMDevice {
    bgmDevice = inBGMDevice;
}

- (NSError* __nullable) setOutputDevice:(AudioObjectID)deviceID
                                forRoute:(UInt32)routeID {
    if (!bgmDevice) {
        return [NSError errorWithDomain:@kBGMAppBundleID
                                   code:kAudioHardwareBadDeviceError
                               userInfo:nil];
    }

    try {
        BGMAudioDevice inputDevice = [self inputDeviceForRoute:routeID];
        BGMAudioDevice outputDevice(deviceID);
        AudioObjectID inputStreamObjectID = [self inputStreamObjectIDForRoute:routeID];

        auto playThrough = playThroughs.find(routeID);
        if (playThrough == playThroughs.end()) {
            std::unique_ptr<BGMPlayThrough> newPlayThrough(
                    new BGMPlayThrough(inputDevice, outputDevice));
            newPlayThrough->SetInputStreamObjectID(inputStreamObjectID);
            newPlayThrough->Activate();
            playThroughs[routeID] = std::move(newPlayThrough);
        } else {
            playThrough->second->Deactivate();
            playThrough->second->SetDevices(&inputDevice, &outputDevice);
            playThrough->second->SetInputStreamObjectID(inputStreamObjectID);
            playThrough->second->Activate();
        }

        outputDevicesByRoute[routeID] = deviceID;
    } catch (const CAException& e) {
        return [NSError errorWithDomain:@kBGMAppBundleID code:e.GetError() userInfo:nil];
    } catch (...) {
        return [NSError errorWithDomain:@kBGMAppBundleID
                                   code:kAudioHardwareUnspecifiedError
                               userInfo:nil];
    }

    return nil;
}

- (void) startRoute:(UInt32)routeID {
    auto playThrough = playThroughs.find(routeID);
    if (playThrough != playThroughs.end()) {
        playThrough->second->Start();
    }
}

- (OSStatus) waitForRouteToStart:(UInt32)routeID {
    auto playThrough = playThroughs.find(routeID);
    if (playThrough == playThroughs.end()) {
        return kAudioHardwareBadDeviceError;
    }

    return playThrough->second->WaitForOutputDeviceToStart();
}

- (void) stopRouteIfIdle:(UInt32)routeID {
    auto playThrough = playThroughs.find(routeID);
    if (playThrough != playThroughs.end()) {
        playThrough->second->StopIfIdle();
    }
}

- (void) deactivateRoute:(UInt32)routeID {
    auto playThrough = playThroughs.find(routeID);
    if (playThrough != playThroughs.end()) {
        playThrough->second->Deactivate();
    }
}

- (AudioObjectID) outputDeviceIDForRoute:(UInt32)routeID {
    auto outputDevice = outputDevicesByRoute.find(routeID);
    return outputDevice == outputDevicesByRoute.end() ? kAudioObjectUnknown : outputDevice->second;
}

- (BGMAudioDevice) inputDeviceForRoute:(UInt32)routeID {
    return routeID == kBGMOutputRoute_Alternate
            ? BGMAudioDevice(CFSTR(kBGMDeviceUID_AlternateRoute))
            : *bgmDevice;
}

- (AudioObjectID) inputStreamObjectIDForRoute:(UInt32)routeID {
    return routeID == kBGMOutputRoute_Alternate
            ? kObjectID_Stream_Input_AlternateRoute
            : kObjectID_Stream_Input;
}

@end

#pragma clang assume_nonnull end
