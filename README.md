# Jumpers Edge

An iPad app for long and triple jump coaches. It films an athlete's run-up and measures:

- top speed
- speed into the board
- average stride length

The jump itself is not measured.

## Requirements

- An iPad. The app target is iPad only.
- iPadOS 26.0 or later. The unit test target needs 26.2 or later.
- Xcode. The project was last built and tested with Xcode 27.3.

The code uses the Swift 5 language mode. In the app target every type is on the main actor unless marked `nonisolated` (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`). There are no third-party packages.

## Setup

1. Open `JumpersEdge.xcodeproj` in Xcode.
2. To run on an iPad, choose your own team under Signing & Capabilities for the JumpersEdge target. Another team may also need its own bundle identifier.
3. Choose an iPad and run the JumpersEdge scheme.

The simulator has no camera, so recording needs a real iPad. The first launch adds four sample athletes.

## Filming guide

1. Put the iPad on something steady. It must not move or pan while recording.
2. **Film side-on.** Point the iPad straight across the runway, not along it. See [Limits](#limits).
3. Fit the takeoff board, a second mark further back on the runway and as much of the run-up as you can in the frame. Keep the athlete's whole body visible, in good light.
4. Know the real distance between the board and the second mark. Marks further apart make small tapping errors matter less.
5. Use full screen. iPadOS can block the camera while apps share the screen.
6. Record one run per clip if you can. If there are several, the fastest is measured.

After recording, tap the board, tap the second mark, enter the distance in meters and tap Analyze. The marks are remembered for the next clip, so check them again if the iPad has moved. A video you don't analyze stays on the athlete's page under "Videos Not Analyzed". Tap Analyze on its card to analyze it later.

If a recording ends up without an athlete, for example because the app closed while recording, an "Unlinked Videos" button appears on the Athletes page. There you can play the video, assign it to an athlete or delete it.

## How measurement works

1. `VideoAnalyzer` reads every frame and uses Apple's Vision framework to find each person's hips and ankles.
2. The two marks turn pixels into meters along the runway.
3. `ApproachMetrics` follows each person between frames and picks the one with the fastest believable run toward the board: 3 to 13 m/s over at least 3 m.
4. That run ends at the board, or where the athlete stops moving toward it.
   - **Top speed** is the highest speed over any half second of the run.
   - **Speed into the board** covers the last half second. It is blank if the athlete never reaches the board.
   - **Stride length** is the average distance between foot contacts, found where an ankle stays nearly still.

Stride variation is also calculated and stored, but not shown.

### Limits

- **Accuracy has not been validated on real footage.** The maths is tested with synthetic data only.
- **An angled camera gives wrong speeds.** The scale is assumed to be the same along the whole runway. In a simple geometric model, turning the camera 5 degrees can make a 9 m/s run read more than 1 m/s wrong. The app can't detect or correct this.
- There is no lens distortion correction.
- Someone running faster than the athlete in the same direction would be measured instead.

## Architecture

UIKit, with a storyboard for the main screens and code for the rest.

| Path | Contents |
|---|---|
| `JumpersEdge/Models/ApproachMetrics.swift` | Calibration, tracking and measurement maths. No camera or Vision code. |
| `JumpersEdge/Models/VideoAnalyzer.swift` | Reads the video and runs Vision in the background |
| `JumpersEdge/Models/AthleteStore.swift` | All reading and saving of athletes, analyses and video links |
| `JumpersEdge/Models/CoreDataStack.swift` | Opens and migrates the Core Data store |
| `JumpersEdge/Models/VideoStorage.swift` | Where video files live |
| `JumpersEdge/Views/CameraViewController.swift` | Recording at 60 or 120 fps |
| `JumpersEdge/Views/MarkRunwayViewController.swift` | Runway marks and distance |
| `JumpersEdge/Views/UnlinkedVideosViewController.swift` | Recordings that belong to no athlete |
| `JumpersEdge/Views/AnalysisFlow.swift` | Marking, analysis and results, shared by the main screen and athlete page |

The measurement decisions are in [the design document](docs/superpowers/specs/2026-12-24-approach-measurement-design.md).

## Storage

- Athletes and measurements are in Core Data. Videos are in `Documents/JumpVideos`, without sound.
- The app sends nothing itself, but iPad backups, including iCloud Backup, include the videos.
- The last runway marks and whether sample athletes were added are in UserDefaults.
- Deleting a jump or an athlete also deletes the videos. Unlinked videos are never deleted automatically.

### Core Data versions

| Version | Change |
|---|---|
| V1 (`JumpersEdge`) | Athletes with speed, stamina and strength ratings and video links |
| V2 | Adds height and jump analyses (approach speed, air time, takeoff angle) |
| V3 | Adds an athlete `id`. Removes the ratings. |
| V4 | Replaces `takeoffAngle` with `strideLength` |
| V5 | Adds `topSpeed` |
| V6 (current) | Adds `strideVariation`, where -1 means not measured |

`airTime` is still in the model but unused. Jumps saved before V5 have a `topSpeed` of 0. Their approach speed came from an unreliable method, so the app shows a dash and leaves it out of averages.

To add a version:

1. Select `JumpersEdge.xcdatamodeld` and choose Editor > Add Model Version. Never edit a version that has shipped.
2. Make the change in the new version. Give new attributes a default value or make them optional, so automatic migration works.
3. Set the new version as current in the File inspector.
4. Update `AthleteStore`, add the old version to `MigrationTests` and update the table above.

## Tests

Run all tests with Product > Test in Xcode, or the unit tests from the command line:

```sh
xcodebuild test -project JumpersEdge.xcodeproj -scheme JumpersEdge \
  -destination 'platform=iOS Simulator,name=iPad (A16)' \
  -only-testing:JumpersEdgeTests
```

Store tests use temporary files, not the app's data. No test covers the camera, or pose detection on real people.

## Known limitations

- Accuracy is unproven, as described under [Limits](#limits).
- If the app closes while recording, the video can be incomplete. It is listed under Unlinked Videos after the next launch, but may not play.
- The marks screen always shows the first frame of the video.

## License

No license has been chosen.
