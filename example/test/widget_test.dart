import 'package:flutter_test/flutter_test.dart';
import 'package:undoable_list_example/main.dart';

void main() {
  testWidgets('shows the leads', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    expect(find.text('Priya Nair'), findsOneWidget);
  });
}
