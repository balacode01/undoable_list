import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:undoable_list/undoable_list.dart';

const wait = Duration(seconds: 5);

void main() {
  late List<String> sent;
  late List<UndoFailure<String>> failures;
  late int errorCalls;
  late Map<String, Completer<void>> gates;

  setUp(() {
    sent = [];
    failures = [];
    errorCalls = 0;
    gates = {};
  });

  UndoController<String> make({
    Set<String> failing = const {},
    Set<String> gated = const {},
  }) => UndoController<String>(
    idOf: (item) => item,
    onDelete: (item) async {
      sent.add(item);
      if (gated.contains(item)) await (gates[item] = Completer()).future;
      if (failing.contains(item)) throw StateError('server said no');
    },
    onError: (group) {
      errorCalls++;
      failures.addAll(group);
    },
  );

  const all = ['a', 'b', 'c', 'd'];

  testWidgets('hides at once and sends only after the wait', (tester) async {
    final c = make();
    c.delete('b');
    expect(c.visible(all), ['a', 'c', 'd']);
    expect(c.canUndo, isTrue);

    await tester.pump(wait - const Duration(milliseconds: 1));
    expect(sent, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    expect(sent, ['b']);
    expect(c.canUndo, isFalse);
    expect(c.visible(all), ['a', 'c', 'd']);
    c.dispose();
  });

  testWidgets('undo brings the item back and sends nothing', (tester) async {
    final c = make();
    c.delete('b');
    c.undo();
    expect(c.visible(all), all);
    await tester.pump(wait * 2);
    expect(sent, isEmpty);
    c.dispose();
  });

  testWidgets('quick deletes share one group and restart the wait', (
    tester,
  ) async {
    final c = make();
    c.delete('a');
    await tester.pump(const Duration(seconds: 3));
    c.delete('c');
    await tester.pump(const Duration(seconds: 3));
    expect(sent, isEmpty);
    expect(c.pending, ['a', 'c']);

    c.undo();
    expect(c.visible(all), all);
    c.dispose();
  });

  testWidgets('only failed items come back, in their old places', (
    tester,
  ) async {
    final c = make(failing: {'b', 'd'});
    all.forEach(c.delete);
    expect(c.visible(all), isEmpty);
    await tester.pump(wait);
    expect(c.visible(all), ['b', 'd']);
    expect(failures.map((f) => f.item), ['b', 'd']);
    expect(failures.first.error, isA<StateError>());
    expect(errorCalls, 1);
    c.dispose();
  });

  testWidgets('a failed item can be deleted again', (tester) async {
    final failing = {'b'};
    final c = make(failing: failing);
    c.delete('b');
    await tester.pump(wait);
    failing.clear();
    c.delete('b');
    await tester.pump(wait);
    expect(sent, ['b', 'b']);
    expect(c.isHidden('b'), isTrue);
    c.dispose();
  });

  testWidgets('undo during a slow delete only affects the new group', (
    tester,
  ) async {
    final c = make(gated: {'a'});
    c.delete('a');
    await tester.pump(wait);
    c.delete('b');
    c.undo();
    expect(c.visible(all), ['b', 'c', 'd']);
    gates['a']!.complete();
    await tester.pump();
    expect(c.visible(all), ['b', 'c', 'd']);
    c.dispose();
  });

  testWidgets('deleting a hidden item again does nothing', (tester) async {
    final c = make();
    c.delete('a');
    await tester.pump(const Duration(seconds: 3));
    c.delete('a');
    await tester.pump(const Duration(seconds: 2));
    expect(sent, ['a']);
    c.delete('a');
    await tester.pump(wait);
    expect(sent, ['a']);
    c.dispose();
  });

  testWidgets('commit sends at once and completes when done', (tester) async {
    final c = make(gated: {'a'});
    c.delete('a');
    var done = false;
    unawaited(c.commit().then((_) => done = true));
    await tester.pump();
    expect(sent, ['a']);
    expect(done, isFalse);
    gates['a']!.complete();
    await tester.pump();
    expect(done, isTrue);
    await tester.pump(wait);
    expect(sent, ['a']);
    c.dispose();
  });

  testWidgets('dispose sends waiting deletes and still reports failures', (
    tester,
  ) async {
    final c = make(failing: {'b'});
    c.delete('a');
    c.delete('b');
    c.dispose();
    await tester.pump();
    expect(sent, ['a', 'b']);
    expect(failures.single.item, 'b');
  });

  testWidgets('an old list cannot bring a deleted item back', (tester) async {
    final c = make();
    c.sync(all);
    c.delete('a');
    await tester.pump(wait);
    c.sync(all);
    expect(c.visible(all), ['b', 'c', 'd']);

    c.sync(['b', 'c', 'd']);
    c.sync(all);
    expect(c.visible(all), all, reason: 'it was added again on purpose');
    c.dispose();
  });

  testWidgets('forgets an item that left the list during the delete', (
    tester,
  ) async {
    final c = make(gated: {'a'});
    c.sync(all);
    c.delete('a');
    await tester.pump(wait);
    c.sync(['b', 'c', 'd']);
    gates['a']!.complete();
    await tester.pump();
    c.sync(all);
    expect(c.visible(all), all);
    c.dispose();
  });

  testWidgets('a refresh during the wait keeps the item hidden', (
    tester,
  ) async {
    final c = make();
    c.sync(all);
    c.delete('b');
    c.sync(['new', ...all]);
    expect(c.visible(['new', ...all]), ['new', 'a', 'c', 'd']);
    c.undo();
    expect(c.visible(['new', ...all]), ['new', ...all]);
    c.dispose();
  });

  testWidgets('tells listeners about each visible change', (tester) async {
    final c = make(failing: {'a'});
    var calls = 0;
    c.addListener(() => calls++);
    c.delete('a');
    expect(calls, 1);
    c.undo();
    expect(calls, 2);
    c.undo();
    expect(calls, 2, reason: 'nothing to undo');
    c.delete('a');
    await tester.pump(wait);
    expect(calls, 5, reason: 'delete, countdown over, item back');
    c.dispose();
  });

  testWidgets('without onError, failures are reported to Flutter', (
    tester,
  ) async {
    final c = UndoController<String>(
      idOf: (item) => item,
      onDelete: (_) => throw StateError('server said no'),
    );
    c.delete('a');
    await tester.pump(wait);
    expect(tester.takeException(), isA<StateError>());
    expect(c.isHidden('a'), isFalse);
    c.dispose();
  });

  testWidgets('sync reads no ids while nothing was deleted', (tester) async {
    var reads = 0;
    final controller = UndoController<int>(
      idOf: (item) {
        reads++;
        return item;
      },
      onDelete: (_) async {},
    )..sync(List.generate(10000, (index) => index));
    addTearDown(controller.dispose);
    expect(reads, 0);
  });
}
