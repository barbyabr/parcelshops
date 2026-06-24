import 'package:flutter/material.dart';
import 'package:flutter_viewer_usdz/flutter_viewer_usdz.dart';

/// Minimal wrapper around the USDZ viewer plugin to prevent recursion.
/// Loads the model and shows a simple status while the plugin does its work.
class UsdzViewer extends StatefulWidget {
  final String modelUrl; // Firebase Storage URL

  const UsdzViewer({super.key, required this.modelUrl});

  @override
  State<UsdzViewer> createState() => _UsdzViewerState();
}

class _UsdzViewerState extends State<UsdzViewer> {
  final _viewer = FlutterViewerUsdz();
  late Future<bool> _loadFuture;

  @override
  void initState() {
    super.initState();
    _loadFuture = _viewer.loadUSDZFileFromUrl(widget.modelUrl);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _loadFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == false) {
          return const Center(child: Text('Unable to load 3D model.'));
        }
        // The plugin renders its own view after loading; this placeholder
        // keeps the tree happy if the caller embeds the widget.
        return const SizedBox.shrink();
      },
    );
  }
}
