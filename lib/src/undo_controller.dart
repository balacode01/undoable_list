import 'dart:async';

import 'package:flutter/foundation.dart';

/// An item whose delete failed, and the error that caused it.
@immutable
class UndoFailure<T> {
  /// Creates a failure for [item].
  const UndoFailure(this.item, this.error, this.stackTrace);

  /// The item that could not be deleted. It is visible again.
  final T item;

  /// What `onDelete` threw.
  final Object error;

  /// Where `onDelete` threw.
  final StackTrace stackTrace;
}

/// Hides deleted items at once, but only really deletes them when the undo
/// time has run out.
///
/// The controller never changes your list. It only knows which items to hide,
/// so an item that comes back is always in its original place.
///
/// ```dart
/// final controller = UndoController<Lead>(
///   idOf: (lead) => lead.id,
///   onDelete: (lead) => api.deleteLead(lead.id),
/// );
///
/// controller.delete(lead); // hidden now, deleted in 5 seconds
/// controller.undo();       // visible again, nothing was sent
/// ```
class UndoController<T> extends ChangeNotifier {
  /// Creates a controller.
  UndoController({
    required this.idOf,
    required this.onDelete,
    this.onError,
    this.duration = const Duration(seconds: 5),
  });

  /// Returns a unique, stable id for an item.
  final Object Function(T item) idOf;

  /// Really deletes one item, for example on your server.
  ///
  /// If it throws, the item becomes visible again.
  final Future<void> Function(T item) onDelete;

  /// Called once per group with every item that could not be deleted.
  ///
  /// This can run after [dispose], because leaving a screen sends the waiting
  /// deletes. Check `mounted` before you use a `BuildContext` here.
  ///
  /// Without it, failures go to [FlutterError.reportError].
  final void Function(List<UndoFailure<T>> failures)? onError;

  /// How long the user can undo. Each new delete starts it again.
  ///
  /// A change applies from the next delete.
  Duration duration;

  final Map<Object, T> _pending = {};
  final Set<Object> _deleting = {};
  final Set<Object> _deleted = {};
  Iterable<T>? _items;
  Timer? _timer;
  bool _disposed = false;

  /// The items that [undo] would bring back, oldest first.
  List<T> get pending => List.unmodifiable(_pending.values);

  /// Whether there is anything to undo.
  bool get canUndo => _pending.isNotEmpty;

  /// Whether [item] should be hidden from the list.
  bool isHidden(T item) => _isHiddenId(idOf(item));

  /// Returns [items] without the hidden ones, in the same order.
  List<T> visible(Iterable<T> items) => [
    for (final item in items)
      if (!isHidden(item)) item,
  ];

  /// Hides [item] and starts the undo time.
  ///
  /// Items deleted before the time runs out share one group, so one [undo]
  /// brings them all back. Does nothing if [item] is already hidden.
  void delete(T item) {
    assert(ChangeNotifier.debugAssertNotDisposed(this));
    final id = idOf(item);
    if (_isHiddenId(id)) return;
    _pending[id] = item;
    _timer?.cancel();
    _timer = Timer(duration, commit);
    notifyListeners();
  }

  /// Brings back every item in [pending]. Nothing is sent.
  void undo() {
    assert(ChangeNotifier.debugAssertNotDisposed(this));
    if (_pending.isEmpty) return;
    _timer?.cancel();
    _pending.clear();
    notifyListeners();
  }

  /// Deletes every item in [pending] now, without waiting for the time to run
  /// out. Completes when all of them succeeded or failed.
  Future<void> commit() async {
    _timer?.cancel();
    if (_pending.isEmpty) return;
    final group = Map.of(_pending);
    _pending.clear();
    _deleting.addAll(group.keys);
    if (!_disposed) notifyListeners();

    final results = await Future.wait([
      for (final MapEntry(key: id, value: item) in group.entries)
        _deleteOne(id, item),
    ]);
    final failures = results.nonNulls.toList();
    if (failures.isNotEmpty) (onError ?? reportUndoFailures)(failures);
  }

  /// Tells the controller which items your list holds now.
  ///
  /// A deleted item stays hidden while an old copy of the list still has it.
  /// Once the item is gone from the list, the controller forgets it.
  void sync(Iterable<T> items) {
    _items = items;
    // Lists can be long and are synced on every rebuild, so read the ids only
    // when there is something to forget.
    if (_deleted.isEmpty) return;
    _deleted.retainAll({for (final item in items) idOf(item)});
  }

  /// Sends the waiting deletes, then releases the controller.
  @override
  void dispose() {
    _disposed = true;
    unawaited(commit());
    super.dispose();
  }

  bool _isHiddenId(Object id) =>
      _pending.containsKey(id) ||
      _deleting.contains(id) ||
      _deleted.contains(id);

  bool _isListed(Object id) => _items?.any((item) => idOf(item) == id) ?? true;

  Future<UndoFailure<T>?> _deleteOne(Object id, T item) async {
    try {
      await onDelete(item);
      _deleting.remove(id);
      if (!_disposed && _isListed(id)) _deleted.add(id);
      return null;
    } catch (error, stackTrace) {
      _deleting.remove(id);
      if (!_disposed) notifyListeners();
      return UndoFailure(item, error, stackTrace);
    }
  }
}

/// Sends [failures] to [FlutterError.reportError].
void reportUndoFailures(List<UndoFailure<Object?>> failures) {
  for (final failure in failures) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: failure.error,
        stack: failure.stackTrace,
        library: 'undoable_list',
        context: ErrorDescription('while deleting an item'),
      ),
    );
  }
}
