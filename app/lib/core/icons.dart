import 'package:material_ui/material_ui.dart';

/// Category icons are stored in the database as a short key, not as an
/// IconData. Flutter strips unused icons from release builds ("tree shaking"),
/// and it can only do that when every icon is a compile-time constant, like
/// the ones listed here.
const Map<String, IconData> categoryIcons = {
  // income
  'salary': Icons.payments_outlined,
  'business': Icons.storefront_outlined,
  'freelance': Icons.laptop_mac_outlined,
  'gift': Icons.card_giftcard_outlined,
  'returns': Icons.trending_up,
  'refund': Icons.replay,
  'other_in': Icons.add_card_outlined,
  // expense
  'food': Icons.restaurant_outlined,
  'transport': Icons.directions_bus_outlined,
  'rent': Icons.home_outlined,
  'utilities': Icons.bolt_outlined,
  'family': Icons.family_restroom_outlined,
  'health': Icons.local_hospital_outlined,
  'education': Icons.school_outlined,
  'entertainment': Icons.movie_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'charity': Icons.volunteer_activism_outlined,
  'bank_charges': Icons.account_balance_outlined,
  'loan_interest': Icons.percent,
  'misc': Icons.more_horiz,
  // more choices for your own categories
  'car': Icons.directions_car_outlined,
  'baby': Icons.child_friendly_outlined,
  'beauty': Icons.spa_outlined,
  'electronics': Icons.devices_outlined,
  'insurance': Icons.health_and_safety_outlined,
  'pets': Icons.pets_outlined,
  'travel': Icons.flight_outlined,
  'fitness': Icons.fitness_center_outlined,
  'phone': Icons.smartphone_outlined,
  'gift_out': Icons.redeem_outlined,
  'tools': Icons.handyman_outlined,
  'coffee': Icons.local_cafe_outlined,
};

IconData iconFor(String key) => categoryIcons[key] ?? Icons.label_outline;
