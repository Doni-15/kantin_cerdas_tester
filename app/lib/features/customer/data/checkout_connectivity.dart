import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final checkoutOfflineProvider = StreamProvider.autoDispose<bool>((ref) async* {
  final connectivity = Connectivity();
  bool offline(List<ConnectivityResult> values) =>
      values.isEmpty ||
      values.every((value) => value == ConnectivityResult.none);
  yield offline(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(offline).distinct();
});
