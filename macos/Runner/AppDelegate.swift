import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var desktopNotificationChannel: FlutterMethodChannel?

  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "ru.komet.app/desktop_notifications",
      binaryMessenger: controller.engine.binaryMessenger
    )
    desktopNotificationChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "setBadge":
        guard let count = call.arguments as? Int, count >= 0 else {
          result(FlutterError(code: "invalid_badge", message: nil, details: nil))
          return
        }
        NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil
        result(nil)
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

  private func activateMainWindow() {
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
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
