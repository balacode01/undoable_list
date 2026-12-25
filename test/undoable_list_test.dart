import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:undoable_list/undoable_list.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xFFFFFFFF),
  debugShowCheckedModeBanner: false,
  builder: (context, _) => child,
);

void main() {
  late List<String> sent;
  late bool fails;

  setUp(() {
    sent = [];
    fails = false;
  });

  Widget app({
    List<String> items = const ['Asha', 'Ben', 'Chitra'],
    bool swipeToDelete = true,
  }) => host(
    UndoableList<String>(
      items: items,
      idOf: (item) => item,
      swipeToDelete: swipeToDelete,
      onDelete: (item) async {
        sent.add(item);
        if (fails) throw StateError('server said no');
      },
      onError: (_) {},
      itemBuilder: (context, item, delete) => SizedBox(
        height: 56,
        child: Row(
          children: [
            Expanded(child: Text(item)),
            GestureDetector(
              key: ValueKey('delete $item'),
              onTap: delete,
              child: const Text('x'),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> tapDelete(WidgetTester tester, String item) async {
    await tester.tap(find.byKey(ValueKey('delete $item')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  Future<void> finishWait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the delete button hides the row, then sends', (tester) async {
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Ben');
    expect(find.text('Ben'), findsNothing);
    expect(find.text('Item deleted'), findsOneWidget);
    expect(sent, isEmpty);

    await finishWait(tester);
    expect(sent, ['Ben']);
    expect(find.text('Item deleted'), findsNothing);
  });

  testWidgets('a swipe hides the row and undo restores its place', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.drag(find.text('Ben'), const Offset(-700, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Ben'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    final tops = [
      for (final name in ['Asha', 'Ben', 'Chitra'])
        tester.getTopLeft(find.text(name)).dy,
    ];
    expect(tops, [...tops]..sort());
  });

  testWidgets('several deletes share one bar and one undo', (tester) async {
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Asha');
    await tapDelete(tester, 'Chitra');
    expect(find.text('2 items deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Chitra'), findsOneWidget);
  });

  testWidgets('a failed delete brings the row back with a message', (
    tester,
  ) async {
    fails = true;
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Ben');
    await finishWait(tester);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text("Couldn't delete the item"), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't delete the item"), findsNothing);
  });

  testWidgets('leaving the screen sends the waiting delete', (tester) async {
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Ben');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(sent, ['Ben']);
  });

  testWidgets('going to the background sends the waiting delete', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Ben');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(sent, ['Ben']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  });

  testWidgets('screen reader users get more time', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(accessibleNavigation: true),
        child: app(),
      ),
    );
    await tapDelete(tester, 'Ben');
    await tester.pump(const Duration(seconds: 15));
    expect(sent, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    expect(sent, ['Ben']);
    await tester.pumpAndSettle();
  });

  testWidgets('the message and the undo button are announced', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Ben');
    expect(
      tester.getSemantics(find.text('Item deleted')),
      isSemantics(label: 'Item deleted', isLiveRegion: true),
    );
    expect(
      tester.getSemantics(find.text('Undo')),
      isSemantics(label: 'Undo', isButton: true, hasTapAction: true),
    );
    await finishWait(tester);
    semantics.dispose();
  });

  testWidgets('swiping can be turned off', (tester) async {
    await tester.pumpWidget(app(swipeToDelete: false));
    await tester.drag(find.text('Ben'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(find.text('Ben'), findsOneWidget);
  });

  testWidgets('onDelete may call setState when the list is removed', (
    tester,
  ) async {
    var show = true;
    late StateSetter setParent;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) {
            setParent = setState;
            if (!show) return const SizedBox();
            return UndoableList<String>(
              items: const ['Asha'],
              idOf: (item) => item,
              onDelete: (item) async => setState(() => sent.add(item)),
              itemBuilder: (context, item, delete) =>
                  GestureDetector(onTap: delete, child: Text(item)),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Asha'));
    await tester.pump();
    setParent(() => show = false);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(sent, ['Asha']);
  });

  testWidgets('deleting one row does not build the others again', (
    tester,
  ) async {
    final built = <String>[];
    await tester.pumpWidget(
      host(
        UndoableList<String>(
          items: const ['Asha', 'Ben', 'Chitra'],
          idOf: (item) => item,
          onDelete: (_) async {},
          itemBuilder: (context, item, delete) {
            built.add(item);
            return GestureDetector(
              key: ValueKey('delete $item'),
              onTap: delete,
              child: SizedBox(height: 56, child: Text(item)),
            );
          },
        ),
      ),
    );
    built.clear();
    await tapDelete(tester, 'Ben');
    expect(find.text('Ben'), findsNothing);
    expect(built, isNot(contains('Asha')));
    expect(built, isNot(contains('Chitra')));

    await finishWait(tester);
    expect(built, isNot(contains('Asha')));
    expect(built, isNot(contains('Chitra')));
  });

  testWidgets('rows keep their state when the list changes above them', (
    tester,
  ) async {
    Widget list(List<String> items) => host(
      UndoableList<String>(
        items: items,
        idOf: (item) => item,
        onDelete: (_) async {},
        itemBuilder: (context, item, delete) => _Counter(item),
      ),
    );
    State<StatefulWidget> stateOf(String item) => tester.state(
      find.byWidgetPredicate((w) => w is _Counter && w.name == item),
    );

    await tester.pumpWidget(list(['Asha', 'Ben', 'Chitra', 'Dev']));
    final chitra = stateOf('Chitra');
    final dev = stateOf('Dev');

    await tester.pumpWidget(list(['Asha', 'Chitra', 'Dev']));
    expect(find.text('Ben'), findsNothing);
    expect(stateOf('Chitra'), same(chitra));
    expect(stateOf('Dev'), same(dev));

    await tester.pumpWidget(list(['Dev']));
    expect(stateOf('Dev'), same(dev));

    await tester.pumpWidget(list(['New', 'Asha', 'Dev', 'Chitra']));
    expect(stateOf('Dev'), same(dev));
    expect(tester.getTopLeft(find.text('Dev')).dy, 2 * 56);
  });

  testWidgets('leaving while a delete is running reports no error', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tapDelete(tester, 'Ben');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(sent, ['Ben']);
    expect(tester.takeException(), isNull);
  });
}

class _Counter extends StatefulWidget {
  const _Counter(this.name);

  final String name;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 56, child: Text(widget.name));
}
