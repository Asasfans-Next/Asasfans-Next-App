import Cocoa
import CoreText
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
      case "progress":
        if let args = call.arguments as? [String: Any], let sweep = Sweep(args) {
          self.panel?.paintProgress(sweep)
        }
      case "show":
        guard let args = call.arguments as? [String: Any],
              let line = args["line"] as? String,
              let rows = args["rows"] as? Int, rows == 1 || rows == 2,
              let color = args["color"] as? NSNumber,
              let size = args["size"] as? Int, (0...3).contains(size),
              let playing = args["playing"] as? Bool,
              let locked = args["locked"] as? Bool else {
          return result(FlutterError(code: "invalid_arguments", message: "Invalid lyrics", details: nil))
        }
        let next = args["next"] as? String
        let lyrics = FloatLyrics(line: line, next: next?.isEmpty == true ? nil : next,
                                 first: args["first"] as? Bool, rows: rows,
                                 color: FloatLyrics.argbColor(color.int64Value), size: size,
                                 playing: playing, locked: locked, sweep: Sweep(args))
        if self.panel == nil {
          self.panel = FloatLyricsPanel(channel: self.channel)
        }
        self.panel?.show(lyrics, on: mainWindow?.screen ?? NSScreen.main)
      case "resetPosition":
        self.panel?.resetPosition(on: mainWindow?.screen ?? NSScreen.main)
        UserDefaults.standard.removeObject(forKey: FloatLyricsPanel.positionKey)
      case "hide":
        self.panel?.hide()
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

private struct Sweep: Equatable {
  let from: Int
  let to: Int
  let fraction: CGFloat

  init?(_ args: [String: Any]) {
    guard let from = args["from"] as? Int, let to = args["to"] as? Int,
          let fraction = args["fraction"] as? Double else { return nil }
    self.from = from
    self.to = to
    self.fraction = CGFloat(fraction)
  }
}

private struct FloatLyrics: Equatable {
  var line: String
  var next: String?
  // true: line on top, next below; false: next on top, line below; nil: line centred.
  var first: Bool?
  var rows: Int
  var color: NSColor
  var size: Int
  var playing: Bool
  var locked: Bool
  var sweep: Sweep?

  var fontSize: CGFloat { CGFloat(24 + 6 * size) }
  var rowHeight: CGFloat { (fontSize * 1.4).rounded() }
  var rowsHeight: CGFloat { CGFloat(rows) * rowHeight + CGFloat(rows - 1) * LyricsView.rowGap }
  var height: CGFloat { LyricsView.barHeight + rowsHeight + LyricsView.bottomPadding }

  // 0xAARRGGBB; the codec may deliver it as a 32-bit or 64-bit integer.
  static func argbColor(_ value: Int64) -> NSColor {
    let argb = UInt32(truncatingIfNeeded: value)
    return NSColor(srgbRed: CGFloat((argb >> 16) & 0xFF) / 255,
                   green: CGFloat((argb >> 8) & 0xFF) / 255,
                   blue: CGFloat(argb & 0xFF) / 255,
                   alpha: CGFloat(argb >> 24) / 255)
  }
}

private final class FloatLyricsPanel: NSPanel, NSWindowDelegate {
  static let positionKey = "FloatLyricsTopLeft"
  private let lyrics = LyricsView(frame: .zero)
  private var pointerTimer: Timer?
  // Programmatic moves are not saved, so only a user drag sets the position.
  private var placing = false

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  init(channel: FlutterMethodChannel) {
    super.init(contentRect: NSRect(x: 0, y: 0, width: 800, height: 124),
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

  func show(_ state: FloatLyrics, on screen: NSScreen?) {
    place(height: state.height, on: screen)
    isMovable = !state.locked
    lyrics.update(state)
    if !isVisible { orderFrontRegardless() }
    if state.locked {
      startPolling()
      pollPointer()
    } else {
      stopPolling()
      ignoresMouseEvents = false
    }
    lyrics.updateHover()
  }

  func paintProgress(_ sweep: Sweep) { lyrics.paintProgress(sweep) }

  func hide() {
    stopPolling()
    orderOut(nil)
  }

  override func close() {
    stopPolling()
    super.close()
  }

  func resetPosition(on screen: NSScreen?) {
    guard isVisible, let area = (screen ?? self.screen)?.visibleFrame else { return }
    move(to: defaultFrame(height: frame.height, in: area))
    lyrics.updateHover()
  }

  // Keeps the top left still so the rows and the controls stay put when the
  // height changes, and the window inside a screen's visible area.
  private func place(height: CGFloat, on screen: NSScreen?) {
    if isVisible {
      let top = NSPoint(x: frame.minX, y: frame.maxY)
      // Mid-drag only the height changes; the next show brings it back on screen.
      if NSEvent.pressedMouseButtons & 1 != 0 {
        move(to: NSRect(x: top.x, y: top.y - height, width: frame.width, height: height))
        return
      }
      guard let area = (self.screen ?? screen)?.visibleFrame else { return }
      move(to: fit(top: top, height: height, in: area))
    } else if let saved = UserDefaults.standard.string(forKey: Self.positionKey).map(NSPointFromString),
              let target = NSScreen.screens.first(where: {
                $0.visibleFrame.contains(NSPoint(x: saved.x + Self.width(in: $0.visibleFrame) / 2,
                                                 y: saved.y - 20))
              }) {
      move(to: fit(top: saved, height: height, in: target.visibleFrame))
    } else if let area = screen?.visibleFrame {
      move(to: defaultFrame(height: height, in: area))
    }
  }

  private static func width(in area: NSRect) -> CGFloat { min(800, area.width - 32) }

  private func fit(top: NSPoint, height: CGFloat, in area: NSRect) -> NSRect {
    let width = Self.width(in: area)
    return NSRect(x: min(max(area.minX, top.x), area.maxX - width),
                  y: min(max(area.minY, top.y - height), area.maxY - height),
                  width: width, height: height)
  }

  // Centred horizontally, bottom edge 96 above the bottom of the visible area.
  private func defaultFrame(height: CGFloat, in area: NSRect) -> NSRect {
    let width = Self.width(in: area)
    return NSRect(x: (area.midX - width / 2).rounded(), y: area.minY + 96,
                  width: width, height: height)
  }

  private func move(to rect: NSRect) {
    guard rect != frame else { return }
    placing = true
    setFrame(rect, display: false)
    placing = false
  }

  func windowDidMove(_ notification: Notification) {
    guard !placing else { return }
    let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
    UserDefaults.standard.set(NSStringFromPoint(topLeft), forKey: Self.positionKey)
  }

  // While locked the window passes clicks through except over the unlock
  // button, which shows while the pointer is over the window.
  private func startPolling() {
    guard pointerTimer == nil else { return }
    let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in self?.pollPointer() }
    RunLoop.main.add(timer, forMode: .common)
    pointerTimer = timer
  }

  private func stopPolling() {
    pointerTimer?.invalidate()
    pointerTimer = nil
    lyrics.setUnlockVisible(false)
  }

  private func pollPointer() {
    let mouse = NSEvent.mouseLocation
    lyrics.setUnlockVisible(frame.contains(mouse))
    // Leave the state alone during a press so a click on the button completes.
    guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
    let ignore = !lyrics.unlockContains(mouse)
    if ignoresMouseEvents != ignore { ignoresMouseEvents = ignore }
  }
}

private final class LyricsButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class LyricsView: NSView {
  static let barHeight: CGFloat = 40
  static let rowGap: CGFloat = 4
  static let bottomPadding: CGFloat = 12
  private static let inset: CGFloat = 24

  private let controls = NSView(frame: NSRect(x: 0, y: 4, width: 290, height: 32))
  private let unlock = NSView(frame: NSRect(x: 0, y: 4, width: 32, height: 32))
  private var buttons = [String: NSButton]()
  private var state: FloatLyrics?
  private var hovered = false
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
    controls.isHidden = true
    addSubview(controls)
    for x in [106.0, 215.0] {
      let divider = NSView(frame: NSRect(x: x, y: 8, width: 1, height: 16))
      divider.wantsLayer = true
      divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.3).cgColor
      controls.addSubview(divider)
    }
    addButton("previous", "backward.end.fill", "上一首", NSRect(x: 6, y: 2, width: 28, height: 28), to: controls)
    addButton("toggle", "play.fill", "播放", NSRect(x: 38, y: 2, width: 28, height: 28), to: controls)
    addButton("next", "forward.end.fill", "下一首", NSRect(x: 70, y: 2, width: 28, height: 28), to: controls)
    addButton("smaller", "textformat.size.smaller", "缩小字号", NSRect(x: 115, y: 2, width: 28, height: 28), to: controls)
    addButton("larger", "textformat.size.larger", "放大字号", NSRect(x: 147, y: 2, width: 28, height: 28), to: controls)
    addButton("color", "paintpalette.fill", "歌词颜色", NSRect(x: 179, y: 2, width: 28, height: 28), to: controls)
    addButton("lock", "lock.fill", "锁定", NSRect(x: 224, y: 2, width: 28, height: 28), to: controls)
    addButton("close", "xmark", "关闭", NSRect(x: 256, y: 2, width: 28, height: 28), to: controls)
    unlock.wantsLayer = true
    unlock.layer?.cornerRadius = 16
    unlock.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.45).cgColor
    unlock.isHidden = true
    addSubview(unlock)
    addButton("unlock", "lock.open.fill", "解锁", unlock.bounds, to: unlock)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect,
                                                         .mouseEnteredAndExited],
                                   owner: self, userInfo: nil))
  }

  required init?(coder: NSCoder) { fatalError() }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    controls.setFrameOrigin(NSPoint(x: ((newSize.width - controls.frame.width) / 2).rounded(), y: 4))
    unlock.setFrameOrigin(NSPoint(x: ((newSize.width - unlock.frame.width) / 2).rounded(), y: 4))
  }

  private static func symbol(_ name: String, _ title: String) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: title)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
  }

  private func addButton(_ action: String, _ symbol: String, _ title: String, _ frame: NSRect,
                         to parent: NSView) {
    let button = LyricsButton(frame: frame)
    button.identifier = NSUserInterfaceItemIdentifier(action)
    button.isBordered = false
    button.imagePosition = .imageOnly
    button.image = Self.symbol(symbol, title)
    button.contentTintColor = .white
    button.toolTip = title
    button.setAccessibilityLabel(title)
    button.target = self
    button.action = #selector(pressed(_:))
    parent.addSubview(button)
    buttons[action] = button
  }

  @objc private func pressed(_ sender: NSButton) {
    if let action = sender.identifier?.rawValue { onAction?(action) }
  }

  private func setEnabled(_ action: String, _ enabled: Bool) {
    guard let button = buttons[action] else { return }
    button.isEnabled = enabled
    // A custom tint does not dim on its own.
    button.alphaValue = enabled ? 1 : 0.35
  }

  func paintProgress(_ sweep: Sweep) {
    state?.sweep = sweep
    needsDisplay = true
  }

  func update(_ state: FloatLyrics) {
    setEnabled("smaller", state.size > 0)
    setEnabled("larger", state.size < 3)
    let title = state.playing ? "暂停" : "播放"
    if let toggle = buttons["toggle"], toggle.toolTip != title {
      toggle.image = Self.symbol(state.playing ? "pause.fill" : "play.fill", title)
      toggle.toolTip = title
      toggle.setAccessibilityLabel(title)
    }
    if state != self.state {
      self.state = state
      needsDisplay = true
    }
  }

  func setUnlockVisible(_ visible: Bool) {
    if unlock.isHidden == visible { unlock.isHidden = !visible }
  }

  func unlockContains(_ screenPoint: NSPoint) -> Bool {
    guard let window, !unlock.isHidden else { return false }
    return window.convertToScreen(convert(unlock.frame, to: nil)).contains(screenPoint)
  }

  // Locked state is read from the lyrics, not ignoresMouseEvents, which the
  // unlock poll toggles.
  func updateHover() {
    guard let window else { return }
    setHovered(state?.locked == false &&
               bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)))
  }

  private func setHovered(_ value: Bool) {
    controls.isHidden = !value
    guard hovered != value else { return }
    hovered = value
    needsDisplay = true
  }

  override func mouseEntered(with event: NSEvent) { updateHover() }
  override func mouseExited(with event: NSEvent) { setHovered(false) }

  override func draw(_ dirtyRect: NSRect) {
    guard let state, let context = NSGraphicsContext.current?.cgContext else { return }
    if !state.locked {
      // Nearly clear when idle: fully transparent pixels would pass the pointer
      // through, and hover and drag would only work on the glyphs.
      NSColor(calibratedRed: 0.09, green: 0.08, blue: 0.11, alpha: hovered ? 0.68 : 1 / 255).setFill()
      NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16).fill()
    }
    let font = NSFont.boldSystemFont(ofSize: state.fontSize)
    let other = NSColor.white.withAlphaComponent(0.82)
    if state.rows == 2, let first = state.first {
      let rowTop = { (row: Int) in Self.barHeight + CGFloat(row) * (state.rowHeight + Self.rowGap) }
      drawText(state.line, color: state.color, sweep: state.sweep, font: font, alignment: first ? .left : .right,
               top: rowTop(first ? 0 : 1), height: state.rowHeight, in: context)
      if let next = state.next {
        drawText(next, color: other, font: font, alignment: first ? .right : .left,
                 top: rowTop(first ? 1 : 0), height: state.rowHeight, in: context)
      }
    } else {
      drawText(state.line, color: state.color, sweep: state.sweep, font: font, alignment: .center,
               top: Self.barHeight, height: state.rowsHeight, in: context)
    }
  }

  // Outline pass first, then the fill on top, so the fill keeps its glyph shape.
  private func drawText(_ text: String, color: NSColor, sweep: Sweep? = nil, font: NSFont, alignment: NSTextAlignment,
                        top: CGFloat, height: CGFloat, in context: CGContext) {
    let maxWidth = bounds.width - 2 * Self.inset
    guard !text.isEmpty, maxWidth > 0 else { return }
    // Opaque inside the layer and 70% when the layer is composited, so the
    // strokes of neighbouring glyphs do not darken where they overlap.
    let outline = NSColor.black.cgColor
    // The fill covers the inner half of the stroke, so the visible outline is
    // half the stroke width. Core Text takes the width as a percentage of the size.
    let visible = max(1.5, font.pointSize * 0.075)
    let stroke = Self.line(text, width: sweep == nil ? maxWidth : nil, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorAttributeName as String): outline,
      NSAttributedString.Key(kCTStrokeColorAttributeName as String): outline,
      NSAttributedString.Key(kCTStrokeWidthAttributeName as String): 2 * visible / font.pointSize * 100,
    ])
    let fill = Self.line(text, width: sweep == nil ? maxWidth : nil, attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
    ])
    let width = CGFloat(CTLineGetTypographicBounds(fill, nil, nil, nil))
    let edge = sweep.map { value -> CGFloat in
      let count = text.utf16.count
      if value.from >= count { return width }
      let a = CTLineGetOffsetForStringIndex(fill, value.from, nil)
      let b = value.to >= count ? width : CTLineGetOffsetForStringIndex(fill, value.to, nil)
      return a + (b - a) * value.fraction
    }
    let x: CGFloat
    if let edge, width > maxWidth {
      x = Self.inset - min(width - maxWidth, max(0, edge - maxWidth * 0.55))
    } else {
      switch alignment {
      case .left: x = Self.inset
      case .right: x = bounds.width - Self.inset - width
      default: x = ((bounds.width - width) / 2).rounded()
      }
    }
    // Font metrics rather than the line's, so the baseline does not shift with the script.
    let baseline = (top + (height - font.ascender + font.descender) / 2 + font.ascender).rounded()
    context.saveGState()
    context.clip(to: CGRect(x: Self.inset - visible, y: top, width: maxWidth + visible * 2, height: height))
    // The view is flipped; flip the glyphs back upright.
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.setLineJoin(.round)
    context.setShadow(offset: CGSize(width: 0, height: -1), blur: 3,
                      color: NSColor.black.withAlphaComponent(0.4).cgColor)
    context.setAlpha(0.7)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.textPosition = CGPoint(x: x, y: baseline)
    CTLineDraw(stroke, context)
    context.endTransparencyLayer()
    context.setAlpha(1)
    context.setShadow(offset: .zero, blur: 0, color: nil)
    if let edge {
      context.setFillColor((color.redComponent == 1 && color.greenComponent == 1 && color.blueComponent == 1 ? NSColor.lightGray : NSColor.white).cgColor)
      context.textPosition = CGPoint(x: x, y: baseline)
      CTLineDraw(fill, context)
      context.clip(to: CGRect(x: x, y: top, width: max(0, edge), height: height))
    }
    context.setFillColor(color.cgColor)
    context.textPosition = CGPoint(x: x, y: baseline)
    CTLineDraw(fill, context)
    context.restoreGState()
    context.textMatrix = .identity
  }

  private static func line(_ text: String, width: CGFloat?,
                           attributes: [NSAttributedString.Key: Any]) -> CTLine {
    let line = CTLineCreateWithAttributedString(
      NSAttributedString(string: text, attributes: attributes) as CFAttributedString)
    guard let width else { return line }
    let ellipsis = CTLineCreateWithAttributedString(
      NSAttributedString(string: "\u{2026}", attributes: attributes) as CFAttributedString)
    return CTLineCreateTruncatedLine(line, Double(width), .end, ellipsis) ?? line
  }
}
