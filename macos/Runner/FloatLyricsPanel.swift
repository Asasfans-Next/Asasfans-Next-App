import Cocoa
import FlutterMacOS

final class FloatLyricsBridge {
  private let channel: FlutterMethodChannel
  private var panel: FloatLyricsPanel?

  init(messenger: FlutterBinaryMessenger, mainWindow: NSWindow) {
    channel = FlutterMethodChannel(name: "asasfans.next/float_lyrics", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self, weak mainWindow] call, result in
      guard let self else { return result(FlutterMethodNotImplemented) }
      switch call.method {
      case "available", "permitted":
        return result(true)
      case "requestPermission":
        break
      case "show":
        guard let args = call.arguments as? [String: Any],
              let line = args["line"] as? String, let size = args["size"] as? Int,
              let opacity = args["opacity"] as? Double, let playing = args["playing"] as? Bool,
              let locked = args["locked"] as? Bool else {
          return result(FlutterError(code: "invalid_arguments", message: "Invalid lyrics", details: nil))
        }
        if self.panel == nil {
          self.panel = FloatLyricsPanel(channel: self.channel)
        }
        self.panel?.show(line: line, next: args["next"] as? String, size: size,
                         opacity: opacity, playing: playing, locked: locked,
                         on: mainWindow?.screen ?? NSScreen.main)
      case "hide":
        self.panel?.orderOut(nil)
      default:
        return result(FlutterMethodNotImplemented)
      }
      result(nil)
    }
  }

  func dispose() {
    channel.setMethodCallHandler(nil)
    panel?.close()
    panel = nil
  }
}

private final class FloatLyricsPanel: NSPanel, NSWindowDelegate {
  private let positionKey = "FloatLyricsTopLeft"
  private let lyrics = LyricsView(frame: .zero)

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  init(channel: FlutterMethodChannel) {
    super.init(contentRect: NSRect(x: 0, y: 0, width: 760, height: 108),
               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isReleasedWhenClosed = false
    isFloatingPanel = true
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    hidesOnDeactivate = false
    isExcludedFromWindowsMenu = true
    isMovableByWindowBackground = true
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    contentView = lyrics
    lyrics.onAction = { channel.invokeMethod("action", arguments: $0) }
    delegate = self
  }

  func show(line: String, next: String?, size: Int, opacity: Double, playing: Bool,
            locked: Bool, on screen: NSScreen?) {
    let fontSize = CGFloat(24 + 6 * size)
    let next = next?.isEmpty == true ? nil : next
    place(height: 108 + (next == nil ? 0 : fontSize), on: screen)
    ignoresMouseEvents = locked
    lyrics.update(line: line, next: next, size: fontSize, opacity: opacity, playing: playing)
    if !isVisible { orderFrontRegardless() }
    lyrics.updateHover()
  }

  // Keeps the top left still so the first line and the controls stay put when
  // the next line appears, and the window inside a screen's visible area.
  private func place(height: CGFloat, on screen: NSScreen?) {
    let area: NSRect
    let top: NSPoint
    if isVisible {
      top = NSPoint(x: frame.minX, y: frame.maxY)
      // Mid-drag only the height changes; the next show brings it back on screen.
      if NSEvent.pressedMouseButtons & 1 != 0 {
        let rect = NSRect(x: top.x, y: top.y - height, width: frame.width, height: height)
        if rect != frame { setFrame(rect, display: false) }
        return
      }
      guard let visible = (self.screen ?? screen)?.visibleFrame else { return }
      area = visible
    } else if let saved = UserDefaults.standard.string(forKey: positionKey).map(NSPointFromString),
              let target = NSScreen.screens.first(where: {
                $0.visibleFrame.contains(NSPoint(x: saved.x + 380, y: saved.y - 16))
              }) {
      area = target.visibleFrame
      top = saved
    } else if let visible = screen?.visibleFrame {
      area = visible
      top = NSPoint(x: area.midX - 380, y: area.minY + 96 + height)
    } else {
      return
    }
    let width = min(760, area.width)
    let rect = NSRect(x: min(max(area.minX, top.x), area.maxX - width),
                      y: min(max(area.minY, top.y - height), area.maxY - height),
                      width: width, height: height)
    if rect != frame { setFrame(rect, display: false) }
  }

  func windowDidMove(_ notification: Notification) {
    let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
    UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: positionKey)
  }
}

private final class LyricsButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class LyricsView: NSView {
  private let current = NSTextField(labelWithString: "")
  private let upcoming = NSTextField(labelWithString: "")
  private let controls = NSView(frame: NSRect(x: 0, y: 6, width: 264, height: 32))
  private var buttons = [String: NSButton]()
  var onAction: ((String) -> Void)?

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  // The text and gaps between controls are drag surfaces too.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit is NSButton ? hit : self
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.cornerRadius = 16
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.8)
    shadow.shadowBlurRadius = 4
    shadow.shadowOffset = NSSize(width: 0, height: -1)
    for label in [current, upcoming] {
      label.alignment = .center
      label.lineBreakMode = .byTruncatingTail
      label.maximumNumberOfLines = 1
      label.textColor = .white.withAlphaComponent(label === current ? 1 : 0.68)
      label.shadow = shadow
      addSubview(label)
    }
    controls.wantsLayer = true
    controls.layer?.cornerRadius = 16
    controls.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.38).cgColor
    controls.isHidden = true
    addSubview(controls)
    for x in [107.0, 188.0] {
      let divider = NSView(frame: NSRect(x: x, y: 8, width: 1, height: 16))
      divider.wantsLayer = true
      divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.3).cgColor
      controls.addSubview(divider)
    }
    addButton("previous", "backward.end.fill", "上一首", x: 5)
    addButton("toggle", "play.fill", "播放", x: 37)
    addButton("next", "forward.end.fill", "下一首", x: 69)
    addButton("smaller", "textformat.size.smaller", "缩小字号", x: 118)
    addButton("larger", "textformat.size.larger", "放大字号", x: 150)
    addButton("lock", "lock.fill", "锁定", x: 199)
    addButton("close", "xmark", "关闭", x: 231)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect,
                                                         .mouseEnteredAndExited],
                                   owner: self, userInfo: nil))
  }

  required init?(coder: NSCoder) { fatalError() }

  private func addButton(_ action: String, _ symbol: String, _ title: String, x: CGFloat) {
    let button = LyricsButton(frame: NSRect(x: x, y: 2, width: 28, height: 28))
    button.identifier = NSUserInterfaceItemIdentifier(action)
    button.isBordered = false
    button.imagePosition = .imageOnly
    button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
    button.contentTintColor = .white
    button.toolTip = title
    button.target = self
    button.action = #selector(pressed(_:))
    controls.addSubview(button)
    buttons[action] = button
  }

  @objc private func pressed(_ sender: NSButton) {
    if let action = sender.identifier?.rawValue { onAction?(action) }
  }

  func update(line: String, next: String?, size: CGFloat, opacity: Double, playing: Bool) {
    let alpha = window?.ignoresMouseEvents == true ? opacity : max(1 / 255, opacity)
    layer?.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: alpha).cgColor
    controls.frame.origin.x = bounds.midX - controls.frame.width / 2
    buttons["smaller"]?.isEnabled = size > 24
    buttons["larger"]?.isEnabled = size < 42
    let title = playing ? "暂停" : "播放"
    if let toggle = buttons["toggle"], toggle.toolTip != title {
      toggle.image = NSImage(systemSymbolName: playing ? "pause.fill" : "play.fill",
                             accessibilityDescription: title)
      toggle.toolTip = title
    }
    if current.font?.pointSize != size {
      current.font = .boldSystemFont(ofSize: size)
      upcoming.font = .systemFont(ofSize: size * 2 / 3, weight: .medium)
    }
    current.stringValue = line
    position(current, center: 68)
    upcoming.isHidden = next == nil
    if let next {
      upcoming.stringValue = next
      position(upcoming, center: 68 + size * 1.25)
    }
  }

  private func position(_ label: NSTextField, center: CGFloat) {
    let height = label.intrinsicContentSize.height
    label.frame = NSRect(x: 18, y: center - height / 2, width: bounds.width - 36, height: height)
  }

  func updateHover() {
    guard let window else { return }
    controls.isHidden = window.ignoresMouseEvents ||
      !bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
  }

  override func mouseEntered(with event: NSEvent) { updateHover() }
  override func mouseExited(with event: NSEvent) { controls.isHidden = true }
}
