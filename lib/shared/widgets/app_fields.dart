import 'package:flutter/material.dart';

import '../../app/theme/app_tokens.dart';
import '../theme/app_icons.dart';
import 'app_controls.dart';

/// Capsule search field with leading `AppIcons.search` and accessible
/// `MergeSemantics` clear button (`AppIcons.close`, tooltip `'清除搜索'`).
/// Accepts either an external [controller] or a declarative [value].
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    this.controller,
    this.value,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.focusNode,
    this.autofocus = false,
    this.enabled = true,
    this.maxLength = 200,
  });

  final TextEditingController? controller;
  final String? value;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool enabled;
  final int maxLength;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  TextEditingController? _internalController;
  late bool _hasText;

  TextEditingController get _effectiveController =>
      widget.controller ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController(text: widget.value ?? '');
    }
    _hasText = _effectiveController.text.isNotEmpty;
    _effectiveController.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _internalController)?.removeListener(
        _handleControllerChanged,
      );
      if (widget.controller == null) {
        _internalController = TextEditingController(
          text: widget.value ?? oldWidget.controller?.text ?? '',
        );
      } else {
        _internalController?.dispose();
        _internalController = null;
      }
      _effectiveController.addListener(_handleControllerChanged);
      _hasText = _effectiveController.text.isNotEmpty;
    } else if (widget.controller == null &&
        widget.value != null &&
        widget.value != oldWidget.value &&
        widget.value != _effectiveController.text) {
      final next = widget.value!;
      _effectiveController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      _hasText = next.isNotEmpty;
    }
  }

  @override
  void dispose() {
    _effectiveController.removeListener(_handleControllerChanged);
    _internalController?.dispose();
    super.dispose();
  }

  void _handleControllerChanged() {
    final nextHasText = _effectiveController.text.isNotEmpty;
    if (_hasText != nextHasText && mounted) {
      setState(() => _hasText = nextHasText);
    }
  }

  void _handleClear() {
    _effectiveController.clear();
    widget.onChanged?.call('');
    if (widget.onClear != null) {
      widget.onClear!();
    } else {
      widget.onSubmitted?.call('');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    const pillRadius = BorderRadius.all(Radius.circular(AppTokens.pillRadius));
    final restingBorder = OutlineInputBorder(
      borderRadius: pillRadius,
      borderSide: highContrast
          ? BorderSide(color: colors.outline)
          : BorderSide.none,
    );
    final disabledBorder = OutlineInputBorder(
      borderRadius: pillRadius,
      borderSide: highContrast
          ? BorderSide(color: colors.outlineVariant)
          : BorderSide.none,
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: pillRadius,
      borderSide: BorderSide(color: colors.primary, width: 1.5),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: AppSegments.heightFor(context)),
      child: TextField(
        controller: _effectiveController,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        enabled: widget.enabled,
        maxLength: widget.maxLength,
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        style: theme.textTheme.bodyMedium?.copyWith(height: 1.25),
        decoration: InputDecoration(
          hintText: widget.hintText,
          filled: true,
          fillColor: colors.surfaceContainerHigh,
          counterText: '',
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: restingBorder,
          enabledBorder: restingBorder,
          disabledBorder: disabledBorder,
          focusedBorder: focusedBorder,
          prefixIconConstraints: const BoxConstraints.tightFor(width: 36),
          prefixIcon: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Icon(
              AppIcons.search,
              size: 20,
              color: widget.enabled
                  ? colors.onSurfaceVariant
                  : colors.onSurface.withValues(alpha: .38),
            ),
          ),
          suffixIconConstraints: const BoxConstraints(),
          // One merged semantics node inside the field's suffix prevents an
          // inverted child rect when the field is partially scrolled away.
          suffixIcon: !_hasText || !widget.enabled
              ? null
              : MergeSemantics(
                  child: Theme(
                    data: theme.copyWith(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: AppButton.icon(
                      tooltip: '清除搜索',
                      icon: const Icon(AppIcons.close, size: 18),
                      onPressed: _handleClear,
                    ),
                  ),
                ),
        ),
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted == null
            ? null
            : (text) => widget.onSubmitted!(text.trim()),
      ),
    );
  }
}
