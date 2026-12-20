import Cocoa
import FlutterMacOS
import ApplicationServices
import CoreGraphics

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  private var dropChannel: FlutterMethodChannel?

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    return .copy
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] else { return false }
    let paths = urls.map { $0.path }
    dropChannel?.invokeMethod("filesDropped", arguments: paths)
    return true
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.title = "鲸联"
    self.setContentSize(NSSize(width: 960, height: 600))
    self.contentMinSize = NSSize(width: 900, height: 520)
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    dropChannel = FlutterMethodChannel(name: "whalelink/drop", binaryMessenger: flutterViewController.engine.binaryMessenger)
    self.registerForDraggedTypes([.fileURL])
    // 由 AppDelegate 作为窗口代理拦截关闭事件，实现后台常驻。
    self.delegate = NSApplication.shared.delegate as? NSWindowDelegate

    let permissionsChannel = FlutterMethodChannel(
      name: "whalelink/permissions",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    let windowChannel = FlutterMethodChannel(
      name: "whalelink/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    windowChannel.setMethodCallHandler { [weak self] call, result in
      if call.method == "restoreWindowed" {
        guard let window = self else { result(nil); return }
        if window.styleMask.contains(.fullScreen) {
          window.toggleFullScreen(nil)
        }
        if window.isZoomed {
          window.zoom(nil)
        }
        window.setContentSize(NSSize(width: 960, height: 600))
        window.center()
        result(nil)
      } else if call.method == "minimizeWindow" {
        self?.miniaturize(nil)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    permissionsChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "status":
        result([
          "screenRecording": CGPreflightScreenCaptureAccess(),
          "accessibility": AXIsProcessTrusted()
        ])
      case "requestScreenRecording":
        result(CGRequestScreenCaptureAccess())
      case "requestAccessibility":
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        result(AXIsProcessTrustedWithOptions(options))
      case "openScreenRecordingSettings":
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
          NSWorkspace.shared.open(url)
        }
        result(nil)
      case "openAccessibilitySettings":
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
          NSWorkspace.shared.open(url)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
