// External Imports
import 'package:bindays_client/models/address.dart';
import 'package:bindays_client/models/bin.dart';
import 'package:bindays_client/models/bin_day.dart';
import 'package:bindays_client/models/collector.dart';
import 'package:flutter_test/flutter_test.dart';

// Internal Imports
import 'package:bindays_app/data/home_widget_manager.dart';
import 'package:bindays_app/data/models/saved_location.dart';

SavedLocation _location(List<BinDay> binDays) {
  const address = Address(
    property: '12',
    street: 'Oak Street',
    town: 'Leeds',
    postcode: 'LS1 1AA',
    uid: 'uid-1',
  );
  return SavedLocation(
    id: 'loc-1',
    name: 'Home',
    collector: Collector(
      name: 'Test Council',
      websiteUrl: Uri.parse('https://example.com'),
      govUkId: 'gov-1',
      govUkUrl: Uri.parse('https://gov.uk/gov-1'),
      version: 1,
    ),
    address: address,
    binDays: binDays,
  );
}

BinDay _binDay(DateTime date, List<Bin> bins) {
  return BinDay(date: date, address: const Address(), bins: bins);
}

void main() {
  group('HomeWidgetManager.buildPayload', () {
    test('has no location when nothing is set up', () {
      final payload = HomeWidgetManager.buildPayload(null);
      expect(payload['location'], isNull);
      expect(payload['collections'], isEmpty);
    });

    test('includes upcoming collections sorted, dropping past ones', () {
      final now = DateTime(2026, 12, 3, 15, 30); // Thursday afternoon
      final payload = HomeWidgetManager.buildPayload(
        _location([
          _binDay(DateTime(2026, 12, 10), const [
            Bin(name: 'Recycling', colour: 'Blue', keys: ['r']),
          ]),
          _binDay(DateTime(2026, 12, 1), const [
            Bin(name: 'Old', colour: 'Red', keys: ['o']),
          ]),
          _binDay(DateTime(2026, 12, 3), const [
            Bin(name: 'General Waste', colour: 'Black', keys: ['g']),
            Bin(
              name: 'Garden',
              colour: 'Green',
              colourHex: '#123456',
              keys: ['gd'],
            ),
          ]),
        ]),
        now: now,
      );

      expect(payload['location'], 'Home');
      final collections = payload['collections'] as List;
      expect(collections.map((c) => c['date']), ['2026-12-03', '2026-12-10']);

      final todayBins = collections.first['bins'] as List;
      expect(todayBins.map((b) => b['name']), ['General Waste', 'Garden']);
      expect(todayBins.first['type'], 'Black Bin');
      expect(todayBins.first['colour'], 0xFF000000);
      expect(todayBins.last['colour'], 0xFF123456);
    });
  });
}
