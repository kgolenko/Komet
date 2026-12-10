import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../../../backend/modules/messages.dart';
import '../../../widgets/rich_message_controller.dart';

class MessageEditController extends ChangeNotifier {
  MessageEditController(this.draft);

  final RichMessageController draft;
  final RichMessageController _editor = RichMessageController();
  late final Listenable composerChanges = Listenable.merge([
    draft,
    _editor,
    this,
  ]);
  CachedMessage? _message;
  String? _originalContent;
  bool _saving = false;

  CachedMessage? get message => _message;
  bool get isEditing => _message != null;
  bool get isSaving => _saving;
  RichMessageController get composer => isEditing ? _editor : draft;

  bool get hasChanges => _contentSignature() != _originalContent;

  bool get canEditPrevious {
    final selection = composer.selection;
    if (_saving || (selection.isValid && !selection.isCollapsed)) return false;
    if (!isEditing) return composer.text.isEmpty;
    return (selection.baseOffset == 0 ||
            selection.baseOffset == composer.text.length) &&
        !hasChanges;
  }

  bool start(CachedMessage message) {
    if (_saving || _message?.id == message.id) return false;
    _message = message;
    final text = message.text ?? '';
    composer.replaceContent(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      message.formatRanges,
    );
    _originalContent = _contentSignature();
    notifyListeners();
    return true;
  }

  bool cancel() {
    if (_saving || !isEditing) return false;
    _close();
    return true;
  }

  bool beginSave() {
    if (_saving || !isEditing || composer.text.trim().isEmpty) return false;
    _saving = true;
    notifyListeners();
    return true;
  }

  void finishSave({required bool success}) {
    _saving = false;
    if (success) {
      _close();
    } else {
      notifyListeners();
    }
  }

  String _contentSignature() {
    final content = composer.buildContent();
    return jsonEncode([content.text, content.elements]);
  }

  void _close() {
    _message = null;
    _originalContent = null;
    _editor.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }
}
