# Runway approach measurement plan

**Spec:** `../specs/2026-12-24-approach-measurement-design.md`

1. `Models/ApproachMetrics.swift` (Foundation only) with `JumpersEdgeTests/ApproachMetricsTests.swift`: calibration, athlete tracking, speed, stride.
2. `VideoAnalyzer` collects pose samples and calls `ApproachMetrics`; `JumpAnalysis`, store, model V5 and screens show the new numbers.
3. `Views/MarkRunwayViewController.swift` between recording and analysis.

**Review focus:** bystanders near the camera; dropped tracking frames; athlete running either direction; clip ending before the board; marks tapped wrong (implausible speed).
