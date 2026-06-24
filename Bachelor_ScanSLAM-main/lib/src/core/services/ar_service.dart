import 'package:flutter_viewer_usdz/flutter_viewer_usdz.dart';

/// Simple AR/3D service to validate and load USDZ models safely.
class ArService {
  ArService({FlutterViewerUsdz? viewer})
    : _viewer = viewer ?? FlutterViewerUsdz();
  final FlutterViewerUsdz _viewer;

  /// Returns true if loaded, false if not. Validates scheme/extension first.
  Future<bool> loadUsdzFromUrl(String? url) async {
    if (url == null || url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return false;

    // Allow query params; just ensure the path ends with .usdz
    final path = uri.path.toLowerCase();
    if (!path.endsWith('.usdz')) return false;

    return _viewer.loadUSDZFileFromUrl(url);
  }
}
