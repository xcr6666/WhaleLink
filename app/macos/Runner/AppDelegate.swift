import Cocoa
import FlutterMacOS
import ApplicationServices
import CoreGraphics

@main
class AppDelegate: FlutterAppDelegate, NSWindowDelegate {
  private var statusItem: NSStatusItem?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    // 首次启动主动申请被控所需权限：屏幕录制（采集画面）与辅助功能（键鼠注入）。
    _ = CGRequestScreenCaptureAccess()
    let axOptions = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(axOptions)
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let button = item.button {
      button.image = NSImage(named: NSImage.applicationIconName)
      button.image?.size = NSSize(width: 18, height: 18)
      button.toolTip = "鲸联 WhaleLink 后台运行中"
    }
    let menu = NSMenu()
    let showItem = NSMenuItem(title: "显示鲸联", action: #selector(showMainWindow), keyEquivalent: "")
    showItem.target = self
    menu.addItem(showItem)
    menu.addItem(.separator())
    let quitItem = NSMenuItem(title: "退出鲸联", action: #selector(quitApp), keyEquivalent: "q")
    quitItem.target = self
    menu.addItem(quitItem)
    item.menu = menu
    statusItem = item
  }

  @objc private func showMainWindow() {
    if let window = NSApp.windows.first(where: { $0.title == "鲸联" }) ?? NSApp.windows.first(where: { $0.contentViewController != nil }) {
      window.makeKeyAndOrderFront(nil)
    }
    NSApp.activate(ignoringOtherApps: true)
  }

  @objc private func quitApp() {
    NSApp.terminate(nil)
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    // 点红叉只隐藏窗口，应用继续在菜单栏后台常驻，远程被控服务不断开。
    sender.orderOut(nil)
    return false
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      showMainWindow()
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
