import Cocoa
import FlutterMacOS
import ImageIO

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  private var desktopMenuChannel: FlutterMethodChannel?
  private var desktopAttachmentsChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    desktopMenuChannel = FlutterMethodChannel(
      name: "ru.komet.app/desktop_menu",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    desktopAttachmentsChannel = FlutterMethodChannel(
      name: "ru.komet.app/desktop_attachments",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    desktopAttachmentsChannel?.setMethodCallHandler { call, result in
      guard call.method == "readClipboardImage" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Self.clipboardImage(from: .general))
    }

    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.setFrameAutosaveName("MainWindow")
    RegisterGeneratedPlugins(registry: flutterViewController)
    let spellCheckChannel = FlutterMethodChannel(
      name: "ru.komet.app/composer_spellcheck",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    spellCheckChannel.setMethodCallHandler { call, result in
      guard call.method == "SpellCheck.initiateSpellCheck" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String], arguments.count == 2 else {
        result(FlutterError(code: "invalid_arguments", message: nil, details: nil))
        return
      }
      result(Self.spellingSuggestions(for: arguments[1], languageTag: arguments[0]))
    }

    super.awakeFromNib()
    registerForDraggedTypes([.fileURL])
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard sender.draggingSourceOperationMask.contains(.copy),
          let view = contentView,
          view.bounds.contains(view.convert(sender.draggingLocation, from: nil)) else {
      return []
    }
    return .copy
  }

  func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingEntered(sender)
  }

  func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
    draggingEntered(sender).contains(.copy)
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let view = contentView,
          let channel = desktopAttachmentsChannel,
          let urls = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
          ) as? [URL], !urls.isEmpty else {
      return false
    }
    let point = view.convert(sender.draggingLocation, from: nil)
    guard view.bounds.contains(point) else { return false }
    channel.invokeMethod("dropFiles", arguments: [
      "x": point.x - view.bounds.minX,
      "y": view.isFlipped ? point.y - view.bounds.minY : view.bounds.maxY - point.y,
      "paths": urls.map(\.path),
    ])
    return true
  }

  private static func clipboardImage(from pasteboard: NSPasteboard) -> Any? {
    if let text = pasteboard.string(forType: .string), !text.isEmpty {
      return nil
    }
    guard let type = pasteboard.availableType(from: [.png, .tiff]),
          let data = pasteboard.data(forType: type) else { return nil }

    let limit = 24 * 1024 * 1024
    let tooLarge = FlutterError(code: "image_too_large", message: nil, details: nil)
    let unreadable = FlutterError(code: "image_unreadable", message: nil, details: nil)
    guard data.count <= limit else { return tooLarge }
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
          let width = properties[kCGImagePropertyPixelWidth as String] as? Double,
          let height = properties[kCGImagePropertyPixelHeight as String] as? Double else {
      return unreadable
    }
    guard width > 0, height > 0, width * height <= 24_000_000 else { return tooLarge }
    if type == .png { return FlutterStandardTypedData(bytes: data) }

    let png = NSMutableData()
    guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let output = CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil) else {
      return unreadable
    }
    CGImageDestinationAddImage(output, image, nil)
    guard CGImageDestinationFinalize(output) else { return unreadable }
    guard png.length <= limit else { return tooLarge }
    return FlutterStandardTypedData(bytes: png as Data)
  }

  @IBAction func openPreferences(_ sender: Any?) {
    desktopMenuChannel?.invokeMethod("openSettings", arguments: nil)
  }

  @IBAction func zoomIn(_ sender: Any?) {
    desktopMenuChannel?.invokeMethod("zoomIn", arguments: nil)
  }

  @IBAction func zoomOut(_ sender: Any?) {
    desktopMenuChannel?.invokeMethod("zoomOut", arguments: nil)
  }

  @IBAction func resetZoom(_ sender: Any?) {
    desktopMenuChannel?.invokeMethod("resetZoom", arguments: nil)
  }

  private static func spellingSuggestions(for text: String, languageTag: String) -> [[String: Any]] {
    let checker = NSSpellChecker.shared
    let locale = Locale(identifier: languageTag)
    let languageCode = languageTag.split(separator: "-").first.map(String.init)
    let languages = checker.availableLanguages
    let language = [locale.identifier, languageCode]
      .compactMap { $0 }
      .first { languages.contains($0) }
    let length = text.utf16.count
    var offset = 0
    var suggestions: [[String: Any]] = []
    while offset < length {
      let range = checker.checkSpelling(
        of: text,
        startingAt: offset,
        language: language,
        wrap: false,
        inSpellDocumentWithTag: 0,
        wordCount: nil
      )
      guard range.location != NSNotFound, range.length > 0 else { break }
      offset = NSMaxRange(range)
      let replacements = checker.guesses(
        forWordRange: range,
        in: text,
        language: language,
        inSpellDocumentWithTag: 0
      ) ?? []
      suggestions.append([
        "startIndex": range.location,
        "endIndex": offset,
        "suggestions": replacements
      ])
    }
    return suggestions
  }
}
