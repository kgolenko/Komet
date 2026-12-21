import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:video_player/video_player.dart';
import 'package:komet/core/media/tracked_video_controller.dart';

import '../../backend/modules/chats.dart';
import '../../backend/modules/messages.dart';
import '../../backend/modules/shared_content.dart';
import '../../core/cache/info_cache.dart';
import '../../core/config/app_frost.dart';
import '../../core/media/image_decode_size.dart';
import '../../core/media/media_image_clipboard.dart';
import '../../core/storage/token_storage.dart';
import '../../core/utils/download_history.dart';
import '../../core/utils/format.dart';
import '../../core/utils/logger.dart';
import '../../core/utils/media_cache.dart';
import '../../core/utils/media_saver.dart';
import '../../core/utils/save_file_as.dart';
import '../../l10n/app_localizations.dart';
import '../../core/config/app_colors.dart';
import '../../main.dart';
import '../../models/attachment.dart';
import 'attachment/photo_hero.dart';
import 'animated_slash_icon.dart';
import 'chat_menu_overlay.dart';
import 'custom_notification.dart';
import 'desktop_shortcuts.dart';
import 'liquid_glass.dart';
import 'overlay_coordinates.dart';
import 'small_spinner.dart';

class PhotoViewerActions {
  final void Function(String messageId, int time)? goToMessage;
  final void Function(String messageId)? forward;
  final void Function(String messageId, int senderId)? delete;
  final VoidCallback? viewAllMedia;

  const PhotoViewerActions({
    this.goToMessage,
    this.forward,
    this.delete,
    this.viewAllMedia,
  });

  bool get isEmpty =>
      goToMessage == null &&
      forward == null &&
      delete == null &&
      viewAllMedia == null;
}

class _ViewerMedia {
  final String id;
  final MessageAttachment attachment;
  final String messageId;
  final int senderId;
  final int time;
  final String? caption;

  const _ViewerMedia({
    required this.id,
    required this.attachment,
    required this.messageId,
    required this.senderId,
    required this.time,
    this.caption,
  });

  factory _ViewerMedia.fromFeed(SharedMediaItem item) => _ViewerMedia(
    id: item.dedupKey,
    attachment: item.attachment,
    messageId: item.messageId,
    senderId: item.senderId,
    time: item.time,
    caption: item.text,
  );

  PhotoAttachment? get photo =>
      attachment is PhotoAttachment ? attachment as PhotoAttachment : null;

  VideoAttachment? get video =>
      attachment is VideoAttachment ? attachment as VideoAttachment : null;

  bool get isVideo => attachment is VideoAttachment;
}

class PhotoViewerScreen extends StatefulWidget {
  final List<PhotoAttachment> photos;
  final VideoAttachment? video;
  final Map<String, String> initialVideoSources;
  final String? initialVideoQuality;
  final int initialIndex;
  final int? chatId;
  final CachedMessage? message;
  final PhotoViewerActions? actions;
  final PhotoHeroController? hero;
  final bool isFile;
  final String? sourceName;

  const PhotoViewerScreen({
    super.key,
    required this.photos,
    this.initialIndex = 0,
    this.chatId,
    this.message,
    this.actions,
    this.hero,
    this.isFile = false,
    this.sourceName,
  }) : video = null,
       initialVideoSources = const {},
       initialVideoQuality = null;

  const PhotoViewerScreen.video({
    super.key,
    required VideoAttachment attachment,
    required this.initialVideoSources,
    this.initialVideoQuality,
    this.chatId,
    this.message,
    this.actions,
    this.sourceName,
  }) : photos = const [],
       video = attachment,
       initialIndex = 0,
       hero = null,
       isFile = false;

  PhotoViewerScreen.single(String baseUrl, {super.key})
    : photos = [PhotoAttachment(baseUrl: baseUrl)],
      video = null,
      initialVideoSources = const {},
      initialVideoQuality = null,
      initialIndex = 0,
      chatId = null,
      message = null,
      actions = null,
      hero = null,
      isFile = false,
      sourceName = null;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  static const int _prefetchThreshold = 3;

  late PageController _controller;
  late List<_ViewerMedia> _items;
  late int _index;
  late final String _heroId;
  late final String _initialMediaId;
  int _pager = 0;
  final Map<String, int> _quarterTurns = {};
  final Map<String, _VideoPlaybackSession> _videoSessions = {};
  Future<void> _videoOperations = Future.value();
  final Map<String, Map<String, String>> _videoSourceCache = {};
  final Map<String, Future<Map<String, String>>> _videoSourceLoads = {};
  final TransformationController _heroTransform = TransformationController();
  bool _feedLoaded = false;
  bool _feedFailed = false;
  bool _loadingMore = false;
  bool _reachedEnd = false;
  bool _chromeVisible = true;
  int _total = 0;
  String? _mediaCursor;
  bool _saving = false;
  bool _copying = false;

  @override
  void initState() {
    super.initState();
    _heroTransform.addListener(_syncHero);
    _items = _localItems();
    _index = widget.video == null
        ? (_items.length - 1 - widget.initialIndex).clamp(0, _items.length - 1)
        : 0;
    _heroId = _items[_index].id;
    _initialMediaId = _heroId;
    _controller = PageController(initialPage: _index);
    unawaited(_loadFeed());
  }

  void _syncHero() {
    final hero = widget.hero;
    if (hero == null) return;
    hero.enabled =
        _current.id == _heroId &&
        !_current.isVideo &&
        (_quarterTurns[_heroId] ?? 0) == 0 &&
        _heroTransform.value.getMaxScaleOnAxis() <= 1.01;
  }

  @override
  void dispose() {
    _controller.dispose();
    _heroTransform.dispose();
    for (final session in _videoSessions.values) {
      session.dispose();
    }
    super.dispose();
  }

  List<_ViewerMedia> _localItems() {
    final message = widget.message;
    final video = widget.video;
    if (video != null) {
      return [
        _ViewerMedia(
          id: _localId(video, message, 0),
          attachment: video,
          messageId: message?.id ?? '',
          senderId: message?.senderId ?? 0,
          time: message?.time ?? 0,
          caption: message?.text,
        ),
      ];
    }
    return [
      for (var i = widget.photos.length - 1; i >= 0; i--)
        _ViewerMedia(
          id: _localId(widget.photos[i], message, i),
          attachment: widget.photos[i],
          messageId: message?.id ?? '',
          senderId: message?.senderId ?? 0,
          time: message?.time ?? 0,
          caption: message?.text,
        ),
    ];
  }

  List<_ViewerMedia> _feedItems(List<SharedMediaItem> items) {
    final out = <_ViewerMedia>[];
    var start = 0;
    while (start < items.length) {
      var end = start;
      while (end + 1 < items.length &&
          items[end + 1].messageId == items[start].messageId) {
        end++;
      }
      for (var i = end; i >= start; i--) {
        out.add(_ViewerMedia.fromFeed(items[i]));
      }
      start = end + 1;
    }
    return out;
  }

  String _localId(
    MessageAttachment attachment,
    CachedMessage? message,
    int at,
  ) {
    return _feedKey(attachment, message) ?? 'local:${message?.id ?? ''}:$at';
  }

  String? _feedKey(MessageAttachment attachment, CachedMessage? message) {
    if (message == null || widget.chatId == null) return null;
    if (attachment is PhotoAttachment &&
        attachment.photoId == null &&
        (attachment.baseUrl ?? '').isEmpty) {
      return null;
    }
    if (attachment is VideoAttachment &&
        attachment.videoId == null &&
        (attachment.baseUrl ?? '').isEmpty) {
      return null;
    }
    return mediaDedupKey(message.id, attachment);
  }

  _ViewerMedia get _current => _items[_index];

  bool get _feedPending =>
      !_feedLoaded &&
      !_feedFailed &&
      widget.chatId != null &&
      _feedKey(_items[_index].attachment, widget.message) != null;

  Future<void> _loadFeed() async {
    final chatId = widget.chatId;
    final key = _feedKey(_items[_index].attachment, widget.message);
    if (chatId == null || key == null) return;

    final feed = await sharedContentModule.mediaFeedFor(
      chatId: chatId,
      mediaKey: key,
      resolveAnchor: () => _resolveAnchor(chatId),
    );
    if (!mounted) return;
    if (feed == null) {
      setState(() => _feedFailed = true);
      return;
    }

    final items = _feedItems(feed.items);
    final at = items.indexWhere((i) => i.id == key);
    if (at == -1) {
      setState(() => _feedFailed = true);
      return;
    }

    _adoptFeed(items, at, feed);
  }

  void _adoptFeed(List<_ViewerMedia> items, int at, ChatMediaFeed feed) {
    final movesPage = at != _index;
    final previous = _controller;

    setState(() {
      _items = items;
      _index = at;
      _total = feed.total;
      _reachedEnd = feed.reachedEnd;
      _mediaCursor = feed.nextCursor;
      _feedLoaded = true;
      if (movesPage) {
        _pager++;
        _controller = PageController(initialPage: at);
      }
    });

    _activateVideoSessions();
    _syncHero();
    if (movesPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> _loadMore() async {
    final chatId = widget.chatId;
    final cursor = _mediaCursor;
    if (chatId == null || cursor == null || _loadingMore || _reachedEnd) return;
    _loadingMore = true;
    try {
      final feed = await sharedContentModule.loadMoreMedia(
        chatId: chatId,
        afterMessageId: cursor,
      );
      if (!mounted || feed == null) return;

      final seen = _items.map((item) => item.id).toSet();
      final more = _feedItems(feed.items).where((item) => seen.add(item.id));
      setState(() {
        _items = [..._items, ...more];
        _mediaCursor = feed.nextCursor;
        _reachedEnd = feed.reachedEnd;
        _total = _reachedEnd
            ? _items.length
            : [
                _total,
                feed.total,
                _items.length,
              ].reduce((a, b) => a > b ? a : b);
      });
    } finally {
      _loadingMore = false;
    }
  }

  Future<String?> _resolveAnchor(int chatId) async {
    final info = await ChatInfoFetch.get(chatId);
    final lastMessage = info?.raw['lastMessage'];
    if (lastMessage is Map) {
      final id = lastMessage['id']?.toString();
      if (id != null && id.isNotEmpty) return id;
    }
    return widget.message?.id;
  }

  Future<Map<String, String>> _loadVideoSources(_ViewerMedia item) async {
    final cached = _videoSourceCache[item.id];
    if (cached != null) return cached;
    final pending = _videoSourceLoads[item.id];
    if (pending != null) return pending;
    if (item.id == _initialMediaId && widget.initialVideoSources.isNotEmpty) {
      _videoSourceCache[item.id] = widget.initialVideoSources;
      return widget.initialVideoSources;
    }
    final video = item.video;
    final videoId = video?.videoId;
    final token = video?.videoToken;
    final chatId = widget.chatId;
    if (videoId == null || token == null || chatId == null) return const {};
    final load = messagesModule.getVideoSources(
      messageId: item.messageId,
      chatId: chatId,
      token: token,
      videoId: videoId,
    );
    _videoSourceLoads[item.id] = load;
    try {
      final sources = await load;
      if (sources.isNotEmpty) _videoSourceCache[item.id] = sources;
      return sources;
    } finally {
      if (identical(_videoSourceLoads[item.id], load)) {
        _videoSourceLoads.remove(item.id);
      }
    }
  }

  void _onPageChanged(int index) {
    setState(() => _index = index);
    _activateVideoSessions();
    _syncHero();
    if (index >= _items.length - _prefetchThreshold) unawaited(_loadMore());
  }

  void _step(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= _items.length) return;
    _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _rotate() {
    final delta = _current.isVideo ? 3 : 1;
    setState(() {
      _quarterTurns[_current.id] =
          ((_quarterTurns[_current.id] ?? 0) + delta) % 4;
    });
    _syncHero();
  }

  void _toggleChrome() => setState(() => _chromeVisible = !_chromeVisible);

  _VideoPlaybackSession _videoSessionFor(_ViewerMedia item) =>
      _videoSessions.putIfAbsent(
        item.id,
        () => _VideoPlaybackSession(
          attachment: item.video!,
          initialQuality: item.id == _initialMediaId
              ? widget.initialVideoQuality
              : null,
          loadSources: () => _loadVideoSources(item),
          schedule: _scheduleVideoOperation,
        )..setActive(item.id == _current.id),
      );

  Future<void> _scheduleVideoOperation(Future<void> Function() operation) {
    final next = _videoOperations.then((_) => operation());
    _videoOperations = next.catchError((Object error, StackTrace stack) {
      logger.w(
        'Could not change the video decoder',
        error: error,
        stackTrace: stack,
      );
    });
    return _videoOperations;
  }

  void _activateVideoSessions() {
    for (final entry in _videoSessions.entries) {
      if (entry.key != _current.id) entry.value.setActive(false);
    }
    if (_current.isVideo) _videoSessionFor(_current).setActive(true);
  }

  String _cacheNameFor(PhotoAttachment photo, String url) =>
      'photo_${photo.photoId ?? (url.hashCode & 0x7fffffff)}.jpg';

  String _downloadSource(_ViewerMedia item) {
    final sourceName = widget.sourceName?.trim();
    if (sourceName != null && sourceName.isNotEmpty) return sourceName;
    return ContactCache.get(item.senderId) ?? '';
  }

  DownloadMetadata _photoDownload(
    _ViewerMedia item,
    PhotoAttachment photo,
    String cacheName,
  ) => DownloadMetadata(
    cacheName: cacheName,
    kind: DownloadKind.photo,
    sourceName: _downloadSource(item),
    thumbnailUrl: photo.baseUrl ?? photo.previewData,
    expectedSize: photo.size ?? 0,
    chatId: widget.chatId,
    messageId: item.messageId.isEmpty ? null : item.messageId,
    messageTime: item.time,
  );

  String _videoCacheName(_ViewerMedia item, VideoAttachment video) =>
      video.isNote
      ? 'videonote_${video.videoId ?? item.messageId}.mp4'
      : 'video_${video.videoId ?? item.messageId}.mp4';

  DownloadMetadata _videoDownload(
    _ViewerMedia item,
    VideoAttachment video,
    String cacheName,
  ) => DownloadMetadata(
    cacheName: cacheName,
    kind: DownloadKind.video,
    sourceName: _downloadSource(item),
    thumbnailUrl: video.thumbnail ?? video.baseUrl ?? video.previewData,
    expectedSize: video.size ?? 0,
    chatId: widget.chatId,
    messageId: item.messageId.isEmpty ? null : item.messageId,
    messageTime: item.time,
  );

  Future<File?> _fileFor(PhotoAttachment photo) async {
    final localPath = photo.localPath;
    if (localPath != null) {
      final file = File(localPath);
      return await file.exists() ? file : null;
    }
    final url = photo.baseUrl ?? '';
    if (url.isEmpty) return null;
    return MediaCache.getOrDownload(
      _cacheNameFor(photo, url),
      url,
      category: MediaCategory.photos,
    );
  }

  Future<File?> _videoFileFor(_ViewerMedia item) async {
    final video = item.video;
    if (video == null) return null;
    final sources = await _loadVideoSources(item);
    if (sources.isEmpty) return null;
    final sessionQuality = _videoSessions[item.id]?.quality;
    final url = sessionQuality != null
        ? sources[sessionQuality] ?? sources.values.first
        : sources.values.first;
    return MediaCache.getOrDownload(
      _videoCacheName(item, video),
      url,
      category: video.isNote ? MediaCategory.videoNotes : MediaCategory.videos,
    );
  }

  Future<bool> _isCopyDisabled() async {
    final chatId = widget.chatId ?? widget.message?.chatId;
    if (chatId == null) return false;
    const option = 'MESSAGE_COPY_NOT_ALLOWED';
    if (ChatInfoFetch.peek(chatId)?.option(option) == true) return true;
    final messageAccount = widget.message?.accountId ?? 0;
    final accountId = messageAccount > 0
        ? messageAccount
        : await TokenStorage.getActiveAccountId();
    if (accountId != null) {
      final cached = await chats.getChat(accountId, chatId);
      if (cached.isNotEmpty) return cached.first.copyDisabled;
    }
    return (await ChatInfoFetch.get(chatId))?.option(option) ?? false;
  }

  Future<void> _copyImage(_ViewerMedia item) async {
    if (!mounted || _copying) return;
    setState(() => _copying = true);
    final l10n = AppLocalizations.of(context)!;
    String notification;
    try {
      if (await _isCopyDisabled()) {
        notification = l10n.chatInfoRowCopyDisabled;
      } else {
        final photo = item.photo;
        final video = item.video;
        await copyMediaImage(
          localPath: photo?.localPath,
          urls: photo != null
              ? [photo.baseUrl]
              : [video?.thumbnail, video?.baseUrl, video?.previewData],
        );
        notification = l10n.mediaViewerImageCopied;
      }
    } catch (_) {
      notification = l10n.mediaViewerCopyFailed;
    }
    if (!mounted) return;
    setState(() => _copying = false);
    showCustomNotification(context, notification);
  }

  String _copyLabel(AppLocalizations l10n, _ViewerMedia item) =>
      item.isVideo ? l10n.mediaViewerCopyPoster : l10n.msgActionsCopy;

  void _openCopyMenu(_ViewerMedia item, Offset position) {
    final l10n = AppLocalizations.of(context)!;
    showChatMenu(
      context: context,
      anchorRect: position & Size.zero,
      compact: true,
      items: [
        ChatMenuItem(
          icon: Symbols.content_copy,
          label: _copyLabel(l10n, item),
          onTap: _copying ? null : () => _copyImage(item),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final photo = _current.photo;
    if (photo == null || _saving) return;
    setState(() => _saving = true);
    final localPath = photo.localPath;
    final url = photo.baseUrl ?? '';
    final cacheName = _cacheNameFor(photo, url);

    final MediaSaveResult result;
    if (localPath != null) {
      result = await saveLocalImage(localPath);
    } else if (url.isEmpty) {
      result = const MediaSaveResult(ok: false, error: 'нет ссылки');
    } else {
      result = await saveMediaFile(
        cacheName: cacheName,
        resolveUrl: () async => url,
        saveName: 'IMG_${DateTime.now().millisecondsSinceEpoch}.jpg',
        kind: SaveMediaKind.image,
        download: _photoDownload(_current, photo, cacheName),
      );
    }

    if (!mounted) return;
    setState(() => _saving = false);
    if (result.ok) {
      showCustomNotification(
        context,
        result.toGallery ? 'Сохранено в галерею' : 'Файл сохранён',
      );
    } else {
      showCustomNotification(
        context,
        'Не удалось сохранить: ${result.error ?? ''}',
      );
    }
  }

  Future<void> _saveAs() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final item = _current;
      final now = DateTime.now().millisecondsSinceEpoch;
      File? file;
      DownloadMetadata? download;
      String saveName;

      final photo = item.photo;
      final video = item.video;
      if (photo != null) {
        file = await _fileFor(photo);
        final url = photo.baseUrl ?? '';
        final cacheName = _cacheNameFor(photo, url);
        if (url.isNotEmpty) download = _photoDownload(item, photo, cacheName);
        saveName = 'IMG_$now.jpg';
      } else if (video != null) {
        file = await _videoFileFor(item);
        final cacheName = _videoCacheName(item, video);
        download = _videoDownload(item, video, cacheName);
        saveName = 'VID_$now.mp4';
      } else {
        file = null;
        saveName = 'media_$now';
      }

      if (!mounted) return;
      if (file == null) {
        showCustomNotification(context, 'Не удалось загрузить медиа');
        return;
      }
      final result = await saveFileAs(
        source: file,
        fileName: saveName,
        dialogTitle: AppLocalizations.of(context)!.photoViewerSaveAs,
      );
      if (!mounted || result.cancelled) return;
      if (!result.saved) {
        showCustomNotification(context, 'Не удалось сохранить файл');
        return;
      }
      if (download != null) {
        try {
          await DownloadHistory.record(download, file);
        } catch (_) {}
      }
      if (mounted) showCustomNotification(context, 'Файл сохранён');
    } catch (_) {
      if (mounted) showCustomNotification(context, 'Не удалось сохранить файл');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openMenu(BuildContext anchorContext) {
    final actions = widget.actions;
    if (actions == null && !_current.isVideo) return;
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final l10n = AppLocalizations.of(context)!;
    final item = _current;

    showChatMenu(
      context: context,
      anchorRect: globalBoxRect(box),
      items: [
        if (actions?.goToMessage != null)
          ChatMenuItem(
            icon: Symbols.visibility,
            label: l10n.sharedGoToMessage,
            onTap: () => _popThen(
              () => actions!.goToMessage!(item.messageId, item.time),
            ),
          ),
        if (actions?.forward != null)
          ChatMenuItem(
            icon: Symbols.forward,
            label: l10n.msgActionsForward,
            onTap: () => _popThen(() => actions!.forward!(item.messageId)),
          ),
        if (actions?.delete != null)
          ChatMenuItem(
            icon: Symbols.delete,
            label: l10n.msgActionsDelete,
            destructive: true,
            dividerAfter: true,
            onTap: () =>
                _popThen(() => actions!.delete!(item.messageId, item.senderId)),
          ),
        ChatMenuItem(
          icon: Symbols.download,
          label: l10n.photoViewerSaveAs,
          onTap: _saveAs,
        ),
        if (actions?.viewAllMedia != null)
          ChatMenuItem(
            icon: Symbols.grid_view,
            label: l10n.mediaViewerViewAll,
            onTap: () => _popThen(actions!.viewAllMedia!),
          ),
      ],
    );
  }

  void _popThen(VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.of(context).padding;
    final hasMenu = _current.isVideo || !(widget.actions?.isEmpty ?? true);
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;

    return Scaffold(
      backgroundColor: Colors.black,
      body: CallbackShortcuts(
        bindings: {
          if (isDesktopPlatform)
            SingleActivator(
              LogicalKeyboardKey.keyC,
              meta: isMac,
              control: !isMac,
              includeRepeats: false,
            ): () =>
                _copyImage(_current),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(-1),
          const SingleActivator(
            LogicalKeyboardKey.escape,
            includeRepeats: false,
          ): () =>
              Navigator.of(context).maybePop(),
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: PageView.builder(
                  key: ValueKey(_pager),
                  controller: _controller,
                  reverse: true,
                  itemCount: _items.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (_, i) => _buildPage(i),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_chromeVisible,
                  child: AnimatedOpacity(
                    opacity: _chromeVisible ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    child: Stack(
                      children: [
                        if (_index < _items.length - 1)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _arrow(Symbols.chevron_left, () => _step(1)),
                          ),
                        if (_index > 0)
                          Align(
                            alignment: Alignment.centerRight,
                            child: _arrow(
                              Symbols.chevron_right,
                              () => _step(-1),
                            ),
                          ),
                        Positioned(
                          top: padding.top + 8,
                          left: 8,
                          right: 8,
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Symbols.close,
                                  color: Colors.white,
                                ),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                              const Spacer(),
                              if (hasMenu)
                                Builder(
                                  builder: (btnContext) => IconButton(
                                    icon: const Icon(
                                      Symbols.more_vert,
                                      color: Colors.white,
                                    ),
                                    onPressed: () => _openMenu(btnContext),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _buildBottomBar(padding.bottom),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPage(int i) {
    final item = _items[i];
    final video = item.video;
    final GestureTapUpCallback? onSecondaryTapUp = isDesktopPlatform
        ? (details) => _openCopyMenu(item, details.globalPosition)
        : null;
    if (video != null) {
      return _VideoSurface(
        key: ValueKey('video:${item.id}'),
        session: _videoSessionFor(item),
        quarterTurns: _quarterTurns[item.id] ?? 0,
        onSurfaceTap: _toggleChrome,
        onSecondaryTapUp: onSecondaryTapUp,
      );
    }

    final isHero = widget.hero != null && item.id == _heroId;
    final page = _PhotoSurface(
      key: ValueKey('photo:${item.id}'),
      photo: item.photo!,
      active: i == _index,
      quarterTurns: _quarterTurns[item.id] ?? 0,
      heroTransform: isHero ? _heroTransform : null,
      onTap: _toggleChrome,
      onSecondaryTapUp: onSecondaryTapUp,
    );
    return isHero ? PhotoHeroTarget(child: page) : page;
  }

  Widget _arrow(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(double bottomInset) {
    final l10n = AppLocalizations.of(context)!;
    final caption = _current.caption;
    final videoSession = _current.isVideo ? _videoSessionFor(_current) : null;

    return Container(
      padding: EdgeInsets.fromLTRB(12, 12, 12, bottomInset + 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xB3000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (videoSession != null) ...[
            _buildVideoAttachment(videoSession, caption),
            const SizedBox(height: 12),
          ] else if (caption != null && caption.isNotEmpty) ...[
            _buildCaption(caption),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: _buildInfo(l10n)),
              if (isDesktopPlatform)
                IconButton(
                  icon: _copying
                      ? const SmallSpinner(size: 20, color: Colors.white)
                      : const Icon(Symbols.content_copy, color: Colors.white),
                  onPressed: _copying ? null : () => _copyImage(_current),
                  tooltip: _copyLabel(l10n, _current),
                ),
              if (!_current.isVideo)
                IconButton(
                  icon: _saving
                      ? const SmallSpinner(size: 20, color: Colors.white)
                      : const Icon(Symbols.download, color: Colors.white),
                  onPressed: _saving ? null : _save,
                  tooltip: l10n.sharedDownload,
                ),
              IconButton(
                icon: const Icon(
                  Symbols.rotate_90_degrees_ccw,
                  color: Colors.white,
                ),
                onPressed: _rotate,
                tooltip: l10n.photoViewerRotate,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCaption(String caption) {
    return _ViewerGlassSurface(child: _buildCaptionContent(caption));
  }

  Widget _buildVideoAttachment(_VideoPlaybackSession session, String? caption) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) => _ViewerGlassSurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _VideoControlPanel(
              value: session.value,
              fallbackDuration: Duration(
                milliseconds: session.attachment.duration ?? 0,
              ),
              dragValue: session.dragValue,
              volume: session.volume,
              speed: session.speed,
              quality: session.quality,
              qualities: session.qualities,
              onTogglePlay: session.togglePlay,
              onVolumeChanged: session.setVolume,
              onSpeedChanged: session.setSpeed,
              onQualityChanged: session.switchQuality,
              onSeekChanged: session.setDragValue,
              onSeekEnd: session.seekTo,
            ),
            if (caption != null && caption.isNotEmpty) ...[
              Divider(
                height: 1,
                thickness: 0.5,
                color: Colors.white.withValues(alpha: 0.12),
              ),
              _buildCaptionContent(caption),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCaptionContent(String caption) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 120),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: SingleChildScrollView(
        child: Text(
          caption,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.3,
          ),
        ),
      ),
    );
  }

  Widget _buildInfo(AppLocalizations l10n) {
    final item = _current;
    if (item.messageId.isEmpty) return const SizedBox.shrink();
    final total = _feedLoaded ? _total : _items.length;
    final position = _feedLoaded ? _total - _index : _items.length - _index;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_feedPending)
          const _CounterShimmer()
        else
          Text(
            widget.isFile
                ? l10n.photoViewerCounterFile(total)
                : l10n.mediaViewerCounter(position, total),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: 2),
        Text(
          _sentLine(l10n, item),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    );
  }

  String _sentLine(AppLocalizations l10n, _ViewerMedia item) {
    final sourceName = widget.sourceName?.trim();
    final sender = sourceName != null && sourceName.isNotEmpty
        ? sourceName
        : ContactCache.get(item.senderId) ?? '';
    final sentAt = DateTime.fromMillisecondsSinceEpoch(item.time);
    final now = DateTime.now();
    final time = formatClock(sentAt);
    final isToday =
        sentAt.year == now.year &&
        sentAt.month == now.month &&
        sentAt.day == now.day;
    return isToday
        ? l10n.photoViewerSentToday(sender, time)
        : l10n.photoViewerSentOn(sender, formatDateWords(sentAt), time);
  }
}

class _PhotoSurface extends StatefulWidget {
  const _PhotoSurface({
    super.key,
    required this.photo,
    required this.active,
    required this.quarterTurns,
    required this.heroTransform,
    required this.onTap,
    required this.onSecondaryTapUp,
  });

  final PhotoAttachment photo;
  final bool active;
  final int quarterTurns;
  final TransformationController? heroTransform;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  State<_PhotoSurface> createState() => _PhotoSurfaceState();
}

class _PhotoSurfaceState extends State<_PhotoSurface> {
  final _localTransform = TransformationController();
  TransformationController get _transform =>
      widget.heroTransform ?? _localTransform;

  ImageProvider? _original;
  bool _showOriginal = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onZoom);
    _original = _source(widget.photo);
    _showOriginal = _needsOriginal;
  }

  bool get _needsOriginal =>
      widget.active && _transform.value.getMaxScaleOnAxis() > 1.05;

  ImageProvider? _source(PhotoAttachment photo) {
    final path = photo.localPath;
    if (path != null) return FileImage(File(path));
    final url = photo.baseUrl ?? '';
    return url.isEmpty ? null : CachedNetworkImageProvider(url);
  }

  @override
  void didUpdateWidget(_PhotoSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.heroTransform != widget.heroTransform) {
      (oldWidget.heroTransform ?? _localTransform).removeListener(_onZoom);
      _transform.addListener(_onZoom);
    }
    if (oldWidget.photo.baseUrl != widget.photo.baseUrl ||
        oldWidget.photo.localPath != widget.photo.localPath) {
      _evictOriginal();
      _original = _source(widget.photo);
    }
    _updateZoom();
  }

  void _onZoom() {
    if (_showOriginal == _needsOriginal) return;
    setState(_updateZoom);
  }

  void _updateZoom() {
    if (_showOriginal && !_needsOriginal) _evictOriginal();
    _showOriginal = _needsOriginal;
  }

  void _evictOriginal() {
    final original = _original;
    if (_showOriginal && original != null) unawaited(original.evict());
  }

  @override
  void dispose() {
    _transform.removeListener(_onZoom);
    _localTransform.dispose();
    _evictOriginal();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final original = _original;
    final size = viewportImageDecodeSize(context);
    final preview = original == null
        ? null
        : fitImageDecode(
            original,
            widget.quarterTurns.isOdd ? size.flipped : size,
          );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onSecondaryTapUp: widget.onSecondaryTapUp,
      child: InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        transformationController: _transform,
        child: Center(
          child: RotatedBox(
            quarterTurns: widget.quarterTurns,
            child: preview == null
                ? _broken()
                : Image(
                    image: _showOriginal ? original! : preview,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    frameBuilder: (_, child, frame, _) =>
                        frame != null || _showOriginal
                        ? child
                        : const Center(
                            child: SmallSpinner(size: 36, color: Colors.white),
                          ),
                    errorBuilder: (_, _, _) => _showOriginal
                        ? Image(
                            image: preview,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => _broken(),
                          )
                        : _broken(),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _broken() =>
      const Icon(Symbols.broken_image, color: Colors.white54, size: 64);
}

class _VideoPlaybackSession extends ChangeNotifier {
  final VideoAttachment attachment;
  final String? initialQuality;
  final Future<Map<String, String>> Function() loadSources;
  final Future<void> Function(Future<void> Function()) schedule;

  VideoPlayerController? _controller;
  Map<String, String> _sources = const {};
  String? _quality;
  Duration _position = Duration.zero;
  bool _error = false;
  bool _loading = false;
  double? _dragValue;
  double _volume = 1;
  double _speed = 1;
  int _loadGeneration = 0;
  Completer<void>? _cancelOpen;
  bool _active = false;
  bool _playWhenActive = true;
  bool _wasCompleted = false;
  bool _disposed = false;

  _VideoPlaybackSession({
    required this.attachment,
    required this.initialQuality,
    required this.loadSources,
    required this.schedule,
  });

  VideoPlayerValue? get value {
    final controller = _controller;
    return controller != null && controller.value.isInitialized
        ? controller.value
        : null;
  }

  bool get loading => _active && _loading;
  bool get error => _active && _error;
  bool get completed => value?.isCompleted ?? false;
  bool get buffering => (value?.isBuffering ?? false) && !completed;
  double? get dragValue => _dragValue;
  double get volume => _volume;
  double get speed => _speed;
  String? get quality => _quality;
  List<String> get qualities => _sources.keys.toList(growable: false);

  bool _isCurrent(int generation) =>
      _active && !_disposed && generation == _loadGeneration;

  Future<void> _prepare(int generation) async {
    try {
      final sources = _sources.isEmpty ? await loadSources() : _sources;
      if (!_isCurrent(generation)) return;
      if (sources.isEmpty) {
        _error = true;
        _loading = false;
        _notify();
        return;
      }
      _sources = sources;
      final preferred = _quality ?? initialQuality;
      final quality = preferred != null && sources.containsKey(preferred)
          ? preferred
          : sources.keys.first;
      _quality = quality;
      _notify();
      await schedule(() => _open(generation, quality));
    } catch (_) {
      if (!_isCurrent(generation)) return;
      _error = true;
      _loading = false;
      _notify();
    }
  }

  Future<void> _open(int generation, String quality) async {
    if (!_isCurrent(generation)) return;
    final url = _sources[quality]!;
    final controller = TrackedVideoController.networkUrl(Uri.parse(url));
    var installed = false;
    final cancellation = _cancelOpen = Completer<void>();
    try {
      await Future.any([controller.initialize(), cancellation.future]);
      if (!_isCurrent(generation)) return;
      await controller.setVolume(_volume);
      await controller.setPlaybackSpeed(_speed);
      if (_position != Duration.zero) await controller.seekTo(_position);
      if (!_isCurrent(generation)) return;
      _controller = controller;
      installed = true;
      _quality = quality;
      _wasCompleted = controller.value.isCompleted;
      controller.addListener(_onTick);
      if (_playWhenActive) await controller.play();
    } catch (_) {
      if (_isCurrent(generation)) {
        if (identical(_controller, controller)) {
          _controller = null;
          installed = false;
          controller.removeListener(_onTick);
        }
        _error = true;
      }
    } finally {
      _cancelOpen = null;
      if (_isCurrent(generation)) {
        _loading = false;
        _notify();
      }
      if (!installed) await controller.dispose();
    }
  }

  void _cancelOpening() {
    final cancellation = _cancelOpen;
    if (cancellation != null && !cancellation.isCompleted) {
      cancellation.complete();
    }
  }

  void _onTick() {
    final isCompleted = completed;
    if (isCompleted && !_wasCompleted) _playWhenActive = false;
    _wasCompleted = isCompleted;
    _notify();
  }

  void _releaseDecoder() {
    final controller = _controller;
    if (controller == null) return;
    _position = controller.value.position;
    controller.removeListener(_onTick);
    _controller = null;
    unawaited(schedule(controller.dispose));
  }

  Future<void> switchQuality(String quality) async {
    if (!_active || quality == _quality || !_sources.containsKey(quality)) {
      return;
    }
    final previous = _quality;
    final generation = ++_loadGeneration;
    _cancelOpening();
    _releaseDecoder();
    _quality = quality;
    _loading = true;
    _error = false;
    _notify();
    await schedule(() async {
      await _open(generation, quality);
      if (_isCurrent(generation) && _error && previous != null) {
        _error = false;
        await _open(generation, previous);
      }
    });
  }

  Future<void> setSpeed(double speed) async {
    _speed = speed;
    _notify();
    await _controller?.setPlaybackSpeed(speed);
  }

  Future<void> setVolume(double volume) async {
    _volume = volume;
    _notify();
    await _controller?.setVolume(volume);
  }

  void togglePlay() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      _playWhenActive = false;
      controller.pause();
    } else {
      _playWhenActive = true;
      controller.play();
    }
  }

  void setDragValue(double value) {
    _dragValue = value;
    _notify();
  }

  void seekTo(double value) {
    _controller?.seekTo(Duration(milliseconds: value.round()));
    _dragValue = null;
    _notify();
  }

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    final generation = ++_loadGeneration;
    _dragValue = null;
    if (active) {
      _loading = true;
      _error = false;
      unawaited(_prepare(generation));
    } else {
      _cancelOpening();
      _releaseDecoder();
      _loading = false;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _loadGeneration++;
    _cancelOpening();
    _releaseDecoder();
    super.dispose();
  }
}

class _VideoSurface extends StatelessWidget {
  final _VideoPlaybackSession session;
  final int quarterTurns;
  final VoidCallback onSurfaceTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  const _VideoSurface({
    super.key,
    required this.session,
    required this.quarterTurns,
    required this.onSurfaceTap,
    required this.onSecondaryTapUp,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSurfaceTap,
        onSecondaryTapUp: onSecondaryTapUp,
        child: Stack(
          children: [
            Center(
              child: RotatedBox(
                key: const ValueKey('video-rotation'),
                quarterTurns: quarterTurns,
                child: session.error
                    ? const Icon(Symbols.error, color: Colors.white54, size: 64)
                    : session.value != null
                    ? AspectRatio(
                        aspectRatio: session.value!.aspectRatio,
                        child: VideoPlayer(session._controller!),
                      )
                    : _buildVideoPreview(context, session.attachment),
              ),
            ),
            if (session.loading || session.buffering)
              const Center(child: SmallSpinner(size: 36, color: Colors.white)),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoPreview(BuildContext context, VideoAttachment attachment) {
    final url =
        attachment.thumbnail ??
        attachment.baseUrl ??
        attachment.previewData ??
        '';
    if (url.isEmpty) {
      return const Icon(Symbols.videocam, color: Colors.white38, size: 64);
    }
    return Image(
      image: fitImageDecode(
        CachedNetworkImageProvider(url),
        viewportImageDecodeSize(context),
      ),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          const Icon(Symbols.videocam, color: Colors.white38, size: 64),
    );
  }
}

class _ViewerGlassSurface extends StatelessWidget {
  final Widget child;

  const _ViewerGlassSurface({required this.child});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SizedBox(
          width: double.infinity,
          child: GlassSurface(
            borderRadius: BorderRadius.circular(12),
            frostTint: Colors.black.withValues(alpha: 0.28),
            frostSigma: AppFrost.panelSigma,
            liquidTint: Colors.black.withValues(alpha: 0.28),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 0.5,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _VideoControlPanel extends StatelessWidget {
  final VideoPlayerValue? value;
  final Duration fallbackDuration;
  final double? dragValue;
  final double volume;
  final double speed;
  final String? quality;
  final List<String> qualities;
  final VoidCallback onTogglePlay;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<String> onQualityChanged;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;

  const _VideoControlPanel({
    required this.value,
    required this.fallbackDuration,
    required this.dragValue,
    required this.volume,
    required this.speed,
    required this.quality,
    required this.qualities,
    required this.onTogglePlay,
    required this.onVolumeChanged,
    required this.onSpeedChanged,
    required this.onQualityChanged,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  @override
  Widget build(BuildContext context) {
    final duration = value?.duration ?? fallbackDuration;
    final position = value?.position ?? Duration.zero;
    final maxMs = duration.inMilliseconds.toDouble();
    final positionMs = position.inMilliseconds.toDouble().clamp(0, maxMs);
    final sliderValue = dragValue ?? positionMs.toDouble();
    final isPlaying = value?.isPlaying ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 48,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSlashIcon(
                        icon: Symbols.volume_up,
                        slashedIcon: Symbols.volume_off,
                        slashed: volume == 0,
                        color: Colors.white,
                        size: 20,
                      ),
                      SizedBox(
                        width: 112,
                        child: _ViewerSlider(
                          value: volume,
                          max: 1,
                          onChanged: onVolumeChanged,
                        ),
                      ),
                    ],
                  ),
                ),
                Center(
                  child: IconButton(
                    key: const ValueKey('video-play-toggle'),
                    icon: Icon(
                      isPlaying ? Symbols.pause : Symbols.play_arrow,
                      color: Colors.white,
                      fill: 1,
                    ),
                    onPressed: onTogglePlay,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _VideoSettingsButton(
                    speed: speed,
                    quality: quality,
                    qualities: qualities,
                    onSpeedChanged: onSpeedChanged,
                    onQualityChanged: onQualityChanged,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              SizedBox(
                width: 42,
                child: Text(
                  _formatViewerDuration(position),
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
              Expanded(
                child: _ViewerSlider(
                  value: maxMs <= 0
                      ? 0
                      : sliderValue.clamp(0, maxMs).toDouble(),
                  max: maxMs <= 0 ? 1 : maxMs,
                  onChanged: maxMs <= 0 ? null : onSeekChanged,
                  onChangeEnd: maxMs <= 0 ? null : onSeekEnd,
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  _formatViewerDuration(duration),
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewerSlider extends StatelessWidget {
  final double value;
  final double max;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  const _ViewerSlider({
    required this.value,
    required this.max,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 2,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
        activeTrackColor: Colors.white,
        inactiveTrackColor: Colors.white30,
        thumbColor: Colors.white,
      ),
      child: Slider(
        min: 0,
        max: max,
        value: value.clamp(0, max).toDouble(),
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
      ),
    );
  }
}

String _formatViewerDuration(Duration duration) {
  final seconds = duration.inSeconds;
  final minutes = seconds ~/ 60;
  if (minutes >= 60) {
    return '${minutes ~/ 60}:${pad2(minutes % 60)}:${pad2(seconds % 60)}';
  }
  return '${pad2(minutes)}:${pad2(seconds % 60)}';
}

class _VideoSettingsButton extends StatelessWidget {
  static const speeds = [0.5, 1.0, 1.2, 1.5, 1.7, 2.0];

  final double speed;
  final String? quality;
  final List<String> qualities;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<String> onQualityChanged;

  const _VideoSettingsButton({
    required this.speed,
    required this.quality,
    required this.qualities,
    required this.onSpeedChanged,
    required this.onQualityChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopupMenuButton<String>(
      key: const ValueKey('video-settings'),
      color: MediaAccent.schemeOf(context).surfaceContainerHigh,
      tooltip: l10n.videoViewerSettings,
      icon: const Icon(Symbols.settings, color: Colors.white),
      onSelected: (value) {
        if (value.startsWith('speed:')) {
          onSpeedChanged(double.parse(value.substring(6)));
        } else if (value.startsWith('quality:')) {
          onQualityChanged(value.substring(8));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          height: 38,
          child: Text(
            l10n.videoViewerSpeed,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
        for (final value in speeds)
          PopupMenuItem<String>(
            value: 'speed:$value',
            height: 38,
            child: _SettingChoice(
              label: value == 1
                  ? '1.0x'
                  : '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}x',
              selected: value == speed,
            ),
          ),
        if (qualities.length > 1) const PopupMenuDivider(),
        if (qualities.length > 1)
          PopupMenuItem<String>(
            enabled: false,
            height: 38,
            child: Text(
              l10n.videoViewerQuality,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
        if (qualities.length > 1)
          for (final value in qualities)
            PopupMenuItem<String>(
              value: 'quality:$value',
              height: 38,
              child: _SettingChoice(label: value, selected: value == quality),
            ),
      ],
    );
  }
}

class _SettingChoice extends StatelessWidget {
  final String label;
  final bool selected;

  const _SettingChoice({required this.label, required this.selected});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: Colors.white)),
        ),
        if (selected)
          Icon(Symbols.check, color: MediaAccent.of(context), size: 18),
      ],
    );
  }
}

class _CounterShimmer extends StatefulWidget {
  const _CounterShimmer();

  @override
  State<_CounterShimmer> createState() => _CounterShimmerState();
}

class _CounterShimmerState extends State<_CounterShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Opacity(
        opacity: 0.25 + 0.35 * _controller.value,
        child: Container(
          width: 112,
          height: 17,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      ),
    );
  }
}
