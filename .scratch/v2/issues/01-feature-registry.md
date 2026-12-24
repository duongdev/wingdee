# Feature registry and Features screen

Status: ready-for-agent
Blocked by: none

One list of the optional features of the app, in WingdeeKit: id (also the settings key), name, description, tier (free or pro), default, and the feature it needs. First entries: voice, air pointer, raise to talk, push to send. Settings gets a Features screen made from the list, with one switch per feature. A feature that is off is hidden on the remote, not greyed out. Each later slice adds its feature to this list.

Every tier is free in this slice. Slice 12 adds the check that reads the tier.

Done when the remote hides the talk button and the point button with their features off, the two old switches in Settings moved to the Features screen with their saved values kept, and a test covers the list (unique ids, a needed feature exists, a feature is off when the feature it needs is off).
