import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:slam_test/src/core/services/ar_service.dart';

/// Provides a shared AR/3D service for loading USDZ models.
final arServiceProvider = Provider<ArService>((_) => ArService());
