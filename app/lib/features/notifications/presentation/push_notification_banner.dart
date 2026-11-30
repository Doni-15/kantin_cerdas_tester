import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

void showPushForegroundBanner({
  required BuildContext context,
  required WidgetRef ref,
  required bool Function() isMounted,
  required IncomingPushMessage message,
  required Future<void> Function(IncomingPushMessage tapped) onTap,
}) {
  if (!isMounted()) return;
  final epoch = ref.read(kcSessionEpochProvider);
  final generation = epoch.current;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text('Pembaruan pesanan tersedia.'),
        action: SnackBarAction(
          label: 'Lihat',
          onPressed: () {
            if (epoch.isValid(generation)) {
              unawaited(onTap(message.asTap()));
            }
          },
        ),
      ),
    );
}
