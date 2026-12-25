## 0.0.1-beta.2

- Fixed: rows keep their state when items above them are added or removed.
- Faster: deleting an item no longer builds every visible row again.
- Faster: long lists are no longer read in full each time the screen rebuilds.
- Smoother: the countdown no longer lays out the undo bar on every frame.
- Added a contributing guide.

## 0.0.1-beta

- First beta release. The API may still change.
- `UndoableList`: swipe or tap to delete, with an undo bar and a countdown.
- `UndoController`: the same undo logic without any UI.
- Failed deletes come back in their original place.
- Waiting deletes are sent when the user leaves the screen or the app.
- More time to undo while a screen reader is on.
