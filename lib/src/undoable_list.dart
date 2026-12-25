import 'dart:async';

import 'package:flutter/widgets.dart';

import 'undo_controller.dart';

/// Builds one row of an [UndoableList].
///
/// Call [delete] from a button to delete [item], just like a swipe does.
typedef UndoableItemBuilder<T> = Widget Function(
  BuildContext context,
  T item,
  VoidCallback delete,
);

/// The words that an [UndoableList] shows. Replace them to translate it.
@immutable
class UndoableListLabels {
  /// Creates labels. The defaults are in English.
  const UndoableListLabels({
    this.undo = 'Undo',
    this.delete = 'Delete',
    this.deleted = _deleted,
    this.failed = _failed,
  });

  /// The text on the undo button.
  final String undo;

  /// The text behind a row while it is swiped.
  final String delete;

  /// The message after deleting [count] items.
  final String Function(int count) deleted;

  /// The message when [count] items could not be deleted and came back.
  final String Function(int count) failed;

  static String _deleted(int count) =>
      count == 1 ? 'Item deleted' : '$count items deleted';

  static String _failed(int count) =>
      count == 1 ? "Couldn't delete the item" : "Couldn't delete $count items";
}

/// The colors that an [UndoableList] uses for its own parts.
///
/// The package does not depend on Material or Cupertino, so pass colors from
/// your own theme to match your app.
@immutable
class UndoableListStyle {
  /// Creates a style. The defaults are a dark bar with light text.
  const UndoableListStyle({
    this.barColor = const Color(0xFF2E3036),
    this.barTextColor = const Color(0xFFF1F0F7),
    this.undoColor = const Color(0xFFB4C5FF),
    this.swipeColor = const Color(0xFFBA1A1A),
    this.swipeTextColor = const Color(0xFFFFFFFF),
    this.barRadius = const BorderRadius.all(Radius.circular(8)),
  });

  /// The background of the undo bar.
  final Color barColor;

  /// The message in the undo bar.
  final Color barTextColor;

  /// The undo button and the countdown line.
  final Color undoColor;

  /// The background behind a row while it is swiped.
  final Color swipeColor;

  /// The text behind a row while it is swiped.
  final Color swipeTextColor;

  /// The corners of the undo bar.
  final BorderRadius barRadius;
}

/// A list whose items can be deleted, with a few seconds to undo.
///
/// A deleted item disappears at once. [onDelete] runs when the time is up,
/// when the app goes to the background or when this widget is removed. If it
/// throws, the item comes back.
///
/// ```dart
/// UndoableList<Lead>(
///   items: leads,
///   idOf: (lead) => lead.id,
///   onDelete: (lead) => api.deleteLead(lead.id),
///   itemBuilder: (context, lead, delete) => ListTile(
///     title: Text(lead.name),
///     trailing: IconButton(
///       icon: const Icon(Icons.delete_outline),
///       tooltip: 'Delete',
///       onPressed: delete,
///     ),
///   ),
/// )
/// ```
class UndoableList<T> extends StatefulWidget {
  /// Creates a list with undo.
  const UndoableList({
    super.key,
    required this.items,
    required this.idOf,
    required this.onDelete,
    required this.itemBuilder,
    this.onError,
    this.duration = const Duration(seconds: 5),
    this.accessibleDuration = const Duration(seconds: 20),
    this.swipeToDelete = true,
    this.swipeBackground,
    this.labels = const UndoableListLabels(),
    this.style = const UndoableListStyle(),
    this.padding,
    this.physics,
    this.scrollController,
  });

  /// Your items. The list never changes them, it only hides deleted ones.
  final List<T> items;

  /// Returns a unique, stable id for an item.
  final Object Function(T item) idOf;

  /// Really deletes one item, for example on your server.
  final Future<void> Function(T item) onDelete;

  /// Builds one row.
  final UndoableItemBuilder<T> itemBuilder;

  /// Called with the items that could not be deleted.
  ///
  /// The list already shows a message. This can run after the list is gone,
  /// so check `mounted` before you use a `BuildContext` here. Without it,
  /// failures go to [FlutterError.reportError].
  final void Function(List<UndoFailure<T>> failures)? onError;

  /// How long the user can undo. Each new delete starts it again.
  final Duration duration;

  /// How long the user can undo while a screen reader or similar tool is on.
  ///
  /// Reaching the undo button takes longer then. Used only when it is longer
  /// than [duration].
  final Duration accessibleDuration;

  /// Whether swiping a row towards the start deletes it.
  ///
  /// Not everyone can swipe, so also give each row a delete button.
  final bool swipeToDelete;

  /// Shown behind a row while it is swiped. Defaults to a "Delete" text.
  final Widget? swipeBackground;

  /// The words to show.
  final UndoableListLabels labels;

  /// The colors to use.
  final UndoableListStyle style;

  /// Space around the rows.
  final EdgeInsetsGeometry? padding;

  /// How the list scrolls.
  final ScrollPhysics? physics;

  /// Controls the scroll position.
  final ScrollController? scrollController;

  @override
  State<UndoableList<T>> createState() => _UndoableListState<T>();
}

class _UndoableListState<T> extends State<UndoableList<T>> {
  static const _failureMessageTime = Duration(seconds: 4);

  late final UndoController<T> _undo;
  late final AppLifecycleListener _lifecycle;

  // Kept here because deletes can finish after this State is disposed, when
  // `widget` is no longer available.
  late Future<void> Function(T item) _onDelete;
  void Function(List<UndoFailure<T>> failures)? _onError;

  final _failed = ValueNotifier(0);
  Timer? _failedTimer;

  @override
  void initState() {
    super.initState();
    _onDelete = widget.onDelete;
    _onError = widget.onError;
    _undo = UndoController<T>(
      idOf: (item) => widget.idOf(item),
      onDelete: _delete,
      onError: _handleFailures,
      duration: widget.duration,
    )..sync(widget.items);
    _lifecycle = AppLifecycleListener(onHide: _undo.commit);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _undo.duration = _undoTime;
  }

  @override
  void didUpdateWidget(UndoableList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _onDelete = widget.onDelete;
    _onError = widget.onError;
    _undo
      ..duration = _undoTime
      ..sync(widget.items);
  }

  @override
  void dispose() {
    _failedTimer?.cancel();
    _failed.dispose();
    _lifecycle.dispose();
    _undo.dispose();
    super.dispose();
  }

  Duration get _undoTime =>
      MediaQuery.accessibleNavigationOf(context) &&
          widget.accessibleDuration > widget.duration
      ? widget.accessibleDuration
      : widget.duration;

  Future<void> _delete(T item) async {
    // Wait a moment, so that `onDelete` may call `setState` even when the
    // delete is sent because this widget is being removed.
    await null;
    await _onDelete(item);
  }

  void _handleFailures(List<UndoFailure<T>> failures) {
    (_onError ?? reportUndoFailures)(failures);
    if (!mounted) return;
    _failedTimer?.cancel();
    _failedTimer = Timer(_failureMessageTime, () => _failed.value = 0);
    _failed.value = failures.length;
  }

  // Finds where a row moved to, so that it keeps its state when rows above it
  // come or go. Most rows move by a few places at most, so look nearby first.
  int? _indexOf(Key key) {
    if (key is! _RowKey) return null;
    final items = widget.items;
    bool isAt(int index) =>
        index >= 0 &&
        index < items.length &&
        widget.idOf(items[index]) == key.id;
    for (
      var distance = 0;
      distance <= key.index || key.index + distance < items.length;
      distance++
    ) {
      if (isAt(key.index - distance)) return key.index - distance;
      if (isAt(key.index + distance)) return key.index + distance;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // Only the bar and the rows that change listen to the controller, so a
    // delete does not build the whole list again.
    return Stack(
      children: [
        ListView.builder(
          controller: widget.scrollController,
          physics: widget.physics,
          padding: widget.padding,
          itemCount: widget.items.length,
          findChildIndexCallback: _indexOf,
          itemBuilder: (context, index) =>
              _buildRow(widget.items[index], index),
        ),
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            // The countdown moves on every frame. Do not repaint the page.
            child: RepaintBoundary(
              child: ListenableBuilder(
                listenable: _undo,
                builder: (context, _) => ValueListenableBuilder(
                  valueListenable: _failed,
                  builder: (context, failed, _) => _buildBar(failed),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRow(T item, int index) {
    return _Row(
      key: _RowKey(widget.idOf(item), index),
      undo: _undo,
      isHidden: () => _undo.isHidden(item),
      swipeToDelete: widget.swipeToDelete,
      swipeBackground:
          widget.swipeBackground ??
          _SwipeBackground(label: widget.labels.delete, style: widget.style),
      onDelete: () => _undo.delete(item),
      child: Builder(
        builder: (context) =>
            widget.itemBuilder(context, item, () => _undo.delete(item)),
      ),
    );
  }

  Widget _buildBar(int failed) {
    final pending = _undo.pending;
    final Widget bar;
    if (pending.isNotEmpty) {
      bar = _UndoBar(
        key: const ValueKey('undo'),
        style: widget.style,
        message: widget.labels.deleted(pending.length),
        undoLabel: widget.labels.undo,
        onUndo: _undo.undo,
        countdown: _undoTime,
        // A new key starts the countdown line again after each delete.
        countdownKey: ValueKey((pending.length, widget.idOf(pending.last))),
      );
    } else if (failed > 0) {
      bar = _UndoBar(
        key: const ValueKey('failed'),
        style: widget.style,
        message: widget.labels.failed(failed),
      );
    } else {
      bar = const SizedBox.shrink();
    }
    return AnimatedSwitcher(duration: _animationTime(context, 200), child: bar);
  }
}

Duration _animationTime(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

/// Identifies a row by its id only. The index says where it was last built.
class _RowKey extends LocalKey {
  const _RowKey(this.id, this.index);

  final Object id;
  final int index;

  @override
  bool operator ==(Object other) => other is _RowKey && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// One row, which shrinks away when hidden and grows back when restored.
class _Row extends StatefulWidget {
  const _Row({
    super.key,
    required this.undo,
    required this.isHidden,
    required this.swipeToDelete,
    required this.swipeBackground,
    required this.onDelete,
    required this.child,
  });

  final Listenable undo;
  final bool Function() isHidden;
  final bool swipeToDelete;
  final Widget swipeBackground;
  final VoidCallback onDelete;
  final Widget child;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> with SingleTickerProviderStateMixin {
  late final AnimationController _size;
  late bool _hidden;
  bool _swipedAway = false;

  @override
  void initState() {
    super.initState();
    _hidden = widget.isHidden();
    _size = AnimationController(vsync: this, value: _hidden ? 0 : 1)
      ..addStatusListener((_) => setState(() {}));
    widget.undo.addListener(_update);
  }

  @override
  void didUpdateWidget(_Row oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    final hidden = widget.isHidden();
    if (hidden == _hidden) return;
    setState(() => _hidden = hidden);
    _size.duration = _animationTime(context, 250);
    if (hidden) {
      _size.reverse();
    } else {
      _swipedAway = false;
      _size.forward();
    }
  }

  @override
  void dispose() {
    widget.undo.removeListener(_update);
    _size.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden && _size.isDismissed) return const SizedBox.shrink();

    Widget row = widget.child;
    if (_hidden) {
      // The row is on its way out: keep its size, but not its buttons. After a
      // swipe it has already left the screen, so it must not show again.
      row = IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(opacity: _swipedAway ? 0 : 1, child: row),
        ),
      );
    } else if (widget.swipeToDelete) {
      row = Dismissible(
        key: const ValueKey('swipe'),
        direction: DismissDirection.endToStart,
        resizeDuration: null,
        background: widget.swipeBackground,
        onDismissed: (_) {
          _swipedAway = true;
          widget.onDelete();
        },
        child: row,
      );
    }
    return SizeTransition(
      sizeFactor: _size,
      child: FadeTransition(opacity: _size, child: row),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({required this.label, required this.style});

  final String label;
  final UndoableListStyle style;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: style.swipeColor,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(label, style: _textStyle(style.swipeTextColor)),
        ),
      ),
    );
  }
}

TextStyle _textStyle(Color color, {bool strong = false}) => TextStyle(
  color: color,
  fontSize: 14,
  fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
  decoration: TextDecoration.none,
);

/// The message at the bottom, with an undo button and a countdown line.
class _UndoBar extends StatelessWidget {
  const _UndoBar({
    super.key,
    required this.style,
    required this.message,
    this.undoLabel,
    this.onUndo,
    this.countdown,
    this.countdownKey,
  });

  final UndoableListStyle style;
  final String message;
  final String? undoLabel;
  final VoidCallback? onUndo;
  final Duration? countdown;
  final Key? countdownKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: ClipRRect(
        borderRadius: style.barRadius,
        child: ColoredBox(
          color: style.barColor,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          container: true,
                          liveRegion: true,
                          child: Text(
                            message,
                            style: _textStyle(style.barTextColor),
                          ),
                        ),
                      ),
                      if ((undoLabel, onUndo) case (
                        final label?,
                        final onUndo?,
                      ))
                        _UndoButton(
                          label: label,
                          color: style.undoColor,
                          onPressed: onUndo,
                        ),
                    ],
                  ),
                ),
              ),
              if (countdown case final time?
                  when !MediaQuery.disableAnimationsOf(context))
                PositionedDirectional(
                  start: 0,
                  end: 0,
                  bottom: 0,
                  child: TweenAnimationBuilder<double>(
                    key: countdownKey,
                    tween: Tween(begin: 1, end: 0),
                    duration: time,
                    // Scaling only repaints. Changing the width would lay out
                    // the bar again on every frame.
                    builder: (context, left, line) => Transform.scale(
                      scaleX: left,
                      alignment: AlignmentDirectional.centerStart,
                      child: line,
                    ),
                    child: ColoredBox(
                      color: style.undoColor,
                      child: const SizedBox(height: 3),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UndoButton extends StatefulWidget {
  const _UndoButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  State<_UndoButton> createState() => _UndoButtonState();
}

class _UndoButtonState extends State<_UndoButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onPressed(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            constraints: const BoxConstraints(minWidth: 64, minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border.all(
                color: _focused ? widget.color : const Color(0x00000000),
                width: 2,
              ),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                widget.label,
                style: _textStyle(widget.color, strong: true),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
