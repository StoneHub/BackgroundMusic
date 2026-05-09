// This file is part of Background Music.

// Unit Include
#include "BGM_RouteMixer.h"

// BGMDriver Includes
#include "BGM_Types.h"

// XCTest Includes
#import <XCTest/XCTest.h>


@interface BGM_RouteMixerTests : XCTestCase

@end

@implementation BGM_RouteMixerTests

- (void)testBeginCycleClearsAlternateBuffer {
    Float32 client[] = { 0.25f, 0.5f, 0.25f, 0.5f };
    Float32 output[] = { 1.0f, 1.0f, 1.0f, 1.0f };

    BGM_RouteMixer mixer;
    mixer.BeginCycle(128.0, 2);
    mixer.AddClientAudio(kBGMOutputRoute_Alternate, 2, client);
    mixer.BeginCycle(256.0, 2);
    mixer.CopyRouteAudio(kBGMOutputRoute_Alternate, 2, output);

    XCTAssertEqual(output[0], 0.0f);
    XCTAssertEqual(output[1], 0.0f);
    XCTAssertEqual(output[2], 0.0f);
    XCTAssertEqual(output[3], 0.0f);
}

- (void)testAddClientAudioSumsStereoClients {
    Float32 clientA[] = { 0.25f, 0.5f, 0.25f, 0.5f };
    Float32 clientB[] = { 0.10f, 0.2f, 0.10f, 0.2f };
    Float32 output[] = { 0, 0, 0, 0 };

    BGM_RouteMixer mixer;
    mixer.BeginCycle(128.0, 2);
    mixer.AddClientAudio(kBGMOutputRoute_Alternate, 2, clientA);
    mixer.AddClientAudio(kBGMOutputRoute_Alternate, 2, clientB);
    mixer.CopyRouteAudio(kBGMOutputRoute_Alternate, 2, output);

    XCTAssertEqualWithAccuracy(output[0], 0.35f, 0.0001f);
    XCTAssertEqualWithAccuracy(output[1], 0.70f, 0.0001f);
    XCTAssertEqualWithAccuracy(output[2], 0.35f, 0.0001f);
    XCTAssertEqualWithAccuracy(output[3], 0.70f, 0.0001f);
}

- (void)testCopyRouteAudioReturnsSilenceWhenRouteHasNoAudio {
    Float32 output[] = { 1.0f, 1.0f, 1.0f, 1.0f };

    BGM_RouteMixer mixer;
    mixer.BeginCycle(128.0, 2);
    mixer.CopyRouteAudio(kBGMOutputRoute_Alternate, 2, output);

    XCTAssertEqual(output[0], 0.0f);
    XCTAssertEqual(output[1], 0.0f);
    XCTAssertEqual(output[2], 0.0f);
    XCTAssertEqual(output[3], 0.0f);
}

@end
