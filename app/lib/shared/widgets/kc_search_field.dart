import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Input pencarian terpisah dengan ikon cari dan tombol hapus teks.
class KcSearchField extends StatefulWidget {
  const KcSearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText = 'Cari kantin atau menu',
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onCleared,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String hintText;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onCleared;

  @override
  State<KcSearchField> createState() => _KcSearchFieldState();
}

class _KcSearchFieldState extends State<KcSearchField> {
  TextEditingController? _internalController;

  TextEditingController get _effectiveController =>
      widget.controller ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController();
    }
    _effectiveController.addListener(_handleTextChanged);
  }

  @override
  void didUpdateWidget(covariant KcSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      final oldController = oldWidget.controller ?? _internalController;
      oldController?.removeListener(_handleTextChanged);
      if (widget.controller != null) {
        _internalController?.dispose();
        _internalController = null;
      } else {
        _internalController ??= TextEditingController();
      }
      _effectiveController.addListener(_handleTextChanged);
    }
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_handleTextChanged);
    _internalController?.dispose();
    super.dispose();
  }

  void _handleTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _clearQuery() {
    _effectiveController.clear();
    widget.onChanged?.call('');
    widget.onCleared?.call();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasText = _effectiveController.text.isNotEmpty;

    return TextField(
      controller: _effectiveController,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      scrollPadding: const EdgeInsets.all(KcSpacing.lg),
      style: textTheme.bodyLarge,
      decoration: InputDecoration(
        hintText: widget.hintText,
        prefixIcon: const Icon(Icons.search_rounded, semanticLabel: 'Cari'),
        suffixIcon: hasText && widget.enabled
            ? IconButton(
                onPressed: _clearQuery,
                tooltip: 'Hapus pencarian',
                constraints: const BoxConstraints(
                  minWidth: KcSizes.minimumTouchTarget,
                  minHeight: KcSizes.minimumTouchTarget,
                ),
                icon: const Icon(
                  Icons.close_rounded,
                  semanticLabel: 'Hapus pencarian',
                ),
              )
            : null,
        constraints: const BoxConstraints(
          minHeight: KcSizes.minimumTouchTarget,
        ),
      ),
    );
  }
}
