import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/daily_explorer/services/location_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDevice implements DeviceLocationSource {
  _FakeDevice(this.result, {this.throws = false});
  LocationData? result;
  bool throws;
  int calls = 0;

  @override
  Future<LocationData?> currentPosition() async {
    calls++;
    if (throws) throw Exception('no plugin');
    return result;
  }

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openLocationSettings() async {}
}

final _gps = LocationData(
  latitude: 51.5,
  longitude: -0.12,
  accuracy: 20,
  timestamp: DateTime(2026),
  address: 'Current location',
);

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: '''
HOME_LATITUDE=23.8103
HOME_LONGITUDE=90.4125
HOME_LOCATION_NAME=Dhaka
''');
    SharedPreferences.setMockInitialValues({});
  });

  test('uses GPS when it gives a position', () async {
    final service = LocationService.forTesting(_FakeDevice(_gps));
    final location = await service.getCurrentLocation();
    expect(location!.latitude, 51.5);
    expect(service.lastSource, LocationSource.gps);
  });

  test('falls back to the home location when GPS gives nothing', () async {
    final service = LocationService.forTesting(_FakeDevice(null));
    final location = await service.getCurrentLocation();
    expect(location!.address, 'Dhaka');
    expect(service.lastSource, LocationSource.home);
  });

  test('falls back to the home location when GPS throws', () async {
    final service = LocationService.forTesting(_FakeDevice(_gps, throws: true));
    final location = await service.getCurrentLocation();
    expect(location!.latitude, closeTo(23.81, 0.01));
  });

  test('does not ask for GPS when the setting is off', () async {
    SharedPreferences.setMockInitialValues(
        {LocationService.useDeviceLocationKey: false});
    final device = _FakeDevice(_gps);
    final service = LocationService.forTesting(device);
    final location = await service.getCurrentLocation();
    expect(device.calls, 0);
    expect(location!.address, 'Dhaka');
  });

  test('caches for a few minutes unless forced', () async {
    final device = _FakeDevice(_gps);
    final service = LocationService.forTesting(device);
    await service.getCurrentLocation();
    await service.getCurrentLocation();
    expect(device.calls, 1);
    await service.getCurrentLocation(forceRefresh: true);
    expect(device.calls, 2);
  });
}
