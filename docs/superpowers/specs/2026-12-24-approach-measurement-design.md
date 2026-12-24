# Runway approach measurement

**Why:** coaches of college long and triple jumpers need to measure the approach up to the board. The jump itself is out of scope. The iPad is stationary with the runway in frame.

**Goals:** top speed, speed into the board and average stride length over the whole visible run-up; distance from two runway marks; no landing required.
**Non-goals:** lens distortion or perspective correction, panning cameras.

## Approaches
1. **Two runway marks on a recorded frame (chosen).** Coach taps the board and one earlier mark, enters the distance. Frame and Vision share coordinates, and marks are remembered while the iPad stays put.
2. Marks tapped on the live preview. Saves a step per session but needs error-prone coordinate conversion.
3. Scale from athlete height (today). No extra step, but inaccurate at runway distance.

## Decisions (mine, Logan delegated)
- "Into the board" is the speed over the last 0.5 s before the hips reach the board. If they never reach it, it is left blank.
- With several people in frame, the athlete is whoever travels furthest along the runway.
- Air time and the air-time Consistency score are removed from the screens.
- Approach score, 0 to 100: speed held into the board 40, top speed against the athlete's own best so far 30, stride consistency 30. Stride consistency is the spread around a trend over the last 8 strides, since strides lengthen while accelerating. No score unless all three were measured. Weights and ranges are starting points in `ApproachScore`.
- Core Data model V5 adds `topSpeed` and V6 adds `strideVariation`. `airTime` stays in the schema, unused.
