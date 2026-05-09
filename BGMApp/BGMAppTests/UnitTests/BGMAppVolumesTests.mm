// This file is part of Background Music.

#import "BGMUserDefaults.h"
#import "BGM_Types.h"

#import <XCTest/XCTest.h>


@interface BGMAppVolumesTests : XCTestCase
@end

@implementation BGMAppVolumesTests

- (void) testPersistsAppOutputRouteByBundleID {
    BGMUserDefaults* defaults = [[BGMUserDefaults alloc] initWithDefaults:nil];

    [defaults setOutputRoute:kBGMOutputRoute_Alternate
              outputDeviceUID:@"test.bluetooth.uid"
                  forBundleID:@"com.spotify.client"];

    XCTAssertEqualObjects((@{
        @"com.spotify.client": @{
            @"routeID": @1,
            @"outputDeviceUID": @"test.bluetooth.uid"
        }
    }), [defaults appOutputRoutes]);
}

- (void) testRemovesPersistedAppOutputRouteByBundleID {
    BGMUserDefaults* defaults = [[BGMUserDefaults alloc] initWithDefaults:nil];

    [defaults setOutputRoute:kBGMOutputRoute_Alternate
              outputDeviceUID:@"test.bluetooth.uid"
                  forBundleID:@"com.spotify.client"];
    [defaults removeOutputRouteForBundleID:@"com.spotify.client"];

    XCTAssertEqualObjects(@{}, [defaults appOutputRoutes]);
}

@end
