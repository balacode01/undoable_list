# undoable_list

A Flutter list where deleting is safe. Items disappear at once, the user gets a
few seconds to undo, and an item comes back by itself if the delete fails.

- **Undo before anything is sent.** Your server is called only when the time is up.
- **One undo for several quick deletes.** They share one bar.
- **Failed deletes come back**, in their original place, with a message.
- **Nothing is forgotten.** Leaving the screen or the app sends the waiting deletes.
- **Works with any state management and any design system.** It has no
  dependencies besides Flutter and does not import Material or Cupertino.

> **Beta:** the API may still change before the first stable release.

## Install

Add this to your `pubspec.yaml`, then run `flutter pub get`:

```yaml
dependencies:
  undoable_list: ^0.0.1-beta.2
```

## Use

```dart
UndoableList<Lead>(
  items: leads,
  idOf: (lead) => lead.id,
  onDelete: (lead) => api.deleteLead(lead.id),
  itemBuilder: (context, lead, delete) => ListTile(
    title: Text(lead.name),
    trailing: IconButton(
      icon: const Icon(Icons.delete_outline),
      tooltip: 'Delete',
      onPressed: delete,
    ),
  ),
)
```

Users can swipe a row or tap your button. Both do the same.

The list never changes `items`. It only hides deleted ones, so remove an item
from your own list when `onDelete` succeeds. See the
[example app](https://github.com/balacode01/undoable_list/tree/main/example).

## Match your theme

The undo bar has its own default colors. Pass yours with `style`:

```dart
final colors = Theme.of(context).colorScheme;

UndoableList<Lead>(
  style: UndoableListStyle(
    barColor: colors.inverseSurface,
    barTextColor: colors.onInverseSurface,
    undoColor: colors.inversePrimary,
  ),
  // ...
)
```

## Options

| Option | Default | What it does |
| --- | --- | --- |
| `duration` | 5 seconds | Time to undo. Each new delete starts it again. |
| `accessibleDuration` | 20 seconds | Time to undo while a screen reader is on. |
| `swipeToDelete` | `true` | Whether a swipe deletes a row. |
| `swipeBackground` | "Delete" on red | What shows behind a swiped row. |
| `labels` | English | The words to show, for translation. |
| `onError` | reports to `FlutterError` | Called with the items that failed. |

## Use only the logic

`UndoController` has no UI. Use it with your own list, grid or undo bar:

```dart
final controller = UndoController<Lead>(
  idOf: (lead) => lead.id,
  onDelete: (lead) => api.deleteLead(lead.id),
);

controller.delete(lead); // hidden now, deleted in 5 seconds
controller.undo(); // visible again, nothing was sent
controller.visible(leads); // the leads to show
```

## Good to know

- If the system kills the app during the countdown, the delete may not be sent.
  The item is then still there next time.
- Not everyone can swipe, so give each row a delete button too.
- Grids, reordering and offline storage are not included.

## Problems, ideas and contributions

Please open an [issue](https://github.com/balacode01/undoable_list/issues). Pull requests
are welcome too, see the
[contributing guide](https://github.com/balacode01/undoable_list/blob/main/CONTRIBUTING.md).
