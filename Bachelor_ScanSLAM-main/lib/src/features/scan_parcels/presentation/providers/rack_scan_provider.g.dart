// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rack_scan_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(RackScan)
const rackScanProvider = RackScanProvider._();

final class RackScanProvider
    extends $NotifierProvider<RackScan, RackScanState> {
  const RackScanProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'rackScanProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$rackScanHash();

  @$internal
  @override
  RackScan create() => RackScan();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RackScanState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RackScanState>(value),
    );
  }
}

String _$rackScanHash() => r'a6888c6ab1fb3fd95307a1aae087c1dcaaade757';

abstract class _$RackScan extends $Notifier<RackScanState> {
  RackScanState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final created = build();
    final ref = this.ref as $Ref<RackScanState, RackScanState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RackScanState, RackScanState>,
              RackScanState,
              Object?,
              Object?
            >;
    element.handleValue(ref, created);
  }
}
