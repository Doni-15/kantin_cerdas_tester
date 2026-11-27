import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Input form standar Kantin Cerdas dengan label eksplisit, error inline,
/// dukungan obscureText + toggle visibilitas kata sandi, dan tidak menghapus
/// nilai input ketika terjadi error validasi.
class KcFormField extends StatefulWidget {
  const KcFormField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.hintText,
    this.helperText,
    this.errorText,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.prefixIcon,
    this.suffixIcon,
    this.validator,
    this.autovalidateMode,
    this.onChanged,
    this.onFieldSubmitted,
  }) : assert(
         controller == null || initialValue == null,
         'Gunakan salah satu antara controller atau initialValue.',
       );

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode? autovalidateMode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<KcFormField> createState() => _KcFormFieldState();
}

class _KcFormFieldState extends State<KcFormField> {
  late bool _isObscured;

  @override
  void initState() {
    super.initState();
    _isObscured = widget.obscureText;
  }

  @override
  void didUpdateWidget(covariant KcFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.obscureText != widget.obscureText) {
      _isObscured = widget.obscureText;
    }
  }

  void _toggleObscure() {
    setState(() {
      _isObscured = !_isObscured;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;

    final labelColor = widget.enabled
        ? colors.onSurface
        : colors.onSurface.withValues(alpha: 0.38);

    final Widget? resolvedSuffix = widget.obscureText
        ? IconButton(
            onPressed: widget.enabled ? _toggleObscure : null,
            tooltip: _isObscured
                ? 'Tampilkan kata sandi'
                : 'Sembunyikan kata sandi',
            constraints: const BoxConstraints(
              minWidth: KcSizes.minimumTouchTarget,
              minHeight: KcSizes.minimumTouchTarget,
            ),
            icon: Icon(
              _isObscured
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              semanticLabel: _isObscured
                  ? 'Tampilkan kata sandi'
                  : 'Sembunyikan kata sandi',
            ),
          )
        : widget.suffixIcon;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: textTheme.labelLarge?.copyWith(color: labelColor),
        ),
        const SizedBox(height: KcSpacing.xs),
        TextFormField(
          controller: widget.controller,
          initialValue: widget.initialValue,
          focusNode: widget.focusNode,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          obscureText: widget.obscureText ? _isObscured : false,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          autofillHints: widget.autofillHints,
          inputFormatters: widget.inputFormatters,
          maxLines: widget.obscureText ? 1 : widget.maxLines,
          minLines: widget.obscureText ? 1 : widget.minLines,
          maxLength: widget.maxLength,
          validator: widget.validator,
          autovalidateMode: widget.autovalidateMode,
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onFieldSubmitted,
          scrollPadding: const EdgeInsets.all(KcSpacing.lg),
          style: textTheme.bodyLarge,
          decoration: InputDecoration(
            hintText: widget.hintText,
            helperText: widget.helperText,
            errorText: widget.errorText,
            prefixIcon: widget.prefixIcon,
            suffixIcon: resolvedSuffix,
            constraints: const BoxConstraints(
              minHeight: KcSizes.minimumTouchTarget,
            ),
          ),
        ),
      ],
    );
  }
}
