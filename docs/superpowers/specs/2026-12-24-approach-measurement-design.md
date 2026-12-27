# Runway approach measurement

**Why:** coaches of college long and triple jumpers need to measure the approach up to the board. The jump itself is out of scope. The iPad is stationary with the runway in frame.

**Goals:** top speed, speed into the board and average stride length over the whole visible run-up; distance from two runway marks; no landing required.
**Non-goals:** lens distortion or perspective correction, panning cameras.

## Approaches
1. **Two runway marks on a recorded frame (chosen).** Coach taps the board and one earlier mark, enters the distance. Frame and Vision share coordinates, and marks are remembered while the iPad stays put.
2. Marks tapped on the live preview. Saves a step per session but needs error-prone coordinate conversion.
3. Scale from athlete height (previous method). No extra step, but inaccurate at runway distance.

## Decisions (mine, Logan delegated)
- "Into the board" is the speed over the last 0.5 s before the hips reach the board. If they never reach it, it is left blank.
- With several people in frame, the athlete is whoever makes the fastest believable run toward the board (3 to 13 m/s over at least 3 m).
- If a clip holds several runs, one run is measured: the fastest. A run ends where the athlete stops moving toward the board.
- The camera must be square to the runway. The two marks can't correct for an angle, so the marking screen tells the coach to film side-on.
- A recording is linked to the athlete as soon as it finishes, so it can be analyzed later from the athlete's page.
- Recordings that no athlete or analysis refers to are listed on an Unlinked Videos screen, to play, assign or delete. The app never deletes them by itself.
- Air time and the air-time Consistency score are removed from the screens.
- Approaches are measured, not scored: a 0 to 100 approach score was tried and removed at the owner's request. Stride variation, the spread around a trend over the last 8 strides (strides lengthen while accelerating), is still measured and stored but not shown.
- Core Data model V5 adds `topSpeed` and V6 adds `strideVariation`. `airTime` stays in the schema, unused.
