import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:location_picker_flutter_map/location_picker_flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Fake geolocator whose position request completes only when the test says so.
class _FakeGeolocator extends GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  /// The picker's in-flight position request, created inside the test zone.
  Completer<Position>? pending;
  int positionRequests = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => null;

  @override
  Stream<ServiceStatus> getServiceStatusStream() =>
      Stream.value(ServiceStatus.enabled);

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream.empty();

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    // The location-marker layer also asks for a position; only count and
    // control the picker's own requests (they use a 10s time limit).
    if (locationSettings?.timeLimit != const Duration(seconds: 10)) {
      return Completer<Position>().future;
    }
    positionRequests++;
    return (pending = Completer<Position>()).future;
  }
}

Position _position(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026),
  accuracy: 1,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

Widget _picker({LatLong? initPosition, bool trackMyPosition = false}) =>
    MaterialApp(
      home: Scaffold(
        body: FlutterLocationPicker(
          userAgent: 'location_picker_flutter_map_test/1.0',
          initPosition: initPosition,
          trackMyPosition: trackMyPosition,
          onPicked: (_) {},
          onError: (_) {},
        ),
      ),
    );

FloatingActionButton _locationButton(WidgetTester tester) =>
    tester.widget<FloatingActionButton>(
      find.ancestor(
        of: find.byIcon(Icons.my_location).hitTestable().evaluate().isEmpty
            ? find.byType(CircularProgressIndicator).last
            : find.byIcon(Icons.my_location),
        matching: find.byType(FloatingActionButton),
      ),
    );

/// Lets real I/O (the stubbed reverse-geocoding HTTP call) finish and pumps
/// frames. `pumpAndSettle` can't be used: spinners animate indefinitely.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late _FakeGeolocator geolocator;

  setUpAll(() {
    // flutter_map's built-in tile cache asks path_provider for a directory.
    final cacheDir = Directory.systemTemp.createTempSync('lpfm_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => cacheDir.path,
        );
  });

  setUp(() {
    geolocator = _FakeGeolocator();
    GeolocatorPlatform.instance = geolocator;
  });

  testWidgets(
    'location button shows a spinner and ignores taps while locating',
    (tester) async {
      await tester.pumpWidget(_picker(initPosition: const LatLong(52.5, 13.4)));
      await _settle(tester);

      await tester.tap(find.byIcon(Icons.my_location));
      await tester.pump();

      expect(find.byIcon(Icons.my_location), findsNothing);
      expect(_locationButton(tester).onPressed, isNull);
      expect(geolocator.positionRequests, 1);

      geolocator.pending!.complete(_position(48.1, 11.6));
      await _settle(tester);

      expect(find.byIcon(Icons.my_location), findsOneWidget);
      expect(_locationButton(tester).onPressed, isNotNull);
    },
  );

  testWidgets('location button recovers when locating fails', (tester) async {
    await tester.pumpWidget(_picker(initPosition: const LatLong(52.5, 13.4)));
    await _settle(tester);

    await tester.tap(find.byIcon(Icons.my_location));
    await _settle(tester);
    geolocator.pending!.completeError(TimeoutException('no fix'));
    await _settle(tester);

    expect(find.byIcon(Icons.my_location), findsOneWidget);
    expect(_locationButton(tester).onPressed, isNotNull);
  });

  testWidgets(
    'trackMyPosition still locates the user when initPosition is set',
    (tester) async {
      await tester.pumpWidget(
        _picker(initPosition: const LatLong(52.5, 13.4), trackMyPosition: true),
      );
      await _settle(tester);

      expect(geolocator.positionRequests, 1);

      geolocator.pending!.complete(_position(48.1, 11.6));
      await _settle(tester);
    },
  );
}
