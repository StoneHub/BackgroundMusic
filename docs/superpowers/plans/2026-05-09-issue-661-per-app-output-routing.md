# Issue 661 Per-App Output Routing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a first production-shaped fix for issue 661: route one selected app, such as Spotify, to a secondary output device while the default system mix continues to the normal output device.

**Architecture:** Extend the existing HAL-driver path instead of replacing it with Core Audio Process Taps, so the feature can grow from Background Music's current virtual-device architecture. The first milestone supports two routes: default route `0` and alternate route `1`; the data model must not block more routes later. The driver separates routed client audio before HAL writes the default mix, then BGMApp runs one playthrough per active route.

**Tech Stack:** Objective-C, Objective-C++, C++, Core Audio HAL AudioServerPlugIn, XCTest, Xcode projects already in `BGMDriver` and `BGMApp`.

## Runtime Checkpoint: 2026-05-17

Manual runtime testing showed that publishing `kObjectID_Stream_Input_AlternateRoute` as a second input stream on the main "Background Music" virtual device can leave the installed app running but silent when the system output device is Background Music. Rebuilding and reinstalling with the main BGM device exposing only the default loopback input stream restored audio.

Current safe baseline:

- Keep route IDs, app route persistence, route mixer tests, and route-aware app scaffolding.
- Keep the main BGM virtual device single-stream: input streams should report only `kObjectID_Stream_Input`.
- Do not reinstall a driver that exposes the alternate input stream on the main BGM device until the HAL contract is redesigned and tested on a separate endpoint.

Revised next milestone:

1. Prototype the alternate route as an isolated HAL endpoint instead of a second input stream on the main BGM device. Candidate designs are a separate virtual route device or another explicit route-source object that BGMApp can open independently.
2. Add a driver test proving the main BGM device remains single-stream while the alternate route endpoint is discoverable separately.
3. Add an app test proving selecting an alternate output starts route 1 only when that route endpoint exists; otherwise the UI must leave the app on default output.
4. Only after those tests pass, install manually and verify Spotify-to-secondary-output while browser/system audio remains on default output.

## Runtime Checkpoint: 2026-05-17 Per-App Selector Still Does Not Route Audio

Manual testing reached this state:

- The installed app is running and the main Background Music output path can play system audio.
- The global BGM output selector can switch to a Bluetooth output device successfully.
- The per-app output selector is visible and selectable after commits `5470f39` and `6951080`.
- Selecting a secondary output device for Spotify does not actually move Spotify audio to that selected device.

Current known issue:

The UI and persistence path are no longer the primary blocker. The next milestone must trace the runtime route-application path from the selector action through `BGMAppVolumesController::setOutputDeviceID`, the custom route property sent to the driver, the client route assignment in the driver, and the alternate route playthrough. The likely failure is that either Spotify's active HAL client is not being assigned route `1`, or route `1` audio is not being copied into the separate alternate route endpoint/playthrough despite the output device being selected.

Do not mark issue 661 usable until manual testing proves:

1. Spotify selected in the per-app output selector plays on the selected secondary device.
2. Unselected apps continue through the default BGM/system output path.
3. Returning Spotify to "Default Output" restores normal mixed output.

---

## Scope And Constraints

This plan intentionally targets a two-route MVP first. That is enough to prove the issue 661 scenario: "Spotify to Bluetooth, rest of system to MacBook speakers." General N-route UI can come after the driver and playthrough contract is stable.

Do not use Core Audio Process Taps in this branch. They are macOS 14.2+ only and would turn this into a compatibility split. Keep the current virtual device path.

## File Structure

- Modify `SharedSource/BGM_Types.h`: route IDs, route custom property selector, dictionary keys, property address constants.
- Modify `BGMDriver/BGMDriver/DeviceClients/BGM_Client.h`: add a route ID field to each HAL client.
- Modify `BGMDriver/BGMDriver/DeviceClients/BGM_ClientMap.h/.cpp`: set route IDs by PID or bundle ID and expose route lookup.
- Modify `BGMDriver/BGMDriver/DeviceClients/BGM_Clients.h/.cpp`: parse app-route dictionaries and apply them to clients.
- Modify `BGMDriver/BGMDriver/BGM_Device.h/.cpp`: expose the custom property, validate route data, split routed audio out of the main mix, and make the routed stream readable by BGMApp.
- Create `BGMDriver/BGMDriver/BGM_RouteMixer.h/.cpp`: real-time safe two-route audio accumulation for one IO cycle.
- Modify `BGMDriver/BGMDriver.xcodeproj/project.pbxproj`: add `BGM_RouteMixer` files to the driver and tests.
- Modify `BGMDriver/BGMDriverTests/BGM_ClientMapTests.mm`, `BGMDriver/BGMDriverTests/BGM_ClientsTests.mm`, `BGMDriver/BGMDriverTests/BGM_DeviceTests.mm`: route model and audio split tests.
- Modify `BGMApp/BGMApp/BGMPlayThrough.h/.cpp`: allow a playthrough instance to read one route from BGMDevice.
- Create `BGMApp/BGMApp/BGMRoutePlayThroughManager.h/.mm`: owns default and alternate route playthrough lifetimes.
- Modify `BGMApp/BGMApp/BGMAudioDeviceManager.h/.mm`: configure output devices per route and delegate playthrough to the manager.
- Modify `BGMApp/BGMApp/BGMAppVolumes.h/.m` and `BGMApp/BGMApp/BGMAppVolumesController.h/.mm`: add per-app output-device selection.
- Modify `BGMApp/BGMApp/BGMUserDefaults.h/.m`: persist bundle-ID to route/output-device mappings.
- Modify `BGMApp/BGMApp.xcodeproj/project.pbxproj`: add new app files and test files.

## Commands

Run driver tests:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Run app unit tests:

```bash
xcodebuild -project BGMApp/BGMApp.xcodeproj -scheme "Background Music" -configuration Debug test
```

Build everything without installing:

```bash
/bin/bash build_and_install.sh -b
```

---

### Task 1: Define The Route Property Contract

**Files:**
- Modify: `SharedSource/BGM_Types.h`
- Test: `BGMDriver/BGMDriverTests/BGM_DeviceTests.mm`

- [ ] **Step 1: Write the failing property-discovery test**

Add this test to `BGMDriver/BGMDriverTests/BGM_DeviceTests.mm`:

```objc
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
```

- [ ] **Step 2: Run the test to verify it fails**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: FAIL because `kBGMAppOutputRoutesAddress` and the route selector do not exist.

- [ ] **Step 3: Add route constants and dictionary keys**

In `SharedSource/BGM_Types.h`, add:

```cpp
enum
{
    kBGMOutputRoute_Default = 0,
    kBGMOutputRoute_Alternate = 1
};

// A CFArray of CFDictionaries. Each dictionary identifies an app by PID and/or bundle ID and assigns
// that app to a BGM output route.
kAudioDeviceCustomPropertyAppOutputRoutes = 'aprt'
```

Add these keys near the app volume keys:

```cpp
#define kBGMAppOutputRoutesKey_ProcessID       "pid"
#define kBGMAppOutputRoutesKey_BundleID        "bid"
#define kBGMAppOutputRoutesKey_RouteID         "rid"
```

Add the property address:

```cpp
static const AudioObjectPropertyAddress kBGMAppOutputRoutesAddress = {
    kAudioDeviceCustomPropertyAppOutputRoutes,
    kAudioObjectPropertyScopeGlobal,
    kAudioObjectPropertyElementMaster
};
```

- [ ] **Step 4: Teach `BGM_Device` about the property**

In `BGMDriver/BGMDriver/BGM_Device.cpp`:

- Include `kAudioDeviceCustomPropertyAppOutputRoutes` in `Device_HasProperty`.
- Return true in `Device_IsPropertySettable`.
- Return `sizeof(CFArrayRef)` in `Device_GetPropertyDataSize`.
- Include the selector in `kAudioObjectPropertyCustomPropertyInfoList`.

- [ ] **Step 5: Run the driver tests**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: PASS for the new property-discovery test.

- [ ] **Step 6: Commit**

```bash
git add SharedSource/BGM_Types.h BGMDriver/BGMDriver/BGM_Device.cpp BGMDriver/BGMDriverTests/BGM_DeviceTests.mm
git commit -m "feat(driver): define app output route property"
```

---

### Task 2: Store Output Route IDs On HAL Clients

**Files:**
- Modify: `BGMDriver/BGMDriver/DeviceClients/BGM_Client.h`
- Modify: `BGMDriver/BGMDriver/DeviceClients/BGM_ClientMap.h`
- Modify: `BGMDriver/BGMDriver/DeviceClients/BGM_ClientMap.cpp`
- Test: `BGMDriver/BGMDriverTests/BGM_ClientMapTests.mm`

- [ ] **Step 1: Write the failing client-map tests**

Add these tests to `BGMDriver/BGMDriverTests/BGM_ClientMapTests.mm`:

```objc
- (void)testSetClientOutputRouteByPID {
    BGM_ClientMap clientMap(&taskQueue);
    clientMap.AddClient(client1);
    clientMap.AddClient(client2);

    XCTAssertTrue(clientMap.SetClientsOutputRoute(client1.mProcessID, kBGMOutputRoute_Alternate));

    BGM_Client retrievedClient1;
    XCTAssertTrue(clientMap.GetClientNonRT(client1.mClientID, &retrievedClient1));
    XCTAssertEqual(retrievedClient1.mOutputRouteID, kBGMOutputRoute_Alternate);

    BGM_Client retrievedClient2;
    XCTAssertTrue(clientMap.GetClientNonRT(client2.mClientID, &retrievedClient2));
    XCTAssertEqual(retrievedClient2.mOutputRouteID, kBGMOutputRoute_Default);
}

- (void)testSetClientOutputRouteByBundleID {
    BGM_ClientMap clientMap(&taskQueue);
    clientMap.AddClient(client1);
    clientMap.AddClient(client2);

    CACFString bundleID(CFSTR("com.example.background.music.client.two"), true);
    XCTAssertTrue(clientMap.SetClientsOutputRoute(bundleID, kBGMOutputRoute_Alternate));

    BGM_Client retrievedClient;
    XCTAssertTrue(clientMap.GetClientNonRT(client2.mClientID, &retrievedClient));
    XCTAssertEqual(retrievedClient.mOutputRouteID, kBGMOutputRoute_Alternate);
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: FAIL because `mOutputRouteID` and `SetClientsOutputRoute` do not exist.

- [ ] **Step 3: Add route state to clients**

In `BGMDriver/BGMDriver/DeviceClients/BGM_Client.h`, add:

```cpp
// The output route this client should be removed from the default mix and copied to.
// Route 0 is the normal Background Music output path.
UInt32                        mOutputRouteID = kBGMOutputRoute_Default;
```

In `BGM_Client::Copy`, copy `mOutputRouteID`.

- [ ] **Step 4: Add route setters to the client map**

In `BGM_ClientMap.h`, add:

```cpp
bool                                                SetClientsOutputRoute(pid_t inAppPID, UInt32 inRouteID);
bool                                                SetClientsOutputRoute(CACFString inAppBundleID, UInt32 inRouteID);
```

In `BGM_ClientMap.cpp`, implement them using the same shadow-map pattern as `SetClientsRelativeVolume`, changing only `mOutputRouteID`.

- [ ] **Step 5: Run driver tests**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: PASS for the route state tests and existing client map tests.

- [ ] **Step 6: Commit**

```bash
git add BGMDriver/BGMDriver/DeviceClients/BGM_Client.h BGMDriver/BGMDriver/DeviceClients/BGM_Client.cpp BGMDriver/BGMDriver/DeviceClients/BGM_ClientMap.h BGMDriver/BGMDriver/DeviceClients/BGM_ClientMap.cpp BGMDriver/BGMDriverTests/BGM_ClientMapTests.mm
git commit -m "feat(driver): track output route per client"
```

---

### Task 3: Parse And Apply App Output Routes

**Files:**
- Modify: `BGMDriver/BGMDriver/DeviceClients/BGM_Clients.h`
- Modify: `BGMDriver/BGMDriver/DeviceClients/BGM_Clients.cpp`
- Modify: `BGMDriver/BGMDriver/BGM_Device.cpp`
- Test: `BGMDriver/BGMDriverTests/BGM_ClientsTests.mm`
- Test: `BGMDriver/BGMDriverTests/BGM_DeviceTests.mm`

- [ ] **Step 1: Write failing route-application tests**

Add a test in `BGMDriver/BGMDriverTests/BGM_ClientsTests.mm` that creates two clients, sends one route dictionary for `client1.mProcessID`, and asserts `GetClientOutputRouteRT(client1.mClientID) == kBGMOutputRoute_Alternate` while client 2 remains default.

Use this route dictionary shape:

```objc
@[
  @{
    @kBGMAppOutputRoutesKey_ProcessID: @(client1Info.mProcessID),
    @kBGMAppOutputRoutesKey_BundleID: @"com.example.background.music.client.one",
    @kBGMAppOutputRoutesKey_RouteID: @(kBGMOutputRoute_Alternate)
  }
]
```

Add a second test in `BGM_DeviceTests.mm` that sets `kBGMAppOutputRoutesAddress` with a valid CFArray and expects no exception.

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: FAIL because route parsing is not implemented.

- [ ] **Step 3: Add route lookup and parser**

In `BGM_Clients.h`, add:

```cpp
UInt32                              GetClientOutputRouteRT(UInt32 inClientID) const;
bool                                SetClientsOutputRoutes(const CACFArray inAppOutputRoutes);
```

In `BGM_Clients.cpp`, implement parsing with these rules:

- `RouteID` is required and must be `0` or `1`.
- PID or bundle ID is required.
- Try PID and bundle ID so helper processes sharing a bundle can be covered.
- Return true when any client route changes.

- [ ] **Step 4: Wire the custom property into `BGM_Device`**

In `Device_SetPropertyData`, add a case for `kAudioDeviceCustomPropertyAppOutputRoutes` that:

1. Checks `inDataSize >= sizeof(CFArrayRef)`.
2. Checks the CFType is `CFArray`.
3. Validates each dictionary has `rid` and either `pid` or `bid`.
4. Calls `mClients.SetClientsOutputRoutes(array)`.
5. Sends `kBGMAppOutputRoutesAddress` notification when the value changes.

- [ ] **Step 5: Run driver tests**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: PASS for route parsing and existing app-volume behavior.

- [ ] **Step 6: Commit**

```bash
git add BGMDriver/BGMDriver/DeviceClients/BGM_Clients.h BGMDriver/BGMDriver/DeviceClients/BGM_Clients.cpp BGMDriver/BGMDriver/BGM_Device.cpp BGMDriver/BGMDriverTests/BGM_ClientsTests.mm BGMDriver/BGMDriverTests/BGM_DeviceTests.mm
git commit -m "feat(driver): apply app output route settings"
```

---

### Task 4: Add A Real-Time Route Mixer

**Files:**
- Create: `BGMDriver/BGMDriver/BGM_RouteMixer.h`
- Create: `BGMDriver/BGMDriver/BGM_RouteMixer.cpp`
- Modify: `BGMDriver/BGMDriver.xcodeproj/project.pbxproj`
- Test: `BGMDriver/BGMDriverTests/BGM_RouteMixerTests.mm`

- [ ] **Step 1: Write failing mixer tests**

Create `BGMDriver/BGMDriverTests/BGM_RouteMixerTests.mm` with tests for:

- `BeginCycle` clears the alternate buffer for a sample time.
- `AddClientAudio` sums two stereo clients into route 1.
- `CopyRouteAudio` returns silence when no routed client was added.

Core assertion:

```objc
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: FAIL because `BGM_RouteMixer` does not exist.

- [ ] **Step 3: Implement `BGM_RouteMixer`**

Implement a fixed-size stereo float buffer sized to `kLoopbackRingBufferFrameSize` or the active IO buffer size, whichever is already available in `BGM_Device`. The public API must be:

```cpp
class BGM_RouteMixer
{
public:
    void BeginCycle(Float64 inSampleTime, UInt32 inFrameCount);
    void AddClientAudio(UInt32 inRouteID, UInt32 inFrameCount, const Float32* inStereoInterleavedBuffer);
    void CopyRouteAudio(UInt32 inRouteID, UInt32 inFrameCount, Float32* outStereoInterleavedBuffer) const;
    bool HasAudioForRoute(UInt32 inRouteID) const;
};
```

Route `0` is never stored in this mixer; it remains the normal HAL mix.

- [ ] **Step 4: Run mixer tests**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: PASS for mixer behavior.

- [ ] **Step 5: Commit**

```bash
git add BGMDriver/BGMDriver/BGM_RouteMixer.h BGMDriver/BGMDriver/BGM_RouteMixer.cpp BGMDriver/BGMDriverTests/BGM_RouteMixerTests.mm BGMDriver/BGMDriver.xcodeproj/project.pbxproj
git commit -m "feat(driver): add route audio mixer"
```

---

### Task 5: Split Routed Client Audio Out Of The Default Mix

**Files:**
- Modify: `BGMDriver/BGMDriver/BGM_Device.h`
- Modify: `BGMDriver/BGMDriver/BGM_Device.cpp`
- Test: `BGMDriver/BGMDriverTests/BGM_DeviceTests.mm`

- [ ] **Step 1: Write failing audio-split test**

In `BGM_DeviceTests.mm`, add a test that:

1. Adds two clients to `testDevice`.
2. Routes client 1 to alternate.
3. Calls `ProcessOutput` with client 1 buffer.
4. Asserts the client 1 main buffer is zeroed.
5. Calls `ProcessOutput` with client 2 buffer.
6. Calls `WriteMix` with client 2 buffer.
7. Reads default input and asserts only client 2 is present.
8. Reads alternate route and asserts client 1 is present.

The route read can use a test-only method on `TestBGM_Device`:

```cpp
void CopyRouteForTest(UInt32 routeID, UInt32 frameCount, Float32* outBuffer)
{
    CopyRouteOutputData(routeID, frameCount, outBuffer);
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: FAIL because routed audio is not split from the main mix.

- [ ] **Step 3: Update `DoIOOperation`**

In the `kAudioServerPlugInIOOperationProcessOutput` branch:

```cpp
ApplyClientRelativeVolume(inClientID, inIOBufferFrameSize, ioMainBuffer);

UInt32 routeID = mClients.GetClientOutputRouteRT(inClientID);
if(routeID != kBGMOutputRoute_Default)
{
    mRouteMixer.BeginCycle(inIOCycleInfo.mOutputTime.mSampleTime, inIOBufferFrameSize);
    mRouteMixer.AddClientAudio(routeID,
                               inIOBufferFrameSize,
                               reinterpret_cast<const Float32*>(ioMainBuffer));
    memset(ioMainBuffer, 0, inIOBufferFrameSize * sizeof(Float32) * 2);
}
```

Keep audible-state detection before the buffer is zeroed so auto-pause still sees routed app audio.

- [ ] **Step 4: Add route read helper**

Add a private method in `BGM_Device`:

```cpp
void CopyRouteOutputData(UInt32 inRouteID, UInt32 inIOBufferFrameSize, void* outBuffer) const;
```

It calls `mRouteMixer.CopyRouteAudio` for route 1 and writes silence for unsupported routes.

- [ ] **Step 5: Run driver tests**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: PASS and existing `testDoIOOperation_writeMix_readInput` still passes.

- [ ] **Step 6: Commit**

```bash
git add BGMDriver/BGMDriver/BGM_Device.h BGMDriver/BGMDriver/BGM_Device.cpp BGMDriver/BGMDriverTests/BGM_DeviceTests.mm
git commit -m "feat(driver): split routed clients from default mix"
```

---

### Task 6: Expose The Alternate Route To BGMApp

**Files:**
- Modify: `BGMDriver/BGMDriver/BGM_Device.h`
- Modify: `BGMDriver/BGMDriver/BGM_Device.cpp`
- Modify: `BGMDriver/BGMDriver/BGM_Stream.h`
- Modify: `BGMDriver/BGMDriver/BGM_Stream.cpp`
- Modify: `BGMDriver/BGMDriverTests/BGM_DeviceTests.mm`

- [ ] **Step 1: Write failing stream-list test**

Add a test that asks `kAudioDevicePropertyStreams` for input-scope streams and expects two input streams: default mix input and alternate-route input.

- [ ] **Step 2: Run tests to verify they fail**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: FAIL because the device exposes one input stream.

- [ ] **Step 3: Add alternate input stream object**

Add a second input stream object ID, for example:

```cpp
#define kObjectID_Stream_Input_AlternateRoute 7
```

Update stream enumeration so input scope returns both input streams. Keep output scope unchanged.

- [ ] **Step 4: Route `ReadInput` by stream object ID**

In `DoIOOperation`, when operation is `kAudioServerPlugInIOOperationReadInput`:

- If `inStreamObjectID == kObjectID_Stream_Input`, read default loopback data.
- If `inStreamObjectID == kObjectID_Stream_Input_AlternateRoute`, copy alternate route data.
- Otherwise throw `kAudioHardwareBadObjectError`.

- [ ] **Step 5: Run driver tests**

Run:

```bash
xcodebuild -project BGMDriver/BGMDriver.xcodeproj -scheme "Background Music Device" -configuration Debug test
```

Expected: PASS with two readable input streams.

- [ ] **Step 6: Commit**

```bash
git add BGMDriver/BGMDriver/BGM_Device.h BGMDriver/BGMDriver/BGM_Device.cpp BGMDriver/BGMDriver/BGM_Stream.h BGMDriver/BGMDriver/BGM_Stream.cpp BGMDriver/BGMDriverTests/BGM_DeviceTests.mm
git commit -m "feat(driver): expose alternate route input stream"
```

---

### Task 7: Add Route-Aware Playthrough In BGMApp

**Files:**
- Modify: `BGMApp/BGMApp/BGMPlayThrough.h`
- Modify: `BGMApp/BGMApp/BGMPlayThrough.cpp`
- Create: `BGMApp/BGMApp/BGMRoutePlayThroughManager.h`
- Create: `BGMApp/BGMApp/BGMRoutePlayThroughManager.mm`
- Modify: `BGMApp/BGMApp/BGMAudioDeviceManager.h`
- Modify: `BGMApp/BGMApp/BGMAudioDeviceManager.mm`
- Test: `BGMApp/BGMAppTests/UnitTests/BGMPlayThroughTests.mm`

- [ ] **Step 1: Write failing manager test**

Add a unit test that constructs `BGMRoutePlayThroughManager`, assigns output device A to route 0 and output device B to route 1, and asserts that changing route 1 does not replace the route 0 device.

- [ ] **Step 2: Run app tests to verify failure**

Run:

```bash
xcodebuild -project BGMApp/BGMApp.xcodeproj -scheme "Background Music" -configuration Debug test
```

Expected: FAIL because the manager does not exist.

- [ ] **Step 3: Make `BGMPlayThrough` route-aware**

Add a constructor parameter or setter:

```cpp
void SetInputStreamObjectID(AudioObjectID inInputStreamObjectID);
```

Default it to `kObjectID_Stream_Input` so existing behavior is unchanged.

- [ ] **Step 4: Add `BGMRoutePlayThroughManager`**

The manager owns:

```objc
std::map<UInt32, std::unique_ptr<BGMPlayThrough>> playThroughs;
std::map<UInt32, AudioObjectID> outputDevicesByRoute;
```

It exposes:

```objc
- (void)setBGMDevice:(BGMBackgroundMusicDevice*)bgmDevice;
- (NSError* __nullable)setOutputDevice:(AudioObjectID)deviceID forRoute:(UInt32)routeID;
- (void)startRoute:(UInt32)routeID;
- (void)stopRouteIfIdle:(UInt32)routeID;
```

- [ ] **Step 5: Replace direct playthrough ownership in `BGMAudioDeviceManager`**

Keep the current output-device APIs for route 0. Add:

```objc
- (NSError* __nullable)setOutputDeviceWithID:(AudioObjectID)deviceID
                                    forRoute:(UInt32)routeID
                             revertOnFailure:(BOOL)revertOnFailure;
```

Existing callers route through `kBGMOutputRoute_Default`.

- [ ] **Step 6: Run app tests**

Run:

```bash
xcodebuild -project BGMApp/BGMApp.xcodeproj -scheme "Background Music" -configuration Debug test
```

Expected: PASS for existing playthrough tests and route-manager tests.

- [ ] **Step 7: Commit**

```bash
git add BGMApp/BGMApp/BGMPlayThrough.h BGMApp/BGMApp/BGMPlayThrough.cpp BGMApp/BGMApp/BGMRoutePlayThroughManager.h BGMApp/BGMApp/BGMRoutePlayThroughManager.mm BGMApp/BGMApp/BGMAudioDeviceManager.h BGMApp/BGMApp/BGMAudioDeviceManager.mm BGMApp/BGMAppTests/UnitTests/BGMPlayThroughTests.mm BGMApp/BGMApp.xcodeproj/project.pbxproj
git commit -m "feat(app): manage playthrough per output route"
```

---

### Task 8: Add App UI For Selecting The Alternate Output

**Files:**
- Modify: `BGMApp/BGMApp/BGMAppVolumes.h`
- Modify: `BGMApp/BGMApp/BGMAppVolumes.m`
- Modify: `BGMApp/BGMApp/BGMAppVolumesController.h`
- Modify: `BGMApp/BGMApp/BGMAppVolumesController.mm`
- Modify: `BGMApp/BGMApp/BGMUserDefaults.h`
- Modify: `BGMApp/BGMApp/BGMUserDefaults.m`
- Test: `BGMApp/BGMAppTests/UnitTests/BGMAppVolumesTests.mm`

- [ ] **Step 1: Write failing persistence test**

Create a test for storing:

```objc
com.spotify.client -> route 1 -> Bluetooth device UID
```

Expected defaults shape:

```objc
@{
  @"com.spotify.client": @{
    @"routeID": @1,
    @"outputDeviceUID": @"test.bluetooth.uid"
  }
}
```

- [ ] **Step 2: Run app tests to verify failure**

Run:

```bash
xcodebuild -project BGMApp/BGMApp.xcodeproj -scheme "Background Music" -configuration Debug test
```

Expected: FAIL because route persistence does not exist.

- [ ] **Step 3: Add route persistence to `BGMUserDefaults`**

Add methods:

```objc
- (NSDictionary<NSString*, NSDictionary*>*) appOutputRoutes;
- (void)setOutputRoute:(UInt32)routeID
       outputDeviceUID:(NSString*)deviceUID
           forBundleID:(NSString*)bundleID;
- (void)removeOutputRouteForBundleID:(NSString*)bundleID;
```

- [ ] **Step 4: Add app-volume route control**

In the expanded app-volume controls, add a popup menu with:

- `Default Output`
- Each available output device name

When a device is selected:

1. Assign or reuse route 1 for that app.
2. Call `audioDevices setOutputDeviceWithID:forRoute:revertOnFailure:`.
3. Send `kBGMAppOutputRoutesAddress` to BGMDevice with the app PID, bundle ID, and route ID.
4. Persist the bundle ID to output device UID mapping.

- [ ] **Step 5: Run app tests and build**

Run:

```bash
xcodebuild -project BGMApp/BGMApp.xcodeproj -scheme "Background Music" -configuration Debug test
/bin/bash build_and_install.sh -b
```

Expected: tests pass and build completes.

- [ ] **Step 6: Commit**

```bash
git add BGMApp/BGMApp/BGMAppVolumes.h BGMApp/BGMApp/BGMAppVolumes.m BGMApp/BGMApp/BGMAppVolumesController.h BGMApp/BGMApp/BGMAppVolumesController.mm BGMApp/BGMApp/BGMUserDefaults.h BGMApp/BGMApp/BGMUserDefaults.m BGMApp/BGMAppTests/UnitTests/BGMAppVolumesTests.mm BGMApp/BGMApp.xcodeproj/project.pbxproj
git commit -m "feat(app): choose output route per application"
```

---

### Task 9: Manual End-To-End Verification

**Files:**
- Modify: `DEVELOPING.md`
- Modify: `README.md`

- [ ] **Step 1: Build without installing**

Run:

```bash
/bin/bash build_and_install.sh -b
```

Expected: driver, XPC helper, and app build.

- [ ] **Step 2: Install a local debug build**

Run:

```bash
/bin/bash build_and_install.sh -d
```

Expected: app launches and BGMDevice becomes default output.

- [ ] **Step 3: Verify route scenario**

Manual scenario:

1. Set system output route 0 to MacBook speakers.
2. In Background Music, expand Spotify app controls.
3. Select Bluetooth output for Spotify.
4. Play Spotify.
5. Play a browser video or system sound.

Expected:

- Spotify is heard from Bluetooth.
- Browser/system sound is heard from MacBook speakers.
- Moving Spotify's existing volume slider still affects Spotify.
- Moving another app's volume slider still affects that app in the default output.
- Stopping Spotify eventually lets route 1 playthrough idle.

- [ ] **Step 4: Verify fallback behavior**

Disconnect the Bluetooth device.

Expected:

- Spotify route is disabled or returns to default output.
- Default system output remains audible.
- The app does not crash.

- [ ] **Step 5: Document MVP limits**

In `README.md` and `DEVELOPING.md`, document:

- First version supports default route plus one alternate app route.
- Apps with helper audio processes may need bundle-ID matching.
- Bluetooth latency is determined by the hardware output device.

- [ ] **Step 6: Commit**

```bash
git add README.md DEVELOPING.md
git commit -m "docs: document per-app output routing MVP"
```

---

## Self-Review

Spec coverage: The plan covers the issue 661 scenario with a two-route MVP: route one app to a separate device while default audio continues to another device.

Risk: The hardest technical point is exposing the alternate routed stream from the HAL driver to BGMApp without destabilizing the existing recording input. Task 6 isolates that risk behind tests before UI work starts.

Compatibility: This plan keeps the current HAL plug-in design and does not require macOS 14.2 process taps.

Testing: The plan adds unit tests before each driver/app behavior change, then ends with a manual verification matrix because physical Bluetooth/speaker routing cannot be fully validated by unit tests.
