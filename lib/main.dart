import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:kolibri/kolibri.dart' show initKolibri;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:video_player_media_kit/video_player_media_kit.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:m3e_collection/m3e_collection.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'backend/api.dart';
import 'core/cache/desktop_memory.dart';
import 'core/cache/info_cache.dart';
import 'core/utils/logger.dart';
import 'core/utils/media_cache.dart';
import 'core/cache/self_presence.dart';
import 'core/storage/app_instance.dart';
import 'core/storage/draft_store.dart';
import 'core/storage/archived_chats_store.dart';
import 'core/storage/chat_encryption_store.dart';
import 'core/config/app_accent.dart';
import 'core/config/telegram_typography.dart';
import 'core/config/app_amoled.dart';
import 'core/config/app_appearance.dart';
import 'core/config/app_show_extra_info.dart';
import 'core/config/app_spectrum_background.dart';
import 'core/config/app_bubble_behavior.dart';
import 'core/config/komet_settings.dart';
import 'core/config/call_no_mute.dart';
import 'core/config/debug_test.dart';
import 'core/config/desktop_notification_settings.dart';
import 'core/config/app_bubble_shape.dart';
import 'core/config/app_cache_extent.dart';
import 'core/config/app_fonts.dart';
import 'core/config/custom_font_service.dart';
import 'core/config/app_message_actions_style.dart';
import 'core/config/app_microphone.dart';
import 'core/config/app_swipe_back_desktop.dart';
import 'core/config/app_pranks.dart';
import 'core/config/app_stories.dart';
import 'core/config/app_commands.dart';
import 'core/config/app_phonebook_names.dart';
import 'core/contacts/device_contacts_service.dart';
import 'core/config/app_link_preview.dart';
import 'core/config/app_media_cache.dart';
import 'core/config/app_video_note_quality.dart';
import 'core/config/app_pill_gradient.dart';
import 'core/config/app_visual_style.dart';
import 'core/config/desktop_folders.dart';
import 'core/config/desktop_downloads.dart';
import 'core/config/app_chat_chrome.dart';
import 'core/config/app_composer_background.dart';
import 'core/config/app_composer_style.dart';
import 'core/config/app_nav_pill_style.dart';
import 'core/config/app_wallpaper_tint.dart';
import 'core/storage/chat_wallpaper_store.dart';
import 'core/utils/wallpaper_seed.dart';
import 'core/config/app_theme_mode.dart';
import 'core/config/app_theme_schedule.dart';
import 'core/config/app_digital_id_mode.dart';
import 'backend/modules/account.dart';
import 'backend/modules/chats.dart';
import 'backend/modules/comments.dart';
import 'backend/modules/contacts.dart';
import 'backend/modules/file_uploader.dart';
import 'backend/modules/folders.dart';
import 'backend/modules/messages.dart';
import 'backend/modules/outbox.dart';
import 'backend/modules/polls.dart';
import 'backend/modules/stickers.dart';
import 'backend/modules/animoji.dart';
import 'backend/modules/stories.dart';
import 'backend/modules/self_check.dart';
import 'backend/modules/shared_content.dart';
import 'backend/modules/webapp.dart';
import 'backend/modules/digital_id.dart';
import 'core/calls/call_bridge.dart';
import 'core/calls/call_controller.dart';
import 'core/links/deep_link_service.dart';
import 'frontend/screens/calls/call_screen.dart';
import 'core/push/fkm_controller.dart';
import 'core/push/macos_notifications.dart';
import 'core/push/notification_bridge.dart';
import 'core/share/share_intent_bridge.dart';
import 'core/push/push_service.dart';
import 'core/storage/app_database.dart';
import 'core/transport/tls_config.dart';
import 'core/transport/traffic_monitor.dart';
import 'core/transport/vpn_bypass.dart';
import 'core/storage/token_storage.dart';
import 'core/utils/haptics.dart';
import 'core/utils/debug_session_log.dart';
import 'core/protocol/packet.dart';
import 'frontend/debug/fps_overlay_layer.dart';
import 'frontend/screens/auth/login_screen.dart';
import 'frontend/screens/chats/chat_list_screen.dart';
import 'frontend/screens/chats/chat_screen.dart';
import 'frontend/widgets/adaptive_shell.dart';
import 'frontend/widgets/custom_notification.dart';
import 'frontend/widgets/desktop_shortcuts.dart';
import 'frontend/widgets/desktop_zoom.dart';
import 'frontend/widgets/desktop_appearance.dart';
import 'frontend/widgets/liquid_glass.dart';
import 'frontend/widgets/max_link_nav.dart' show openChatById;
import 'frontend/widgets/overlay_coordinates.dart';
import 'frontend/widgets/small_spinner.dart';
import 'frontend/widgets/theme_reveal.dart';
import 'frontend/widgets/floating_call_badge.dart';
import 'frontend/widgets/floating_video_note.dart';

final api = Api();
final accountModule = AccountModule(api, onAccountReset: () {
  stickersModule.clear();
  releaseIdleGraphics();
});
final messagesModule = MessagesModule(api);
final commentsModule = CommentsModule(api);
final sharedContentModule = SharedContentModule(api);
final pollsModule = PollsModule(api);
final stickersModule = StickersModule(api);
final animojiModule = AnimojiModule(api);
final webAppModule = WebAppModule(api);
final digitalIdModule = DigitalIdModule(webAppModule);
final fileUploader = FileUploader(api: api, messages: messagesModule);
final storiesModule = StoriesModule(api);
final bannersModule = accountModule.banners;
final RouteObserver<PageRoute<dynamic>> appRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

bool isOnemeFlavor = false;

const ProgressIndicatorThemeData _expressiveProgressTheme =
    ProgressIndicatorThemeData(year2023: false);

const PageTransitionsTheme _appPageTransitions = PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.windows: ZoomPageTransitionsBuilder(),
    TargetPlatform.linux: ZoomPageTransitionsBuilder(),
  },
);

Future<Locale> _loadInitialLocale() async {
  final prefs = await SharedPreferences.getInstance();
  final code = prefs.getString('app_locale');
  if (code != null && (code == 'en' || code == 'ru')) {
    return Locale(code);
  }
  final platform = WidgetsBinding.instance.platformDispatcher.locale;
  if (platform.languageCode == 'en' || platform.languageCode == 'ru') {
    return Locale(platform.languageCode);
  }
  return const Locale('ru');
}

void _installLogCapture() {
  final previousDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) {
      final t = DateTime.now();
      final stamp =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}.${t.millisecond.toString().padLeft(3, '0')}';
      DebugSessionLog.instance.recordLogLine('  |$stamp P $message');
    }
    previousDebugPrint(message, wrapWidth: wrapWidth);
  };

  final previousFlutterOnError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    DebugSessionLog.instance.recordLogLine(
      '  |         FlutterError: ${details.exceptionAsString()}',
    );
    if (details.stack != null) {
      DebugSessionLog.instance.recordLogLine(details.stack.toString());
    }
    if (previousFlutterOnError != null) {
      previousFlutterOnError(details);
    } else {
      FlutterError.presentError(details);
    }
  };

  final previousPlatformOnError = ui.PlatformDispatcher.instance.onError;
  ui.PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    DebugSessionLog.instance.recordLogLine('  |         Uncaught: $error');
    DebugSessionLog.instance.recordLogLine(stack.toString());
    if (previousPlatformOnError != null) {
      return previousPlatformOnError(error, stack);
    }
    return false;
  };
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  configureDesktopImages(
    PaintingBinding.instance.imageCache,
    defaultTargetPlatform,
  );
  await initKolibri();
  DebugTest.parse(args);
  CallNoMute.parse(args);
  _installLogCapture();
  VideoPlayerMediaKit.ensureInitialized(
    windows: true,
    linux: true,
    macOS: true,
  );
  if (AppInstance.isNamed) {
    SharedPreferences.setPrefix('flutter.${AppInstance.id}.');
  }
  await TlsConfig.applyMincifryTrust();
  await AppDatabase.init();
  final activeAccountId = await TokenStorage.getActiveAccountId();
  if (activeAccountId != null) {
    await ContactsModule.primeCacheFromDb(activeAccountId);
  }
  attachInfoCacheApi(api);
  chats.attachGlobalPushHandlers(api);
  unawaited(FkmController.instance.init(api));
  FoldersModule.attachGlobalPushHandlers(api);
  TranscriptionPushHandler.attach(api);
  commentsModule.attachPushHandlers(api);
  storiesModule.attach();
  unawaited(storiesModule.loadCache());
  unawaited(DeepLinkService.instance.init());

  final packageInfoFuture = PackageInfo.fromPlatform();
  final localeFuture = _loadInitialLocale();
  final hapticsFuture = Haptics.load();
  final prefsFuture = SharedPreferences.getInstance();
  final accentFuture = AppAccent.load();
  final bubbleShapeFuture = AppBubbleShape.load();
  final bubbleBehaviorFuture = AppBubbleBehavior.load();
  final cacheExtentFuture = AppCacheExtent.load();
  final themeModeFuture = AppThemeModeConfig.load();
  final amoledFuture = AppAmoled.load();
  final pillGradientFuture = AppPillGradient.load();
  final visualStyleFuture = AppVisualStyle.load();
  final liquidGlassFuture = LiquidGlass.load();
  final chatChromeFuture = AppChatChrome.load();
  final composerStyleFuture = AppComposerStyle.load();
  final composerBackgroundFuture = AppComposerBackground.load();
  final navPillStyleFuture = AppNavPillStyle.load();
  final wallpaperTintFuture = AppWallpaperTint.load();
  final themeScheduleFuture = AppThemeSchedule.load();
  final messageActionsFuture = AppMessageActionsStyle.load();
  final swipeBackFuture = AppSwipeBackDesktop.load();
  final microphoneFuture = AppMicrophone.load();
  final pranksFuture = AppPranks.load();
  final storiesFuture = AppStories.load();
  final commandsFuture = AppCommands.load();
  final phonebookNamesFuture = AppPhonebookNames.load();
  final linkPreviewFuture = AppLinkPreview.load();
  final cacheLimitFuture = AppMediaCacheLimit.load();
  final videoNoteResolutionFuture = AppVideoNoteResolution.load();
  final videoNoteFpsFuture = AppVideoNoteFps.load();
  final videoNoteRearCameraFuture = AppVideoNoteRearCamera.load();
  final digitalIdNativeFuture = AppDigitalIdNative.load();
  final showExtraInfoFuture = AppShowExtraInfo.load();
  final spectrumBackgroundFuture = AppSpectrumBackground.load();
  final trafficCaptureFuture = TrafficMonitor.instance.load();
  final debugLogFuture = DebugSessionLog.instance.init();

  final packageInfo = await packageInfoFuture;
  isOnemeFlavor = packageInfo.packageName == 'ru.oneme.app';

  final initialLocale = await localeFuture;

  await hapticsFuture;

  final prefs = await prefsFuture;
  await FileHistoryCache.load(prefs);
  await DraftStore.instance.load();
  await ArchivedChatsStore.instance.load();
  await ChatEncryptionStore.instance.load();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
    await DesktopNotificationSettings.load();
  }
  await KometSettings.load();
  if (KometSettings.ghostMode.value) SelfPresence.markOffline();
  await ContactCache.load();
  final initialFpsOverlay = prefs.getBool('dev_fps_overlay') ?? false;
  final initialVpnBypass = prefs.getBool(VpnBypassService.prefKey) ?? false;
  final initialTlsInsecure = prefs.getBool(TlsConfig.prefKey) ?? false;
  final initialFontId =
      prefs.getString(AppFonts.prefKey) ?? AppFonts.fallback.id;
  final initialFontScale = AppFonts.clampScale(
    prefs.getDouble(AppFonts.scalePrefKey) ?? AppFonts.defaultScale,
  );
  if (AppFonts.resolve(initialFontId).isCustom) {
    await CustomFontService.preloadCached();
  } else {
    unawaited(CustomFontService.preloadCached());
  }
  final initialAccentSeed = await accentFuture;
  await Future.wait<dynamic>([
    ChatWallpaperStore.instance.load(),
    TelegramAccent.setting.load(),
    bubbleShapeFuture,
    bubbleBehaviorFuture,
    cacheExtentFuture,
    themeModeFuture,
    amoledFuture,
    pillGradientFuture,
    visualStyleFuture,
    if (isDesktopPlatform) ...[
      DesktopFolders.telegram.load(),
      DesktopDownloads.directory.load(),
      DesktopDownloads.askEachTime.load(),
      DesktopFolders.standard.load(),
    ],
    liquidGlassFuture,
    chatChromeFuture,
    composerStyleFuture,
    composerBackgroundFuture,
    navPillStyleFuture,
    wallpaperTintFuture,
    themeScheduleFuture,
    messageActionsFuture,
    swipeBackFuture,
    microphoneFuture,
    pranksFuture,
    storiesFuture,
    commandsFuture,
    phonebookNamesFuture,
    linkPreviewFuture,
    cacheLimitFuture,
    MediaRetentionGroup.load(),
    videoNoteResolutionFuture,
    videoNoteFpsFuture,
    videoNoteRearCameraFuture,
    digitalIdNativeFuture,
    showExtraInfoFuture,
    spectrumBackgroundFuture,
  ]);
  await DeviceContactsService.loadFromStartup();
  await trafficCaptureFuture;
  await debugLogFuture;
  if (!kIsWeb) MediaCache.startMaintenance();
  runApp(
    KometApp(
      initialLocale: initialLocale,
      initialFpsOverlay: initialFpsOverlay,
      initialVpnBypass: initialVpnBypass,
      initialTlsInsecure: initialTlsInsecure,
      initialFontId: initialFontId,
      initialFontScale: initialFontScale,
      initialZoomPercent:
          prefs.getInt(DesktopZoom.preferenceKey) ??
          DesktopZoom.defaultPercent,
      initialAccentSeed: initialAccentSeed,
    ),
  );
}

class KometApp extends StatefulWidget {
  const KometApp({
    super.key,
    required this.initialLocale,
    this.initialFpsOverlay = false,
    this.initialVpnBypass = false,
    this.initialTlsInsecure = false,
    required this.initialFontId,
    required this.initialFontScale,
    this.initialZoomPercent = DesktopZoom.defaultPercent,
    this.initialAccentSeed,
  });

  final Locale initialLocale;
  final bool initialFpsOverlay;
  final bool initialVpnBypass;
  final bool initialTlsInsecure;
  final String initialFontId;
  final double initialFontScale;
  final int initialZoomPercent;
  final Color? initialAccentSeed;
  static final navigatorKey = GlobalKey<NavigatorState>();

  static KometAppState? stateOf(BuildContext context) {
    return context.findAncestorStateOfType<KometAppState>();
  }

  @override
  State<KometApp> createState() => KometAppState();
}

class KometAppState extends State<KometApp>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _fallbackSeed = Color(0xFFC1C4FF);

  final GlobalKey _captureBoundaryKey = GlobalKey();
  OverlayEntry? _revealEntry;
  AnimationController? _revealController;
  ui.Image? _revealImage;

  late Locale _locale;
  late String _fontId;
  bool _isLoggingOut = false;
  bool _shellReady = false;
  bool _incomingRouteActive = false;
  IncomingCall? _pendingIncoming;
  late final ValueNotifier<Color?> accentSeed = ValueNotifier(
    widget.initialAccentSeed,
  );
  final ValueNotifier<Color?> wallpaperSeed = ValueNotifier(null);
  StreamSubscription<SessionExpiredException>? _sessionExpiredSub;
  StreamSubscription<LoginStatus>? _loginStatusSub;
  StreamSubscription<VpnBypassResult>? _vpnBypassSub;
  StreamSubscription<IncomingCall>? _callIncomingSub;
  StreamSubscription<String>? _serverErrorSub;
  StreamSubscription<AccountNotice>? _accountNoticeSub;
  MacOSNotifications? _macOSNotifications;
  Timer? _scheduleTimer;
  String? _lastVpnNotice;
  DateTime _lastVpnNoticeAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastServerError;
  DateTime _lastServerErrorAt = DateTime.fromMillisecondsSinceEpoch(0);
  late final ValueNotifier<bool> fpsOverlayEnabled = ValueNotifier(
    widget.initialFpsOverlay,
  );
  late final ValueNotifier<bool> vpnBypassEnabled = ValueNotifier(
    widget.initialVpnBypass,
  );
  late final ValueNotifier<bool> tlsInsecureEnabled = ValueNotifier(
    widget.initialTlsInsecure,
  );
  late final ValueNotifier<double> fontScale = ValueNotifier(
    widget.initialFontScale,
  );
  final _profileUpdateController = StreamController<void>.broadcast();
  Stream<void> get profileUpdateStream => _profileUpdateController.stream;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
    _fontId = widget.initialFontId;

    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.macOS &&
        !DebugTest.enabled) {
      _macOSNotifications = MacOSNotifications(
        openChat: _openChatFromMacOSNotification,
        visibleChatId: () => ChatScreen.visibleDesktopChatId,
        labels: () => lookupAppLocalizations(_locale),
        showNotice: (message) {
          final overlay = KometApp.navigatorKey.currentState?.overlay;
          if (overlay != null) {
            showCustomNotificationOnOverlay(overlay, message);
          }
        },
        sendReply: _replyFromNotification,
        markRead: _readFromNotification,
      )..start();
    }

    WidgetsBinding.instance.addObserver(this);
    didChangeMetrics();
    AppThemeModeConfig.current.addListener(_onThemeModeChanged);
    AppAmoled.current.addListener(_onAmoledChanged);
    AppThemeSchedule.current.addListener(_onScheduleChanged);
    AppWallpaperTint.current.addListener(_onWallpaperTintChanged);
    ChatWallpaperStore.instance.revision.addListener(_onWallpaperTintChanged);
    _lastAppliedThemeMode = _effectiveThemeMode;
    _rescheduleSwitch();
    unawaited(_refreshWallpaperSeed());

    api.setReconnectCallback(() async {
      try {
        final accountId = await TokenStorage.getActiveAccountId();
        if (accountId != null) {
          final token = await TokenStorage.readToken(accountId);
          if (token != null) {
            await accountModule.login(accountId: accountId, token: token);
          }
        }
      } catch (e) {
        logger.w('reconnect login failed: $e');
      }
    });

    _loginStatusSub = accountModule.loginStatusStream.listen((status) async {
      if (status == LoginStatus.success) {
        DeepLinkService.instance.markReady();
        NotificationBridge.instance.markReady();
        _macOSNotifications?.onLogin();
        ShareIntentBridge.instance.markReady();
        unawaited(_refreshWallpaperSeed());
        CallController.instance.init(api);
        OutboxService.instance.init(api, messagesModule);
        SelfCheckService.instance.init(api);
        SelfCheckService.instance.checkNow();
        if (isOnemeFlavor) {
          await PushService.instance.init(api: api, account: accountModule);
          await PushService.instance.onLoginSuccess();
          await _ensureFullScreenIntentPermission();
        }
      }
    });

    _callIncomingSub = CallController.instance.incomingCalls.listen(
      _onIncomingCall,
    );
    CallController.instance.appResumed = true;
    CallBridge.instance.init();
    NotificationBridge.instance.init();
    ShareIntentBridge.instance.init();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      CallBridge.instance.checkInitialCall();
      unawaited(NotificationBridge.instance.checkInitialChat());
      unawaited(ShareIntentBridge.instance.checkInitialShare());
    });

    _sessionExpiredSub = api.sessionExpiredStream.listen((
      SessionExpiredException e,
    ) async {
      if (_isLoggingOut) return;
      _isLoggingOut = true;

      await PushService.instance.unregister();

      final accountId = await TokenStorage.getActiveAccountId();
      if (accountId != null) {
        await accountModule.removeAccount(accountId);
      }

      final navState = KometApp.navigatorKey.currentState;
      if (navState != null) {
        final overlay = navState.overlay;
        if (overlay != null) {
          showCustomNotificationOnOverlay(overlay, e.message);
        }

        await navState.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
      _isLoggingOut = false;
    });

    _vpnBypassSub = VpnBypassService.instance.events.listen((r) {
      final msg = r.bound
          ? 'Обход VPN включён — прямое подключение через '
                '${r.boundInterface ?? r.transport ?? 'сеть без VPN'}'
          : 'Обход VPN не удался, подключение через туннель'
                '${r.reason != null ? ' (${r.reason})' : ''}';

      final now = DateTime.now();
      if (msg == _lastVpnNotice &&
          now.difference(_lastVpnNoticeAt).inSeconds < 10) {
        return;
      }
      _lastVpnNotice = msg;
      _lastVpnNoticeAt = now;

      final overlay = KometApp.navigatorKey.currentState?.overlay;
      if (overlay != null) {
        showCustomNotificationOnOverlay(overlay, msg);
      }
    });

    _serverErrorSub = api.errorStream.listen((msg) {
      final now = DateTime.now();
      if (msg == _lastServerError &&
          now.difference(_lastServerErrorAt).inSeconds < 3) {
        return;
      }
      _lastServerError = msg;
      _lastServerErrorAt = now;

      final overlay = KometApp.navigatorKey.currentState?.overlay;
      if (overlay != null) {
        showCustomNotificationOnOverlay(overlay, msg);
      }
    });

    _accountNoticeSub = accountModule.noticeStream.listen((notice) {
      final overlay = KometApp.navigatorKey.currentState?.overlay;
      final ctx = KometApp.navigatorKey.currentContext;
      if (overlay == null || ctx == null || !ctx.mounted) return;
      final l10n = AppLocalizations.of(ctx);
      if (l10n == null) return;
      final message = switch (notice) {
        AccountNotice.resurrectingProfile => l10n.profileResurrecting,
      };
      showCustomNotificationOnOverlay(overlay, message);
    });
  }

  Future<void> _ensureFullScreenIntentPermission() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('fsi_prompted') ?? false) return;
    if (await CallBridge.instance.canUseFullScreenIntent()) return;
    await prefs.setBool('fsi_prompted', true);
    await CallBridge.instance.openFullScreenIntentSettings();
  }

  void _onIncomingCall(IncomingCall call) {
    _pendingIncoming = call;
    _presentIncomingCall();
  }

  void markShellReady() {
    if (_shellReady) return;
    _shellReady = true;
    _macOSNotifications?.markNavigationReady();
    _presentIncomingCall();
  }

  Future<void> onNotificationsEnabled() async {
    await _macOSNotifications?.onEnabled();
  }

  Future<void> _ensureNotificationSession(int accountId) async {
    if (!accountModule.isLoggedIn) {
      await accountModule.loginStatusStream
          .firstWhere((status) => status != LoginStatus.loading)
          .timeout(const Duration(seconds: 20));
    }
    if (await TokenStorage.getActiveAccountId() != accountId ||
        !accountModule.isLoggedIn ||
        !mounted) {
      throw StateError('Inactive notification session');
    }
  }

  Future<void> _replyFromNotification(
    MacOSNotificationMessage message,
    String text,
  ) async {
    final (:accountId, :chatId) = message.target;
    await _ensureNotificationSession(accountId);
    final chat = (await chats.getChat(accountId, chatId)).firstOrNull;
    if (chat == null ||
        chat.confirmBeforeSend ||
        await TokenStorage.getActiveAccountId() != accountId ||
        !accountModule.isLoggedIn ||
        ChatEncryptionStore.instance.isEnabled(accountId, chatId)) {
      throw StateError('Quick reply unavailable');
    }
    await messagesModule.sendMessage(
      accountId,
      chatId,
      text,
      replyToMessageId: message.id,
    );
  }

  Future<void> _readFromNotification(MacOSNotificationMessage message) async {
    final (:accountId, :chatId) = message.target;
    await _ensureNotificationSession(accountId);
    await chats.markReadUpTo(
      api,
      accountId,
      chatId,
      message.id.toString(),
      message.time,
      remaining: null,
    );
  }

  Future<void> _openChatFromMacOSNotification(int accountId, int chatId) async {
    await WidgetsBinding.instance.endOfFrame;
    final context = KometApp.navigatorKey.currentContext;
    if (context == null ||
        !context.mounted ||
        ChatScreen.visibleDesktopChatId == chatId) {
      return;
    }
    await openChatById(context, chatId, desktopAccountId: accountId);
  }

  void _presentIncomingCall() {
    final call = _pendingIncoming;
    if (call == null || _incomingRouteActive || !_shellReady) return;
    final navState = KometApp.navigatorKey.currentState;
    if (navState == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _presentIncomingCall(),
      );
      return;
    }
    _incomingRouteActive = true;
    navState
        .push(
          MaterialPageRoute(
            builder: (_) => CallScreen(
              name: ContactCache.get(call.callerId) ?? call.callerName ?? '',
              avatarUrl: ContactCache.getAvatar(call.callerId),
              incoming: call,
              autoAccept: call.autoAccept,
            ),
          ),
        )
        .whenComplete(() {
          _incomingRouteActive = false;
          if (identical(_pendingIncoming, call)) _pendingIncoming = null;
        });
  }

  @override
  void didChangeMetrics() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view != null) unawaited(MacGraphicsBudget.update(view.physicalSize));
  }

  @override
  void didHaveMemoryPressure() => releaseIdleGraphics();

  @override
  void dispose() {
    _finishReveal();
    _sessionExpiredSub?.cancel();
    _loginStatusSub?.cancel();
    _vpnBypassSub?.cancel();
    _callIncomingSub?.cancel();
    _serverErrorSub?.cancel();
    _accountNoticeSub?.cancel();
    _macOSNotifications?.dispose();
    _scheduleTimer?.cancel();
    AppThemeModeConfig.current.removeListener(_onThemeModeChanged);
    AppAmoled.current.removeListener(_onAmoledChanged);
    AppThemeSchedule.current.removeListener(_onScheduleChanged);
    AppWallpaperTint.current.removeListener(_onWallpaperTintChanged);
    ChatWallpaperStore.instance.revision.removeListener(
      _onWallpaperTintChanged,
    );
    WidgetsBinding.instance.removeObserver(this);
    _profileUpdateController.close();
    fpsOverlayEnabled.dispose();
    vpnBypassEnabled.dispose();
    tlsInsecureEnabled.dispose();
    fontScale.dispose();
    accentSeed.dispose();
    wallpaperSeed.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    CallController.instance.appResumed = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.inactive && CallController.instance.isBusy) {
      unawaited(CallBridge.instance.ensureOngoing());
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      DebugSessionLog.instance.flushNow();
      SelfCheckService.instance.pause();
    }
    if (state != AppLifecycleState.resumed) return;
    api.wakeUp();
    SelfCheckService.instance.resume();
    if (!CallController.instance.isBusy) {
      unawaited(CallBridge.instance.dropOngoing());
    }
    CallBridge.instance.checkInitialCall();
    unawaited(NotificationBridge.instance.checkInitialChat());
    unawaited(ShareIntentBridge.instance.checkInitialShare());
    if (AppThemeModeConfig.current.value != AppThemeMode.schedule) return;
    _rescheduleSwitch();
    final next = _effectiveThemeMode;
    if (next == _lastAppliedThemeMode) return;
    _lastAppliedThemeMode = next;
    if (mounted) setState(() {});
  }

  void _onThemeModeChanged() {
    _rescheduleSwitch();
    _lastAppliedThemeMode = _effectiveThemeMode;
    if (mounted) setState(() {});
  }

  void _onAmoledChanged() {
    if (mounted) setState(() {});
  }

  void _onScheduleChanged() {
    if (AppThemeModeConfig.current.value != AppThemeMode.schedule) return;
    _rescheduleSwitch();
    final next = _effectiveThemeMode;
    if (next == _lastAppliedThemeMode) return;
    _lastAppliedThemeMode = next;
    if (mounted) setState(() {});
  }

  ThemeMode _lastAppliedThemeMode = ThemeMode.system;

  void _rescheduleSwitch() {
    _scheduleTimer?.cancel();
    _scheduleTimer = null;
    if (AppThemeModeConfig.current.value != AppThemeMode.schedule) return;
    final until = AppThemeSchedule.current.value.durationUntilNextSwitch(
      DateTime.now(),
    );
    _scheduleTimer = Timer(until, () {
      if (!mounted) return;
      _lastAppliedThemeMode = _effectiveThemeMode;
      setState(() {});
      _rescheduleSwitch();
    });
  }

  ThemeMode get _effectiveThemeMode => AppThemeModeConfig.resolve(
    AppThemeModeConfig.current.value,
    AppThemeSchedule.current.value,
    DateTime.now(),
  );

  Future<void> applyThemeMode(AppThemeMode mode) async {
    await AppThemeModeConfig.save(mode);
  }

  void applyThemeModeWithReveal(AppThemeMode mode, Offset center) {
    if (AppThemeModeConfig.current.value == mode) return;
    _runThemeReveal(center, () => AppThemeModeConfig.save(mode));
  }

  Future<void> applyAmoled(bool value) async {
    await AppAmoled.save(value);
  }

  void applyAmoledWithReveal(bool value, Offset center) {
    if (AppAmoled.current.value == value) return;
    _runThemeReveal(center, () => AppAmoled.save(value));
  }

  void _runThemeReveal(Offset center, Future<void> Function() apply) {
    final overlay = KometApp.navigatorKey.currentState?.overlay;
    final ctx = _captureBoundaryKey.currentContext;
    if (overlay == null || ctx == null) {
      apply();
      return;
    }
    if (MediaQuery.disableAnimationsOf(ctx)) {
      apply();
      return;
    }
    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      apply();
      return;
    }

    final ui.Image snapshot;
    try {
      final dpr = math.min(MediaQuery.of(ctx).devicePixelRatio, 2.0);
      snapshot = renderObject.toImageSync(pixelRatio: dpr);
    } catch (_) {
      apply();
      return;
    }

    _finishReveal();

    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    final entry = ThemeRevealOverlay.build(
      snapshot: snapshot,
      center: overlayLocalPoint(overlay, center),
      animation: controller,
    );

    _revealController = controller;
    _revealEntry = entry;
    _revealImage = snapshot;

    overlay.insert(entry);
    apply();

    WidgetsBinding.instance.endOfFrame.then((_) {
      if (_revealController != controller) return;
      controller.forward().then((_) {
        if (_revealController != controller) return;
        _finishReveal();
      }, onError: (_) {});
    });
  }

  void _finishReveal() {
    _revealEntry?.remove();
    _revealEntry = null;
    _revealController?.dispose();
    _revealController = null;
    final img = _revealImage;
    _revealImage = null;
    if (img != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => img.dispose());
    }
  }

  Future<void> applyThemeSchedule(ThemeSchedule schedule) async {
    await AppThemeSchedule.save(schedule);
  }

  Future<void> setFpsOverlayEnabled(bool value) async {
    if (fpsOverlayEnabled.value == value) return;
    fpsOverlayEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dev_fps_overlay', value);
  }

  Future<void> setVpnBypassEnabled(bool value) async {
    if (vpnBypassEnabled.value == value) return;
    vpnBypassEnabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(VpnBypassService.prefKey, value);
  }

  Future<void> setTlsInsecureEnabled(bool value) async {
    if (tlsInsecureEnabled.value == value) return;
    tlsInsecureEnabled.value = value;
    await TlsConfig.setInsecureAllowed(value);
  }

  Future<void> applyLocale(Locale locale) async {
    if (!AppLocalizations.supportedLocales.any(
      (l) => l.languageCode == locale.languageCode,
    )) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_locale', locale.languageCode);
    if (mounted) {
      setState(() => _locale = locale);
      _macOSNotifications?.refreshLocale();
    }
  }

  String get fontId => _fontId;

  Future<void> applyAccentColor(Color? seed) async {
    await AppAccent.save(seed);
    accentSeed.value = seed;
  }

  void _onWallpaperTintChanged() => unawaited(_refreshWallpaperSeed());

  Future<void> _refreshWallpaperSeed() async {
    if (!AppWallpaperTint.current.value) {
      wallpaperSeed.value = null;
      return;
    }
    final profile = await AppDatabase.loadActiveProfile();
    final accountId = profile?.id ?? 0;
    if (accountId == 0) {
      wallpaperSeed.value = null;
      return;
    }
    await ChatWallpaperStore.instance.load();
    final wallpaper = ChatWallpaperStore.instance.get(
      accountId,
      kGlobalWallpaperChatId,
    );
    final seed = await computeWallpaperSeed(wallpaper);
    if (!mounted) return;
    wallpaperSeed.value = seed;
  }

  Future<void> applyAppFont(String fontId) async {
    if (_fontId == fontId) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppFonts.prefKey, fontId);
    if (mounted) {
      setState(() => _fontId = fontId);
    }
  }

  Future<void> applyFontScale(double scale, {bool persist = true}) async {
    final next = AppFonts.clampScale(scale);
    fontScale.value = next;
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(AppFonts.scalePrefKey, next);
    }
  }

  void notifyProfileUpdate() {
    _profileUpdateController.add(null);
  }

  String? _themeCacheFontId;
  ColorScheme? _themeCacheLight;
  ColorScheme? _themeCacheDark;
  ThemeData? _lightTheme;
  ThemeData? _darkTheme;

  (Color, bool)? _seedCacheKey;
  ColorScheme? _seedCacheLight;
  ColorScheme? _seedCacheDark;

  ({ColorScheme light, ColorScheme dark}) _schemesForSeed(Color seed) {
    final key = (seed, AppVisualStyle.isTelegram);
    if (_seedCacheKey == key &&
        _seedCacheLight != null &&
        _seedCacheDark != null) {
      return (light: _seedCacheLight!, dark: _seedCacheDark!);
    }
    ColorScheme scheme(Brightness brightness) => AppVisualStyle.isTelegram
        ? TelegramPalette.scheme(seed, brightness)
        : ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    _seedCacheKey = key;
    _seedCacheLight = scheme(Brightness.light);
    _seedCacheDark = scheme(Brightness.dark);
    return (light: _seedCacheLight!, dark: _seedCacheDark!);
  }

  String get _effectiveFontId => AppAppearance.fontId(_fontId);

  void _rebuildThemesIfNeeded(ColorScheme light, ColorScheme dark) {
    if (_themeCacheFontId == _effectiveFontId &&
        _themeCacheLight == light &&
        _themeCacheDark == dark) {
      return;
    }
    _themeCacheFontId = _effectiveFontId;
    _themeCacheLight = light;
    _themeCacheDark = dark;
    final displayFont = AppDisplayFont(
      AppVisualStyle.isTelegram
          ? null
          : AppFonts.displayFamily(_effectiveFontId),
    );
    ThemeData buildTheme(ColorScheme scheme) {
      final base = ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        pageTransitionsTheme: _appPageTransitions,
        progressIndicatorTheme: _expressiveProgressTheme,
        extensions: [displayFont],
        textTheme: AppFonts.textTheme(
          _effectiveFontId,
          ThemeData(brightness: scheme.brightness).textTheme,
        ),
        scrollbarTheme: DesktopScrollBehavior.theme(scheme),
      );
      return withM3ETheme(
        AppVisualStyle.isTelegram ? TelegramTypography.apply(base) : base,
      );
    }

    _lightTheme = buildTheme(light);
    _darkTheme = buildTheme(dark);
  }

  ColorScheme _adjustDarkScheme(ColorScheme base) {
    if (AppAmoled.current.value) {
      return AppAppearance.amoled(base);
    }
    if (AppVisualStyle.isTelegram) return base;
    return base.copyWith(
      surface: Color.alphaBlend(
        base.primary.withValues(alpha: 0.05),
        const Color(0xFF0D0D14),
      ),
      surfaceContainerHigh: Color.alphaBlend(
        base.primary.withValues(alpha: 0.08),
        const Color(0xFF1A1A26),
      ),
      surfaceContainerHighest: Color.alphaBlend(
        base.primary.withValues(alpha: 0.12),
        const Color(0xFF262636),
      ),
    );
  }

  ColorScheme _adjustLightScheme(ColorScheme base) {
    if (AppVisualStyle.isTelegram) return base;
    return base.copyWith(
      surface: Color.alphaBlend(
        base.primary.withValues(alpha: 0.06),
        const Color(0xFFF5F5FA),
      ),
      surfaceContainerHigh: Color.alphaBlend(
        base.primary.withValues(alpha: 0.08),
        const Color(0xFFEAEAF2),
      ),
      surfaceContainerHighest: Color.alphaBlend(
        base.primary.withValues(alpha: 0.11),
        const Color(0xFFDEDEE8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ListenableBuilder(
          listenable: Listenable.merge([
            accentSeed,
            TelegramAccent.setting.current,
            wallpaperSeed,
            AppWallpaperTint.current,
            AppVisualStyle.current,
          ]),
          builder: (context, _) {
            final seed = AppVisualStyle.isTelegram
                ? TelegramAccent.setting.current.value
                : AppWallpaperTint.current.value && wallpaperSeed.value != null
                ? wallpaperSeed.value
                : accentSeed.value;
            final ColorScheme lightBase;
            final ColorScheme darkBase;
            if (seed != null) {
              final s = _schemesForSeed(seed);
              lightBase = s.light;
              darkBase = s.dark;
            } else if (lightDynamic != null && darkDynamic != null) {
              lightBase = lightDynamic;
              darkBase = darkDynamic;
            } else {
              final s = _schemesForSeed(_fallbackSeed);
              lightBase = lightDynamic ?? s.light;
              darkBase = darkDynamic ?? s.dark;
            }

            final lightScheme = _adjustLightScheme(lightBase);
            final darkScheme = _adjustDarkScheme(darkBase);

            _rebuildThemesIfNeeded(lightScheme, darkScheme);

            return MaterialApp(
              title: 'Komet',
              debugShowCheckedModeBanner: false,
              locale: _locale,
              themeMode: _effectiveThemeMode,
              scrollBehavior: const DesktopScrollBehavior(),
              themeAnimationDuration: Duration.zero,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: _lightTheme,
              darkTheme: _darkTheme,
              navigatorKey: KometApp.navigatorKey,
              navigatorObservers: [appRouteObserver],
              builder: (context, child) {
                final content = ValueListenableBuilder<double>(
                  valueListenable: fontScale,
                  child: child ?? const SizedBox.shrink(),
                  builder: (context, scale, appChild) {
                    Widget scaledChild = appChild!;
                    final effective = AppFonts.effectiveScale(
                      _effectiveFontId,
                      scale,
                    );
                    if ((effective - 1.0).abs() > 0.001) {
                      scaledChild = MediaQuery.withClampedTextScaling(
                        minScaleFactor: effective,
                        maxScaleFactor: effective,
                        child: scaledChild,
                      );
                    }
                    return ValueListenableBuilder<bool>(
                      valueListenable: fpsOverlayEnabled,
                      child: scaledChild,
                      builder: (context, fpsOn, sChild) {
                        return Stack(
                          fit: StackFit.expand,
                          clipBehavior: Clip.none,
                          children: [
                            RepaintBoundary(
                              key: _captureBoundaryKey,
                              child: sChild!,
                            ),
                            const Positioned.fill(
                              child: FloatingVideoNoteLayer(),
                            ),
                            const Positioned.fill(
                              child: FloatingCallBadgeLayer(),
                            ),
                            if (fpsOn) const FpsOverlayLayer(),
                          ],
                        );
                      },
                    );
                  },
                );
                final desktop = DesktopZoom(
                  initialPercent: widget.initialZoomPercent,
                  onOpenSettings: ChatListScreen.openDesktopSettings,
                  child: DesktopShortcuts(
                    onEscape: () =>
                        ChatListScreen.closeSearch() ||
                        ChatListScreen.closeSettingsTab() ||
                        ChatScreen.dismissDesktopChat(),
                    onCommandK: ChatListScreen.openSearch,
                    onChatSearch: ChatScreen.openDesktopSearch,
                    onNextUnreadChat: ChatListScreen.openNextUnreadChat,
                    onCopy: ChatScreen.copyDesktopSelection,
                    onMoveChat: ChatListScreen.moveChat,
                    onOpenChat: ChatListScreen.openHighlightedChat,
                    onSwitchChat: ChatListScreen.switchChat,
                    onFolder: ChatListScreen.selectFolderNumber,
                    onCloseChat: ChatListScreen.closeDesktopChat,
                    onSettings: ChatListScreen.openSettingsShortcut,
                    child: content,
                  ),
                );
                return DesktopWindowFrame(child: desktop);
              },
              home: const _StartupScreen(),
            );
          },
        );
      },
    );
  }
}

class _StartupScreen extends StatefulWidget {
  const _StartupScreen();

  @override
  State<_StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<_StartupScreen> {
  @override
  void initState() {
    super.initState();
    _tryAutoLogin();
  }

  Future<void> _tryAutoLogin() async {
    if (DebugTest.enabled) {
      await Future<void>.delayed(Duration.zero);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const AdaptiveShell()),
      );
      KometApp.stateOf(context)?.markShellReady();
      return;
    }

    unawaited(api.connect());

    int? accountId = await TokenStorage.getActiveAccountId();

    if (accountId == null || await TokenStorage.readToken(accountId) == null) {
      accountId = await _recoverActiveAccount();
    }

    if (!mounted) return;

    if (accountId == null) {
      _goToLogin();
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const AdaptiveShell()),
    );
    KometApp.stateOf(context)?.markShellReady();
  }

  Future<int?> _recoverActiveAccount() async {
    final profiles = await AppDatabase.loadAllProfiles();
    for (final profile in profiles) {
      if (await TokenStorage.readToken(profile.id) != null) {
        await TokenStorage.setActiveAccount(profile.id);
        await AppDatabase.setActiveAccount(profile.id);
        await ContactsModule.primeCacheFromDb(profile.id);
        return profile.id;
      }
    }
    return null;
  }

  void _goToLogin() {
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      KometApp.stateOf(context)?.markShellReady();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: Center(child: SmallSpinner(size: 36, color: cs.primary)),
    );
  }
}
