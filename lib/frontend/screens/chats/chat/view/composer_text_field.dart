import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/utils/text_format.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../widgets/message_link_editor.dart';
import '../../../../widgets/rich_message_controller.dart';

class ComposerTextField extends StatefulWidget {
  const ComposerTextField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.style,
    required this.decoration,
    required this.onSubmit,
    required this.onEditPrevious,
    required this.onCancelEdit,
    this.readOnly = false,
    this.allowLinkFormatting = true,
  });

  final RichMessageController controller;
  final FocusNode focusNode;
  final TextStyle style;
  final InputDecoration decoration;
  final VoidCallback onSubmit;
  final bool Function() onEditPrevious;
  final bool Function() onCancelEdit;
  final bool readOnly;
  final bool allowLinkFormatting;

  @override
  State<ComposerTextField> createState() => _ComposerTextFieldState();
}

class _ComposerTextFieldState extends State<ComposerTextField> {
  final DefaultSpellCheckService _spellChecker = DefaultSpellCheckService();
  Locale? _locale;
  Timer? _spellTimer;
  ({Locale locale, String text})? _spellRequest;
  bool _checking = false;
  bool _checkPending = false;

  bool get _spellCheckSupported {
    if (kIsWeb) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.android =>
        WidgetsBinding
            .instance
            .platformDispatcher
            .nativeSpellCheckServiceDefined,
      TargetPlatform.macOS => true,
      _ => false,
    };
  }

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      _spellChecker.spellCheckChannel = const MethodChannel(
        'ru.komet.app/composer_spellcheck',
      );
    }
    widget.controller.addListener(_scheduleSpellCheck);
    widget.focusNode.addListener(_scheduleSpellCheck);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _locale = Localizations.maybeLocaleOf(context);
    _scheduleSpellCheck();
  }

  @override
  void didUpdateWidget(ComposerTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_scheduleSpellCheck);
      widget.controller.addListener(_scheduleSpellCheck);
      _spellRequest = null;
    }
    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode.removeListener(_scheduleSpellCheck);
      widget.focusNode.addListener(_scheduleSpellCheck);
    }
    _scheduleSpellCheck();
  }

  @override
  void dispose() {
    _spellTimer?.cancel();
    widget.controller.removeListener(_scheduleSpellCheck);
    widget.focusNode.removeListener(_scheduleSpellCheck);
    super.dispose();
  }

  void _scheduleSpellCheck() {
    if (!_spellCheckSupported || !widget.focusNode.hasFocus) return;
    final locale = _locale;
    if (locale == null) return;
    final text = widget.controller.text;
    final request = (locale: locale, text: text);
    if (_spellRequest == request) return;
    _spellRequest = request;
    _spellTimer?.cancel();
    _checkPending = false;
    if (text.trim().isEmpty) return;
    _spellTimer = Timer(const Duration(milliseconds: 250), () {
      _checkPending = true;
      unawaited(_checkSpelling());
    });
  }

  Future<void> _checkSpelling() async {
    final request = _spellRequest;
    if (_checking || !_checkPending || request == null) return;
    _checkPending = false;
    _checking = true;
    try {
      final suggestions = await _spellChecker.fetchSpellCheckSuggestions(
        request.locale,
        request.text,
      );
      if (!mounted ||
          _spellRequest != request ||
          widget.controller.text != request.text ||
          suggestions == null) {
        return;
      }
      widget.controller.setSpellingSuggestions(suggestions);
    } finally {
      _checking = false;
      if (mounted && _checkPending) unawaited(_checkSpelling());
    }
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed ||
        keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final composing = widget.controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        widget.onCancelEdit()) {
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
        widget.onEditPrevious()) {
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      widget.onSubmit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _contextMenu(BuildContext context, EditableTextState editableState) {
    final controller = widget.controller;
    final l10n = AppLocalizations.of(context)!;
    final selection = controller.selection;
    final spelling = controller.spellingSuggestionAt(selection);
    final spellingItems = [
      if (spelling != null && !widget.readOnly)
        for (final replacement in spelling.suggestions.take(5))
          ContextMenuButtonItem(
            label: replacement,
            onPressed: () =>
                _replaceSpelling(editableState, spelling, replacement),
          ),
    ];
    final hasSelection =
        !widget.readOnly && selection.isValid && !selection.isCollapsed;
    final formatItems = <ContextMenuButtonItem>[];
    if (hasSelection) {
      for (final format in composerFormats) {
        final active = controller.isFormatActive(format);
        formatItems.add(
          ContextMenuButtonItem(
            label: '${active ? '✓ ' : ''}${_formatLabel(l10n, format)}',
            onPressed: () {
              controller.toggleFormat(format);
              editableState.hideToolbar();
            },
          ),
        );
      }
    }
    final linkSelection = widget.allowLinkFormatting && !widget.readOnly
        ? controller.linkSelection
        : null;
    if (linkSelection != null) {
      formatItems.add(
        ContextMenuButtonItem(
          label: l10n.composerLinkTitle,
          onPressed: () {
            editableState.hideToolbar();
            unawaited(
              editMessageLink(editableState.context, controller, linkSelection),
            );
          },
        ),
      );
    }
    if (!hasSelection) {
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: editableState.contextMenuAnchors,
        buttonItems: [
          ...spellingItems,
          ...formatItems,
          ...editableState.contextMenuButtonItems,
        ],
      );
    }
    var showFormats = false;
    return StatefulBuilder(
      builder: (context, setMenuState) =>
          AdaptiveTextSelectionToolbar.buttonItems(
            anchors: editableState.contextMenuAnchors,
            buttonItems: showFormats
                ? [
                    ContextMenuButtonItem(
                      label: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onPressed: () => setMenuState(() => showFormats = false),
                    ),
                    ...formatItems,
                  ]
                : [
                    ...spellingItems,
                    ContextMenuButtonItem(
                      label: l10n.composerFormatMenu,
                      onPressed: () => setMenuState(() => showFormats = true),
                    ),
                    ...editableState.contextMenuButtonItems,
                  ],
          ),
    );
  }

  void _replaceSpelling(
    EditableTextState state,
    SuggestionSpan suggestion,
    String replacement,
  ) {
    final controller = widget.controller;
    if (controller.spellingSuggestionAt(controller.selection) == suggestion) {
      final range = suggestion.range;
      state.userUpdateTextEditingValue(
        TextEditingValue(
          text: controller.text.replaceRange(
            range.start,
            range.end,
            replacement,
          ),
          selection: TextSelection.collapsed(
            offset: range.start + replacement.length,
          ),
        ),
        SelectionChangedCause.toolbar,
      );
    }
    state.hideToolbar();
  }

  String _formatLabel(AppLocalizations l10n, TextFormat format) {
    return switch (format) {
      TextFormat.strong => l10n.composerFormatBold,
      TextFormat.emphasized => l10n.composerFormatItalic,
      TextFormat.underline => l10n.composerFormatUnderline,
      TextFormat.strikethrough => l10n.composerFormatStrikethrough,
      TextFormat.quote => l10n.composerFormatQuote,
      TextFormat.monospaced => l10n.composerFormatMonospace,
      _ => throw ArgumentError.value(format),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _onKeyEvent,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        style: widget.style,
        maxLines: null,
        readOnly: widget.readOnly,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        textAlignVertical: TextAlignVertical.center,
        contextMenuBuilder: _contextMenu,
        decoration: widget.decoration,
      ),
    );
  }
}
