# Godot idle resources

Godot accounts for most of the idle viewer's CPU and memory. Keep the same responsive rendered UI at lower cost.

- [x] Reduce both mean idle Godot working set and average idle Godot CPU against a matched Windows baseline. Report whole-app results separately, including load and recovery.
- [x] Preserve rendered input response from idle, active motion, navigation, editor interactions, launch and automatic refresh without manual wake-up.
- [x] Repeat the original four-phase Windows benchmark and report comparable before/after measurements, workload, measurement bounds and trade-offs.

Keep resolution, artwork, Git behavior, dependencies and distribution unchanged. No working set trimming, forced garbage collection or active frame cap. No superseded records or affected living docs. No blocking decisions.
