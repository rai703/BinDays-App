// External Imports
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

// Internal Imports
import 'package:bindays_app/data/models/saved_location.dart';
import 'package:bindays_app/extensions/bin_extension.dart';

/// Publishes the selected location's upcoming collections to the native home
/// screen widgets ("This Week" and "This & Next Week") on Android and iOS.
///
/// The widgets work out which collections fall in this week and next week
/// themselves, from the dates in the payload, so they stay correct as the week
/// rolls over even when the app has not been opened.
class HomeWidgetManager {
  /// App Group shared between the iOS app and its widget extension.
  static const String appGroupId = 'group.com.bindays.app';

  /// Key the payload JSON is stored under.
  static const String dataKey = 'bindays_widget_data';

  /// Android widget providers (fully qualified class names).
  static const List<String> _androidProviders = [
    'com.bindays.app.release.ThisWeekWidgetProvider',
    'com.bindays.app.release.TwoWeekWidgetProvider',
  ];

  /// iOS widget kinds.
  static const List<String> _iOSKinds = ['ThisWeekWidget', 'TwoWeekWidget'];

  /// How far ahead collections are included, so the widgets still have data
  /// for "next week" if background refreshes are delayed for a while.
  static const int _daysAhead = 42;

  static bool get _isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Builds the JSON payload read by the native widgets.
  ///
  /// Format:
  /// ```json
  /// {
  ///   "location": "Home",
  ///   "collections": [
  ///     {"date": "2026-12-04", "bins": [{"name": "General Waste", "type": "Black Bin", "colour": 4278190080}]}
  ///   ]
  /// }
  /// ```
  /// `location` is null when no address has been set up.
  @visibleForTesting
  static Map<String, dynamic> buildPayload(
    SavedLocation? location, {
    DateTime? now,
  }) {
    if (location == null) {
      return {'location': null, 'collections': <dynamic>[]};
    }

    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final cutoff = today.add(const Duration(days: _daysAhead));

    final binDays =
        (location.binDays ?? []).where((binDay) {
            final date = DateTime(
              binDay.date.year,
              binDay.date.month,
              binDay.date.day,
            );
            return !date.isBefore(today) && date.isBefore(cutoff);
          }).toList()
          ..sort((a, b) => a.date.compareTo(b.date));

    return {
      'location': location.shortName,
      'collections': [
        for (final binDay in binDays)
          {
            'date': _isoDate(binDay.date),
            'bins': [
              for (final bin in binDay.bins)
                {
                  'name': bin.name,
                  'type': bin.toTypeString(),
                  'colour': bin.toColour().toARGB32(),
                },
            ],
          },
      ],
    };
  }

  static String _isoDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  /// Saves the payload for [location] and asks every widget to redraw.
  ///
  /// Failures are swallowed: widgets are a nice-to-have and must never break
  /// saving locations or background refreshes.
  static Future<void> update(SavedLocation? location) async {
    if (!_isSupported) return;
    try {
      if (Platform.isIOS) {
        await HomeWidget.setAppGroupId(appGroupId);
      }
      await HomeWidget.saveWidgetData<String>(
        dataKey,
        jsonEncode(buildPayload(location)),
      );
      for (var i = 0; i < _androidProviders.length; i++) {
        await HomeWidget.updateWidget(
          qualifiedAndroidName: _androidProviders[i],
          iOSName: _iOSKinds[i],
        );
      }
    } catch (e) {
      debugPrint('Failed to update home widgets: $e');
    }
  }
}
