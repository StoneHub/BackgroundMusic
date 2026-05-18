// This file is part of Background Music.

#import "BGMUserDefaults.h"
#import "BGM_Types.h"
#import "BGMAppVolumes.h"

#import <XCTest/XCTest.h>


@interface BGMAppVolumesTests : XCTestCase
@end

@implementation BGMAppVolumesTests

- (void) testOutputRoutePopupBuildsDetachedMenuWithSelectableItems {
    BGMAVM_OutputRoutePopup* popup = [[BGMAVM_OutputRoutePopup alloc] initWithFrame:NSMakeRect(0, 0, 100, 22)
                                                                           pullsDown:NO];
    [popup addItemWithTitle:@"Default Output"];
    popup.lastItem.tag = kAudioObjectUnknown;

    NSDictionary* device = @{
        @"name": @"Studio Display Speakers",
        @"uid": @"test.output.uid",
        @"deviceID": @123
    };
    [popup addItemWithTitle:@"Studio Display Speakers"];
    popup.lastItem.representedObject = device;
    [popup selectItemAtIndex:1];

    SEL selector = NSSelectorFromString(@"outputRouteMenuForTracking");
    NSMenu* (*send)(id, SEL) = (NSMenu* (*)(id, SEL))[popup methodForSelector:selector];
    NSMenu* routeMenu = send(popup, selector);

    XCTAssertEqual(routeMenu.numberOfItems, 2);
    XCTAssertEqual([routeMenu itemAtIndex:0].target, popup);
    XCTAssertEqual([routeMenu itemAtIndex:0].action, NSSelectorFromString(@"outputRouteMenuItemSelected:"));
    XCTAssertEqual([routeMenu itemAtIndex:0].tag, kAudioObjectUnknown);
    XCTAssertEqual([routeMenu itemAtIndex:1].representedObject, device);
    XCTAssertEqual([routeMenu itemAtIndex:1].state, NSControlStateValueOn);
}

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
