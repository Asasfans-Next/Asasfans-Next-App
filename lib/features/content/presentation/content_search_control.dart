import 'package:flutter/material.dart';

import '../../../shared/theme/app_icons.dart';
import '../../../shared/widgets/app_controls.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../../../shared/widgets/app_fields.dart';

class ContentSearchControl extends StatelessWidget {
  const ContentSearchControl({
    required this.value,
    required this.hint,
    required this.onSubmitted,
    this.expanded = false,
    this.filter,
    super.key,
  });
  final String value;
  final String hint;
  final ValueChanged<String> onSubmitted;
  final bool expanded;

  /// The feed's filter action, beside the field (not inside it: a button in
  /// the field's suffix got inverted semantics once the field was partly
  /// scrolled away, and the field is too short for a 48 dp hit area).
  final Widget? filter;

  /// A feed's search row stays this wide on large windows, left-aligned.
  static const rowWidth = 560.0;

  @override
  Widget build(BuildContext context) => expanded
      ? SizedBox(
          width: 240,
          child: Row(
            spacing: 4,
            children: [
              Expanded(
                child: SizedBox(
                  height: AppSegments.heightFor(context),
                  child: AppSearchField(
                    value: value,
                    hintText: hint,
                    onSubmitted: onSubmitted,
                  ),
                ),
              ),
              ?filter,
            ],
          ),
        )
      : AppButton.icon(
          tooltip: '搜索',
          selected: value.isNotEmpty,
          icon: const Icon(AppIcons.search),
          onPressed: () async {
            final keyword = await showAppDialog<String>(
              context,
              builder: (_) => _SearchDialog(value: value, hint: hint),
            );
            if (keyword != null && context.mounted) onSubmitted(keyword);
          },
        );
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.value, required this.hint});
  final String value;
  final String hint;
  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  late final _controller = TextEditingController(text: widget.value);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    maxWidth: 448,
    title: const Text('搜索'),
    content: SizedBox(
      width: 400,
      child: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 200,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: widget.hint, counterText: ''),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
    ),
    actions: [
      AppButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      if (widget.value.isNotEmpty)
        AppButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('清除'),
        ),
      AppButton(
        primary: true,
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('搜索'),
      ),
    ],
  );
}
