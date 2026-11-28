import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lab13/main.dart';

void main() {
  testWidgets('Diary page shows title and buttons', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Narxoz Photo Journal'), findsOneWidget);
    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Pick Gallery'), findsOneWidget);
    expect(find.text('No entries yet'), findsOneWidget);
  });
}
