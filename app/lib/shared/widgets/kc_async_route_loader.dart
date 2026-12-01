import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';

class KcAsyncRouteLoader<T> extends ConsumerStatefulWidget {
  const KcAsyncRouteLoader({
    super.key,
    required this.load,
    required this.loadingMessage,
    required this.builder,
  });

  final Future<T> Function() load;
  final String loadingMessage;
  final Widget Function(BuildContext context, T data, VoidCallback reload)
  builder;

  @override
  ConsumerState<KcAsyncRouteLoader<T>> createState() =>
      _KcAsyncRouteLoaderState<T>();
}

class _KcAsyncRouteLoaderState<T> extends ConsumerState<KcAsyncRouteLoader<T>> {
  T? _data;
  String? _error;
  bool _loading = true;
  int _fetchSeq = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_fetch());
  }

  Future<void> _fetch() async {
    if (!mounted) return;
    final epoch = ref.read(kcSessionEpochProvider);

    if (epoch.isTerminating) return;

    final capturedEpoch = epoch.current;
    final seq = ++_fetchSeq;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await widget.load();
      if (!mounted ||
          seq != _fetchSeq ||
          !ref.read(kcSessionEpochProvider).isValid(capturedEpoch)) {
        return;
      }

      setState(() {
        _data = result;
        _loading = false;
      });
    } on KcApiException catch (error) {
      if (!mounted ||
          seq != _fetchSeq ||
          !ref.read(kcSessionEpochProvider).isValid(capturedEpoch)) {
        return;
      }

      setState(() {
        _error = error.safeUserMessage;
        _loading = false;
      });
    } catch (_) {
      if (!mounted ||
          seq != _fetchSeq ||
          !ref.read(kcSessionEpochProvider).isValid(capturedEpoch)) {
        return;
      }

      setState(() {
        _error = 'Gagal memuat data. Coba lagi.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: KcLoadingState(message: widget.loadingMessage),
      );
    }

    if (_error != null && _data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: KcEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Gagal memuat halaman',
          description: _error,
          actionLabel: 'Coba Lagi',
          onAction: _fetch,
        ),
      );
    }

    return widget.builder(context, _data as T, _fetch);
  }
}
