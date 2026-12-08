import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/text_format.dart';
import '../../l10n/app_localizations.dart';
import 'desktop_shortcuts.dart';
import 'link_text.dart';
import 'rich_message_controller.dart';

class MessageLinkShortcuts extends StatelessWidget {
  const MessageLinkShortcuts({
    super.key,
    required this.controller,
    this.enabled = true,
    required this.child,
  });

  final RichMessageController controller;
  final bool enabled;
  final Widget child;

  bool _applyFormat(TextFormat? format) {
    if (format == null) return false;
    controller.toggleFormat(format);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return DesktopShortcuts(
      onCommandK: enabled
          ? () {
              final selection = controller.linkSelection;
              if (selection == null) return false;
              unawaited(editMessageLink(context, controller, selection));
              return true;
            }
          : null,
      onCommandKey: (key) => _applyFormat(switch (key) {
        LogicalKeyboardKey.keyB => TextFormat.strong,
        LogicalKeyboardKey.keyI => TextFormat.emphasized,
        LogicalKeyboardKey.keyU => TextFormat.underline,
        _ => null,
      }),
      onShiftCommandKey: (key) => _applyFormat(switch (key) {
        LogicalKeyboardKey.keyX => TextFormat.strikethrough,
        LogicalKeyboardKey.period ||
        LogicalKeyboardKey.greater => TextFormat.quote,
        LogicalKeyboardKey.keyM => TextFormat.monospaced,
        _ => null,
      }),
      child: child,
    );
  }
}

Future<void> editMessageLink(
  BuildContext context,
  RichMessageController controller,
  TextSelection selection,
) async {
  final text = controller.text;
  final initialUrl = controller.linkForSelection(selection);
  final field = GlobalKey<FormFieldState<String>>();
  final result = await showDialog<({String? url})>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      void save() {
        final state = field.currentState;
        if (state == null || !state.validate()) return;
        Navigator.of(context).pop((url: _validLink(state.value)));
      }

      return AlertDialog(
        title: Text(l10n.composerLinkTitle),
        content: TextFormField(
          key: field,
          initialValue: initialUrl,
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          decoration: const InputDecoration(hintText: 'https://'),
          validator: (value) =>
              _validLink(value) == null ? l10n.composerLinkInvalid : null,
          onFieldSubmitted: (_) => save(),
        ),
        actions: [
          if (initialUrl != null)
            TextButton(
              onPressed: () => Navigator.of(context).pop((url: null)),
              child: Text(l10n.composerLinkRemove),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.chatInfoActionCancel),
          ),
          FilledButton(onPressed: save, child: Text(l10n.editProfileSave)),
        ],
      );
    },
  );
  if (result == null || !context.mounted || controller.text != text) return;
  controller.setLink(selection, result.url);
}

String? _validLink(String? value) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty || RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(raw)) return null;
  final target = linkTarget(raw);
  final uri = Uri.tryParse(target);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      !const {'http', 'https', 'komet', 'max'}.contains(uri.scheme)) {
    return null;
  }
  return target;
}
