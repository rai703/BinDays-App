// External Imports
import 'package:bindays_client/models/bin.dart';
import 'package:flutter/material.dart';

extension BinExtension on Bin {
  static const Map<String, Color> _binColours = {
    "Red": Colors.red,
    "Green": Colors.green,
    "Light Green": Colors.lightGreen,
    "Blue": Colors.blue,
    "Light Blue": Colors.lightBlue,
    "Black": Colors.black,
    "Grey": Colors.grey,
    "Yellow": Colors.yellow,
    "Orange": Colors.orange,
    "Purple": Colors.purple,
    "Pink": Colors.pink,
    "Brown": Colors.brown,
    "White": Colors.white,
  };

  /// Returns the bin colour and container type, e.g. "Brown Caddy".
  String toTypeString() {
    return "${colour.trim()} ${(type ?? "Bin").trim()}";
  }

  /// Returns the display colour for this bin, preferring the explicit hex
  /// colour, then the named colour, and falling back to grey.
  Color toColour() {
    final hex = colourHex;
    if (hex != null) {
      final value = int.tryParse(hex.replaceAll('#', '0xff'));
      if (value != null) return Color(value);
    }
    return _binColours[colour] ?? Colors.grey;
  }
}
