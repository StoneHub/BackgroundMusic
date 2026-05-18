// This file is part of Background Music.
//
// Background Music is free software: you can redistribute it and/or
// modify it under the terms of the GNU General Public License as
// published by the Free Software Foundation, either version 2 of the
// License, or (at your option) any later version.
//
// Background Music is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Background Music. If not, see <http://www.gnu.org/licenses/>.

//
//  BGM_DeviceTests.mm
//  BGMDriver
//
//  Copyright © 2016 Kyle Neideck
//

// Unit Include
#include "BGM_Device.h"
#include "BGM_PlugIn.h"
#include "BGM_RouteDevice.h"

// Local Includes
#include "BGM_TestUtils.h"

// BGMDriver Includes
#include "BGM_Types.h"

// PublicUtility Includes
#include "CAException.h"

// STL Includes
#include <stdexcept>


// Subclass BGM_Device to add some test-only functions.
class TestBGM_Device
:
    public BGM_Device
{

public:
    TestBGM_Device();
    ~TestBGM_Device() = default;

    void CopyRouteForTest(UInt32 routeID, UInt32 frameCount, Float32* outBuffer)
    {
        CopyRouteOutputData(routeID, frameCount, outBuffer);
    }

};

TestBGM_Device::TestBGM_Device()
:
    BGM_Device(kObjectID_Device,
               CFSTR(kDeviceName),
               CFSTR(kBGMDeviceUID),
               CFSTR(kBGMDeviceModelUID),
               kObjectID_Stream_Input,
               kAudioObjectUnknown,
               kObjectID_Stream_Output,
               kObjectID_Volume_Output_Master,
               kObjectID_Mute_Output_Master)
{
    Activate();
}


@interface BGM_DeviceTests : XCTestCase {
    TestBGM_Device* testDevice;
}

@end


@implementation BGM_DeviceTests

- (void) setUp {
    [super setUp];
    testDevice = new TestBGM_Device();
}

- (void) tearDown {
    delete testDevice;
    [super tearDown];
}

- (void) testDoIOOperation_writeMix_readInput {
    // The number of audio frames to send/receive in the IO operations.
    const int kFrameSize = 512;

    // Choose a sample time that will make the data wrap around to the start of the device's
    // internal ring buffer.
    AudioServerPlugInIOCycleInfo cycleInfo {};
    cycleInfo.mOutputTime.mSampleTime = kLoopbackRingBufferFrameSize - 25.0;

    // Generate the test input data.
    Float32 inputBuffer[kFrameSize * 2];

    for(int i = 0; i < kFrameSize * 2; i++)
    {
        inputBuffer[i] = static_cast<Float32>(i);
    }

    // Send a copy of the input buffer just in case DoIOOperation modifies the data for some reason.
    Float32 inputBufferCopy[kFrameSize * 2];
    memcpy(inputBufferCopy, inputBuffer, sizeof(inputBuffer));

    // Send the input data to the device.
    testDevice->DoIOOperation(/* inStreamObjectID = */ kObjectID_Stream_Output,
                              /* inClientID = */ 0,
                              /* inOperationID = */ kAudioServerPlugInIOOperationWriteMix,
                              /* inIOBufferFrameSize = */ kFrameSize,
                              /* inIOCycleInfo = */ cycleInfo,
                              /* ioMainBuffer = */ inputBuffer,
                              /* ioSecondaryBuffer = */ nullptr);

    // Request data from the same point in time so we get the same data back.
    cycleInfo.mInputTime.mSampleTime = kLoopbackRingBufferFrameSize - 25.0;

    // Read the data back from the device.
    Float32 outputBuffer[kFrameSize * 2];

    testDevice->DoIOOperation(/* inStreamObjectID = */ kObjectID_Stream_Output,
                              /* inClientID = */ 0,
                              /* inOperationID = */ kAudioServerPlugInIOOperationReadInput,
                              /* inIOBufferFrameSize = */ kFrameSize,
                              /* inIOCycleInfo = */ cycleInfo,
                              /* ioMainBuffer = */ outputBuffer,
                              /* ioSecondaryBuffer = */ nullptr);

    // Check the output matches the input.
    for(int i = 0; i < kFrameSize * 2; i++)
    {
        XCTAssertEqual(inputBuffer[i], outputBuffer[i]);
    }
}

- (void) testCustomPropertyMusicPlayerBundleID {
    // Convenience wrappers
    auto getBundleID = [&](UInt32 inDataSize = sizeof(CFStringRef)){
        CFStringRef bundleID = nullptr;
        UInt32 outDataSize;
        
        testDevice->GetPropertyData(/* inObjectID = */ kObjectID_Device,
                                    /* inClientPID = */ 3,
                                    /* inAddress = */ kBGMMusicPlayerBundleIDAddress,
                                    /* inQualifierDataSize = */ 0,
                                    /* inQualifierData = */ nullptr,
                                    /* inDataSize = */ inDataSize,
                                    /* outDataSize = */ outDataSize,
                                    /* outData = */ reinterpret_cast<void* __nonnull>(&bundleID));
        
        // This isn't technically required, but we're unlikely to ever want to return any more/less data from GetPropertyData.
        XCTAssertEqual(outDataSize, sizeof(CFStringRef));
        
        return (__bridge_transfer NSString*)bundleID;
    };
    
    auto setBundleID = [&](const CFStringRef* __nullable bundleID, UInt32 dataSize = sizeof(CFStringRef)){
        testDevice->SetPropertyData(/* inObjectID = */ kObjectID_Device,
                                    /* inClientPID = */ 1234,
                                    /* inAddress = */ kBGMMusicPlayerBundleIDAddress,
                                    /* inQualifierDataSize = */ 0,
                                    /* inQualifierData = */ nullptr,
                                    /* inDataSize = */ dataSize,
                                    /* inData = */ reinterpret_cast<const void* __nonnull>(bundleID));
    };
    
    // Should be set to the empty string by default.
    XCTAssertEqualObjects(getBundleID(), @"");
    
    // Should be able to set the property to an arbitrary string. (Purposefully not using CFSTR for this one just in case it
    // makes a difference.)
    CFStringRef newID = CFStringCreateWithCString(kCFAllocatorDefault, "test.bundle.ID", kCFStringEncodingUTF8);
    setBundleID(&newID);
    CFRelease(newID);
    XCTAssertEqualObjects(getBundleID(), @"test.bundle.ID");
    
    // Should be able to set the property back to the empty string.
    newID = CFSTR("");
    setBundleID(&newID);
    XCTAssertEqualObjects(getBundleID(), @"");
    
    // Arguments should be null-checked.
    BGMShouldThrow<std::runtime_error>(self, [&](){
        UInt32 outDataSize;
        testDevice->GetPropertyData(kObjectID_Device, 0, kBGMMusicPlayerBundleIDAddress, 0, nullptr,
                                    sizeof(CFStringRef), outDataSize,
                                    /* outData = */ reinterpret_cast<void* __nonnull>(NULL));
    });
    BGMShouldThrow<std::runtime_error>(self, [&](){
        setBundleID(nullptr);
    });
    
    // Invalid data should be rejected.
    BGMShouldThrow<CAException>(self, [&](){
        setBundleID((CFStringRef*)&kCFNull);
    });
    BGMShouldThrow<CAException>(self, [&](){
        CFStringRef nullRef = nullptr;
        setBundleID(&nullRef);
    });
    BGMShouldThrow<CAException>(self, [&](){
        CFArrayRef array = (__bridge_retained CFArrayRef)@[ @1, @2 ];
        setBundleID((CFStringRef*)&array);
    });
    
    // Should throw if not given enough space for the return data.
    BGMShouldThrow<CAException>(self, [&](){
        getBundleID(/* inDataSize = */ 0);
    });
    
    newID = CFSTR("bundle");
    
    // Passing more data than needed should be fine as long as it starts with a CFStringRef.
    setBundleID(&newID, sizeof(CFStringRef) * 2);
    
    // Should throw if not enough data is passed.
    BGMShouldThrow<CAException>(self, [&](){
        setBundleID(&newID, sizeof(CFStringRef) - 1);
    });
}

- (void)testCustomPropertyAppOutputRoutes_isListedAndSettable {
    XCTAssert(testDevice->HasProperty(kObjectID_Device, 0, kBGMAppOutputRoutesAddress));
    XCTAssert(testDevice->IsPropertySettable(kObjectID_Device, 0, kBGMAppOutputRoutesAddress));

    UInt32 dataSize = testDevice->GetPropertyDataSize(kObjectID_Device,
                                                      0,
                                                      kBGMAppOutputRoutesAddress,
                                                      0,
                                                      nullptr);
    XCTAssertEqual(dataSize, sizeof(CFArrayRef));
}

- (void)testCustomPropertyAppOutputRoutes_acceptsValidArray {
    NSArray* routes = @[
        @{
            @kBGMAppOutputRoutesKey_ProcessID: @1234,
            @kBGMAppOutputRoutesKey_BundleID: @"com.example.background.music.client",
            @kBGMAppOutputRoutesKey_RouteID: @(kBGMOutputRoute_Alternate)
        }
    ];
    CFArrayRef routesRef = (__bridge CFArrayRef)routes;

    XCTAssertNoThrow(testDevice->SetPropertyData(/* inObjectID = */ kObjectID_Device,
                                                 /* inClientPID = */ 1234,
                                                 /* inAddress = */ kBGMAppOutputRoutesAddress,
                                                 /* inQualifierDataSize = */ 0,
                                                 /* inQualifierData = */ nullptr,
                                                 /* inDataSize = */ sizeof(CFArrayRef),
                                                 /* inData = */ &routesRef));
}

- (void)testDoIOOperation_routedClientIsSplitFromDefaultMix {
    const int kFrameSize = 2;

    AudioServerPlugInClientInfo client1Info = {
        /* mClientID = */ 701,
        /* mProcessID = */ 1701,
        /* mIsNativeEndian = */ true,
        /* mBundleID = */ CFSTR("com.example.background.music.route.one")
    };
    AudioServerPlugInClientInfo client2Info = {
        /* mClientID = */ 702,
        /* mProcessID = */ 1702,
        /* mIsNativeEndian = */ true,
        /* mBundleID = */ CFSTR("com.example.background.music.route.two")
    };
    testDevice->AddClient(&client1Info);
    testDevice->AddClient(&client2Info);

    NSArray* routes = @[
        @{
            @kBGMAppOutputRoutesKey_ProcessID: @(client1Info.mProcessID),
            @kBGMAppOutputRoutesKey_BundleID: @"com.example.background.music.route.one",
            @kBGMAppOutputRoutesKey_RouteID: @(kBGMOutputRoute_Alternate)
        }
    ];
    CFArrayRef routesRef = (__bridge CFArrayRef)routes;
    testDevice->SetPropertyData(kObjectID_Device,
                                0,
                                kBGMAppOutputRoutesAddress,
                                0,
                                nullptr,
                                sizeof(CFArrayRef),
                                &routesRef);

    AudioServerPlugInIOCycleInfo cycleInfo {};
    cycleInfo.mOutputTime.mSampleTime = 512.0;
    cycleInfo.mInputTime.mSampleTime = 512.0;

    Float32 client1Buffer[kFrameSize * 2] = { 0.25f, 0.5f, 0.25f, 0.5f };
    Float32 client2Buffer[kFrameSize * 2] = { 0.10f, 0.2f, 0.10f, 0.2f };

    testDevice->DoIOOperation(kObjectID_Stream_Output,
                              client1Info.mClientID,
                              kAudioServerPlugInIOOperationProcessOutput,
                              kFrameSize,
                              cycleInfo,
                              client1Buffer,
                              nullptr);

    for(int i = 0; i < kFrameSize * 2; i++)
    {
        XCTAssertEqual(client1Buffer[i], 0.0f);
    }

    testDevice->DoIOOperation(kObjectID_Stream_Output,
                              client2Info.mClientID,
                              kAudioServerPlugInIOOperationProcessOutput,
                              kFrameSize,
                              cycleInfo,
                              client2Buffer,
                              nullptr);

    testDevice->DoIOOperation(kObjectID_Stream_Output,
                              0,
                              kAudioServerPlugInIOOperationWriteMix,
                              kFrameSize,
                              cycleInfo,
                              client2Buffer,
                              nullptr);

    Float32 defaultOutput[kFrameSize * 2] = {};
    testDevice->DoIOOperation(kObjectID_Stream_Output,
                              0,
                              kAudioServerPlugInIOOperationReadInput,
                              kFrameSize,
                              cycleInfo,
                              defaultOutput,
                              nullptr);

    for(int i = 0; i < kFrameSize * 2; i++)
    {
        XCTAssertEqual(defaultOutput[i], client2Buffer[i]);
    }

    Float32 alternateOutput[kFrameSize * 2] = {};
    testDevice->CopyRouteForTest(kBGMOutputRoute_Alternate, kFrameSize, alternateOutput);

    XCTAssertEqual(alternateOutput[0], 0.25f);
    XCTAssertEqual(alternateOutput[1], 0.5f);
    XCTAssertEqual(alternateOutput[2], 0.25f);
    XCTAssertEqual(alternateOutput[3], 0.5f);
}

- (void)testInputStreamsExposeOnlyDefaultLoopbackStream {
    UInt32 dataSize = testDevice->GetPropertyDataSize(kObjectID_Device,
                                                      0,
                                                      { kAudioDevicePropertyStreams,
                                                        kAudioObjectPropertyScopeInput,
                                                        kAudioObjectPropertyElementMaster },
                                                      0,
                                                      nullptr);
    XCTAssertEqual(dataSize, sizeof(AudioObjectID));

    AudioObjectID streams[1] = {};
    UInt32 outDataSize = 0;
    testDevice->GetPropertyData(kObjectID_Device,
                                0,
                                { kAudioDevicePropertyStreams,
                                  kAudioObjectPropertyScopeInput,
                                  kAudioObjectPropertyElementMaster },
                                0,
                                nullptr,
                                sizeof(streams),
                                outDataSize,
                                streams);

    XCTAssertEqual(outDataSize, sizeof(AudioObjectID));
    XCTAssertEqual(streams[0], kObjectID_Stream_Input);
}

- (void)testAlternateRouteEndpointIsSeparateInputDevice {
    BGM_RouteDevice& routeDevice = BGM_RouteDevice::GetInstance();
    routeDevice.Activate();

    UInt32 mainDataSize = testDevice->GetPropertyDataSize(kObjectID_Device,
                                                          0,
                                                          { kAudioDevicePropertyStreams,
                                                            kAudioObjectPropertyScopeInput,
                                                            kAudioObjectPropertyElementMaster },
                                                          0,
                                                          nullptr);
    XCTAssertEqual(mainDataSize, sizeof(AudioObjectID));

    UInt32 routeDataSize = routeDevice.GetPropertyDataSize(kObjectID_Device_AlternateRoute,
                                                           0,
                                                           { kAudioDevicePropertyStreams,
                                                             kAudioObjectPropertyScopeInput,
                                                             kAudioObjectPropertyElementMaster },
                                                           0,
                                                           nullptr);
    XCTAssertEqual(routeDataSize, sizeof(AudioObjectID));

    AudioObjectID routeStreams[1] = {};
    UInt32 routeOutDataSize = 0;
    routeDevice.GetPropertyData(kObjectID_Device_AlternateRoute,
                                0,
                                { kAudioDevicePropertyStreams,
                                  kAudioObjectPropertyScopeInput,
                                  kAudioObjectPropertyElementMaster },
                                0,
                                nullptr,
                                sizeof(routeStreams),
                                routeOutDataSize,
                                routeStreams);

    XCTAssertEqual(routeOutDataSize, sizeof(AudioObjectID));
    XCTAssertEqual(routeStreams[0], kObjectID_Stream_Input_AlternateRoute);
}

- (void)testPluginListsAndTranslatesAlternateRouteEndpoint {
    BGM_PlugIn& plugin = BGM_PlugIn::GetInstance();
    BGM_RouteDevice::GetInstance().Activate();

    AudioObjectID devices[3] = {};
    UInt32 outDataSize = 0;
    plugin.GetPropertyData(kObjectID_PlugIn,
                           0,
                           { kAudioPlugInPropertyDeviceList,
                             kAudioObjectPropertyScopeGlobal,
                             kAudioObjectPropertyElementMaster },
                           0,
                           nullptr,
                           sizeof(devices),
                           outDataSize,
                           devices);

    XCTAssertEqual(outDataSize, 3 * sizeof(AudioObjectID));
    XCTAssertEqual(devices[0], kObjectID_Device);
    XCTAssertEqual(devices[1], kObjectID_Device_UI_Sounds);
    XCTAssertEqual(devices[2], kObjectID_Device_AlternateRoute);

    CFStringRef routeUID = CFSTR(kBGMDeviceUID_AlternateRoute);
    AudioObjectID translatedID = kAudioObjectUnknown;
    outDataSize = 0;
    plugin.GetPropertyData(kObjectID_PlugIn,
                           0,
                           { kAudioPlugInPropertyTranslateUIDToDevice,
                             kAudioObjectPropertyScopeGlobal,
                             kAudioObjectPropertyElementMaster },
                           sizeof(routeUID),
                           &routeUID,
                           sizeof(translatedID),
                           outDataSize,
                           &translatedID);

    XCTAssertEqual(outDataSize, sizeof(AudioObjectID));
    XCTAssertEqual(translatedID, kObjectID_Device_AlternateRoute);
}

- (void)testOutputOwnedObjectsIncludeOutputStreamAndControls {
    AudioObjectPropertyAddress outputOwnedObjectsAddress = {
        kAudioObjectPropertyOwnedObjects,
        kAudioObjectPropertyScopeOutput,
        kAudioObjectPropertyElementMaster
    };

    UInt32 dataSize = testDevice->GetPropertyDataSize(kObjectID_Device,
                                                      0,
                                                      outputOwnedObjectsAddress,
                                                      0,
                                                      nullptr);
    XCTAssertEqual(dataSize, 3 * sizeof(AudioObjectID));

    AudioObjectID objects[3] = {};
    UInt32 outDataSize = 0;
    testDevice->GetPropertyData(kObjectID_Device,
                                0,
                                outputOwnedObjectsAddress,
                                0,
                                nullptr,
                                sizeof(objects),
                                outDataSize,
                                objects);

    XCTAssertEqual(outDataSize, 3 * sizeof(AudioObjectID));
    XCTAssertEqual(objects[0], kObjectID_Stream_Output);
    XCTAssertEqual(objects[1], kObjectID_Volume_Output_Master);
    XCTAssertEqual(objects[2], kObjectID_Mute_Output_Master);
}

// TODO: Performance tests?
- (void) testPerformanceExample {
    // This is an example of a performance test case.
    [self measureBlock:^{
        // Put the code you want to measure the time of here.
    }];
}

@end
