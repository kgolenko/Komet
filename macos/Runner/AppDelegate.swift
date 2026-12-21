import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, NSWindowDelegate {
  private var desktopNotificationChannel: FlutterMethodChannel?
  private var statusItem: NSStatusItem?
  private let unreadItem = NSMenuItem()
  private var runInBackground = false

  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    mainFlutterWindow?.delegate = self
    let channel = FlutterMethodChannel(
      name: "ru.komet.app/desktop_notifications",
      binaryMessenger: controller.engine.binaryMessenger
    )
    desktopNotificationChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "configureMenu":
        guard let arguments = call.arguments as? [String: Any],
              let open = arguments["open"] as? String,
              let settings = arguments["settings"] as? String,
              let quit = arguments["quit"] as? String,
              let background = arguments["background"] as? Bool else {
          result(FlutterError(code: "invalid_menu", message: nil, details: nil))
          return
        }
        self?.runInBackground = background
        self?.configureMenu(open: open, settings: settings, quit: quit)
        result(nil)
      case "setBadge":
        guard let arguments = call.arguments as? [String: Any],
              let count = arguments["count"] as? Int, count >= 0,
              let label = arguments["label"] as? String else {
          result(FlutterError(code: "invalid_badge", message: nil, details: nil))
          return
        }
        NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil
        self?.unreadItem.title = label
        self?.statusItem?.button?.title = count > 0 ? " \(count)" : ""
        self?.statusItem?.button?.toolTip = label
        result(nil)
      case "needsPermission":
        UNUserNotificationCenter.current().getNotificationSettings { settings in
          DispatchQueue.main.async { result(settings.authorizationStatus == .notDetermined) }
        }
      case "activate":
        self?.activateMainWindow()
        result(nil)
      case "isKeyWindow":
        result(NSApp.isActive && self?.mainFlutterWindow?.isKeyWindow == true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func configureMenu(open: String, settings: String, quit: String) {
    if statusItem == nil {
      statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
      let icon = NSApp.applicationIconImage.copy() as? NSImage
      icon?.size = NSSize(width: 18, height: 18)
      statusItem?.button?.image = icon
      statusItem?.button?.imagePosition = .imageLeading
    }
    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.addItem(withTitle: open, action: #selector(activateMainWindow), keyEquivalent: "").target = self
    unreadItem.menu?.removeItem(unreadItem)
    unreadItem.isEnabled = false
    menu.addItem(unreadItem)
    menu.addItem(.separator())
    menu.addItem(withTitle: settings, action: #selector(openPreferences), keyEquivalent: "").target = self
    menu.addItem(withTitle: quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
    statusItem?.menu = menu
  }

  @objc private func openPreferences() {
    activateMainWindow()
    (mainFlutterWindow as? MainFlutterWindow)?.openPreferences(nil)
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard runInBackground && sender === mainFlutterWindow else { return true }
    sender.orderOut(nil)
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if mainFlutterWindow?.isVisible == false {
      activateMainWindow()
      return false
    }
    return true
  }

  @objc private func activateMainWindow() {
    guard let window = mainFlutterWindow else { return }
    NSApp.unhide(nil)
    if window.isMiniaturized {
      window.deminiaturize(nil)
    }
    window.makeKeyAndOrderFront(nil)
    if #available(macOS 14.0, *) {
      NSApp.activate()
    } else {
      NSApp.activate(ignoringOtherApps: true)
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return !runInBackground
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
