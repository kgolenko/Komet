import 'dart:async';

import 'package:flutter/material.dart';

import '../../backend/modules/chats.dart';
import '../../backend/modules/contacts.dart';
import '../../backend/modules/messages.dart';
import '../../core/cache/desktop_memory.dart';
import '../../core/cache/info_cache.dart';
import '../../core/cache/message_session_cache.dart';
import '../../core/crypto/encrypted_photo_cache.dart';
import '../../core/crypto/message_decryption_cache.dart';
import '../../core/media/rlottie/rlottie.dart';
import '../../core/media/tracked_video_controller.dart';
import '../../core/media/video_note_preloader.dart';
import '../../core/storage/chat_activity_store.dart';
import '../../core/storage/chat_members_store.dart';
import '../../core/utils/logger.dart';
import '../../core/utils/media_cache.dart';
import '../../main.dart' show stickersModule;
import '../widgets/lottie_image.dart';

class DebugMemorySection extends StatefulWidget {
  const DebugMemorySection({super.key});

  @override
  State<DebugMemorySection> createState() => _DebugMemorySectionState();
}

class _DebugMemorySectionState extends State<DebugMemorySection> {
  static Timer? _samples;
  static final _recording = ValueNotifier(false);

  static String _snapshot() {
    final images = PaintingBinding.instance.imageCache;
    final engine = RlottieEngine.instance;
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    return [
      'Window ${view?.physicalSize} DPR ${view?.devicePixelRatio}',
      'Skia requestedBytes=${MacGraphicsBudget.requested} accepted=${MacGraphicsBudget.accepted}',
      'imageCache currentSizeBytes=${images.currentSizeBytes} currentSize=${images.currentSize} liveImageCount=${images.liveImageCount} pending=${images.pendingImageCount}',
      'Lottie mounted=${LottiePlayer.mountedCount} rlottie active=${engine.activeClips} frames=${engine.frameCount} reservedBytes=${engine.reservedBytes}',
      'Video controllers=${TrackedVideoController.live} preload=${VideoNotePreloader.running} queued=${VideoNotePreloader.queued}',
      'History chats=${MessageSessionCache.length} estimatedBytes=${MessageSessionCache.estimatedBytes} recent=${chats.recentHistoryCount}',
      'Info $infoCacheSizes',
      'Contacts names=${ContactCache.nameCount} avatars=${ContactCache.avatarCount} photos=${ContactsModule.photoCount}',
      'Members pages=${chats.memberPageCount} counts=${ChatMembersStore.instance.size} notifiers=${ChatMembersStore.instance.notifierCount} activity=${ChatActivityStore.instance.notifierCount}',
      'Stickers catalog=${stickersModule.catalogCount} packs=${stickersModule.packCount} items=${stickersModule.stickerCount}',
      'Transcriptions=${TranscriptionCache.length} listeners=${TranscriptionCache.listenerCount} media=${MediaCache.presenceCount}',
      'Decrypted messages=${MessageDecryptionCache.instance.size} photos=${EncryptedPhotoCache.instance.size}',
    ].join('\n');
  }

  static void _sample() =>
      logger.i('KometMemory ${_snapshot().replaceAll('\n', ' | ')}');

  static void _toggle(bool enabled) {
    _samples?.cancel();
    _recording.value = enabled;
    if (!enabled) return;
    _sample();
    _samples = Timer.periodic(const Duration(seconds: 5), (timer) {
      _sample();
      if (timer.tick >= 24) _toggle(false);
    });
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('Память и графика'),
    children: [
      ValueListenableBuilder<bool>(
        valueListenable: _recording,
        builder: (context, enabled, _) => SwitchListTile(
          value: enabled,
          title: const Text('Записывать в лог каждые 5 секунд'),
          subtitle: const Text(
            'Остановится через 2 минуты, даже если выйти из меню',
          ),
          onChanged: _toggle,
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SelectableText(_snapshot()),
      ),
      TextButton(
        onPressed: () => setState(() {}),
        child: const Text('Обновить'),
      ),
    ],
  );
}
