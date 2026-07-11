import 'package:flutter_test/flutter_test.dart';
import 'package:rush_escape/main.dart';

void main() {
  testWidgets('Rush Escape launches with stage list', (tester) async {
    await tester.pumpWidget(const RushEscapeApp());
    await tester.pumpAndSettle();

    expect(find.text('Rush Escape'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    expect(find.text('Parking Puzzle / Beginner'), findsOneWidget);
    expect(find.text('Stage Builder'), findsOneWidget);
  });
}
