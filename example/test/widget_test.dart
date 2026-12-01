import 'package:flutter_test/flutter_test.dart';
import 'package:location_picker_flutter_map/location_picker_flutter_map.dart';

import 'package:example/main.dart';

void main() {
  testWidgets('Example app renders the location picker', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.byType(FlutterLocationPicker), findsOneWidget);
  });
}
