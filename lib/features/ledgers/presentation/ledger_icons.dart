import 'package:flutter/material.dart';

/// Curated icon and color catalog for ledgers and sub-ledgers.
abstract final class LedgerIconCatalog {
  static const Map<String, IconData> icons = {
    'folder': Icons.folder_outlined,
    'restaurant': Icons.restaurant_outlined,
    'coffee': Icons.coffee_outlined,
    'shopping_cart': Icons.shopping_cart_outlined,
    'shopping_bag': Icons.shopping_bag_outlined,
    'directions_car': Icons.directions_car_outlined,
    'bolt': Icons.bolt_outlined,
    'medical_services': Icons.medical_services_outlined,
    'work': Icons.work_outline_rounded,
    'storefront': Icons.storefront_outlined,
    'add_circle_outline': Icons.add_circle_outline_rounded,
    'home': Icons.home_outlined,
    'flight': Icons.flight_outlined,
    'school': Icons.school_outlined,
    'pets': Icons.pets_outlined,
    'fitness_center': Icons.fitness_center_outlined,
    'savings': Icons.savings_outlined,
    'account_balance': Icons.account_balance_outlined,
    'category': Icons.category_outlined,
  };

  static const List<int> paletteColors = [
    0xFF6D28D9,
    0xFFDC2626,
    0xFFEA580C,
    0xFFD97706,
    0xFF15803D,
    0xFF059669,
    0xFF0D9488,
    0xFF2563EB,
    0xFF9333EA,
    0xFF64748B,
  ];

  static IconData resolve(String key) => icons[key] ?? Icons.folder_outlined;

  static const Map<String, String> emojis = {
    'folder': '📁',
    'restaurant': '🍔',
    'coffee': '☕',
    'shopping_cart': '🛒',
    'shopping_bag': '🛍️',
    'directions_car': '🚕',
    'bolt': '⚡',
    'medical_services': '💊',
    'work': '💼',
    'storefront': '🏪',
    'add_circle_outline': '✨',
    'home': '🏠',
    'flight': '✈️',
    'school': '🎓',
    'pets': '🐾',
    'fitness_center': '🏋️',
    'savings': '💰',
    'account_balance': '🏦',
    'category': '🧾',
  };

  static String emojiFor(String key) {
    final mapped = emojis[key];
    if (mapped != null) return mapped;
    final trimmed = key.trim();
    if (trimmed.isNotEmpty && !RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(trimmed)) {
      return trimmed;
    }
    return '✨';
  }
}
