import 'package:flutter/material.dart';

/// Locks both system back and page actions until session teardown completes.
class KcLogoutGuard extends StatelessWidget {
  const KcLogoutGuard({
    super.key,
    required this.isLoggingOut,
    required this.child,
  });
  final bool isLoggingOut;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !isLoggingOut,
    child: ExcludeFocus(
      excluding: isLoggingOut,
      child: AbsorbPointer(absorbing: isLoggingOut, child: child),
    ),
  );
}
