// This file is part of Background Music.

#import <Foundation/Foundation.h>
#import <CoreAudio/AudioHardwareBase.h>

#if defined(__cplusplus)

#import "BGMBackgroundMusicDevice.h"

#endif /* defined(__cplusplus) */


#pragma clang assume_nonnull begin

@interface BGMRoutePlayThroughManager : NSObject

#if defined(__cplusplus)
- (void) setBGMDevice:(BGMBackgroundMusicDevice*)bgmDevice;
#endif /* defined(__cplusplus) */

- (NSError* __nullable) setOutputDevice:(AudioObjectID)deviceID
                                forRoute:(UInt32)routeID;
- (void) startRoute:(UInt32)routeID;
- (OSStatus) waitForRouteToStart:(UInt32)routeID;
- (void) stopRouteIfIdle:(UInt32)routeID;
- (void) deactivateRoute:(UInt32)routeID;
- (AudioObjectID) outputDeviceIDForRoute:(UInt32)routeID;

@end

#pragma clang assume_nonnull end
