import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Radius values that govern how far the app looks for nearby donations and
/// events. These are owned by the backend — populated/updated in the
/// `config/app_settings` Firestore document — so they can be tuned without
/// shipping an app release.
///
/// [fallback] is used only while that document hasn't loaded yet (or a field
/// is missing). It is a loading placeholder, not a substitute for backend
/// configuration — the backend must create/maintain `config/app_settings`
/// with these fields:
///   donationMapRadiusKm          (number, km)
///   donationMapFallbackRadiusKm  (number, km — used if nothing found within
///                                 donationMapRadiusKm)
///   eventRadiusKm                (number, km)
class AppRadiusConfig {
  final double donationMapRadiusKm;
  final double donationMapFallbackRadiusKm;
  final double eventRadiusKm;

  const AppRadiusConfig({
    required this.donationMapRadiusKm,
    required this.donationMapFallbackRadiusKm,
    required this.eventRadiusKm,
  });

  factory AppRadiusConfig.fromMap(Map<String, dynamic>? data) {
    return AppRadiusConfig(
      donationMapRadiusKm:
          (data?['donationMapRadiusKm'] as num?)?.toDouble() ??
          fallback.donationMapRadiusKm,
      donationMapFallbackRadiusKm:
          (data?['donationMapFallbackRadiusKm'] as num?)?.toDouble() ??
          fallback.donationMapFallbackRadiusKm,
      eventRadiusKm:
          (data?['eventRadiusKm'] as num?)?.toDouble() ??
          fallback.eventRadiusKm,
    );
  }

  static const fallback = AppRadiusConfig(
    donationMapRadiusKm: 20,
    donationMapFallbackRadiusKm: 1000,
    eventRadiusKm: 50,
  );
}

/// Live stream of `config/app_settings` — updates in the app automatically
/// if the backend changes a radius value, no app restart needed.
final appConfigProvider = StreamProvider<AppRadiusConfig>((ref) {
  return FirebaseFirestore.instance
      .collection('config')
      .doc('app_settings')
      .snapshots()
      .map((snap) => AppRadiusConfig.fromMap(snap.data()));
});
