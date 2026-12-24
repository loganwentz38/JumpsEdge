# Use cases

Who it's for: a coach of college long and triple jumpers, with an iPad held
still and the runway in frame. Only the approach (up to the board) is measured.

Derived from the app and project decisions on 2026-12-24. Items marked
"assumed" have not been confirmed by the owner.

| ID | Use case | Done when |
|----|----------|-----------|
| UC1 | Add an athlete (name, event, height) | Bad input is rejected with a message; Save is reachable with the keyboard up |
| UC2 | Edit an athlete | Changes persist; bad input is rejected |
| UC3 | Delete an athlete | Athlete, jumps and video files are removed, after a confirmation |
| UC4 | See all athletes with their key stats | List is current and labels are not cut off |
| UC5 | See one athlete's averages and jump history | Numbers match the saved jumps |
| UC6 | Record an approach for a chosen athlete | Start, stop and cancel work |
| UC7 | Record at 60 or 120 fps | The saved file really has the chosen rate |
| UC8 | Cope with camera problems | Denied permission or interruption is explained; nothing crashes |
| UC9 | Mark the takeoff board and one runway mark | Distance is validated; marks are reused while the iPad stays put |
| UC10 | Find and follow the athlete with the whole runway in frame | Right person tracked on real footage |
| UC11 | Measure top speed | Matches a known measurement on real footage |
| UC12 | Measure speed into the board | Matches a known measurement on real footage |
| UC13 | Measure stride length | Matches a known measurement on real footage |
| UC14 | Score the approach | Each jump gets an explained score |
| UC15 | Replay a saved jump's video | Still plays after relaunch and after an app update |
| UC16 | Recover from a failed or cancelled analysis | Retry, watch, keep or delete the clip |
| UC17 | Keep data across relaunches and updates | Existing athletes and jumps survive an upgrade |
| UC18 | Remove one bad jump (assumed) | A single jump and its video can be deleted |
| UC19 | Start with only your own athletes (assumed) | No sample athletes appear for a real user |
