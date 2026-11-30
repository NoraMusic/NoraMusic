import Flutter
import UIKit

final class NoraChromeFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    NoraChromeView(
      frame: frame, initial: args as? [String: Any] ?? [:],
      channel: FlutterMethodChannel(name: "noramusic/ios_chrome/\(viewId)", binaryMessenger: messenger))
  }
}

private final class NoraChromeView: NSObject, FlutterPlatformView {
  private let background: NoraChromeMaterial
  private let channel: FlutterMethodChannel
  private let showsTabs: Bool
  private let first = UIButton(type: .system)
  private let second = UIButton(type: .system)
  private let next = UIButton(type: .system)
  private var surface: UIColor?

  init(frame: CGRect, initial: [String: Any], channel: FlutterMethodChannel) {
    background = NoraChromeMaterial(frame: frame)
    showsTabs = initial["mode"] as? String == "tabs"
    self.channel = channel
    super.init()

    background.layer.cornerCurve = .continuous
    background.clipsToBounds = true
    let controls = UIStackView(arrangedSubviews: showsTabs ? [first, second] : [first, second, next])
    controls.alignment = .fill
    controls.distribution = showsTabs ? .fillEqually : .fill
    controls.spacing = 2
    controls.translatesAutoresizingMaskIntoConstraints = false
    background.contentView.addSubview(controls)
    NSLayoutConstraint.activate([
      controls.leadingAnchor.constraint(equalTo: background.contentView.leadingAnchor, constant: 6),
      controls.trailingAnchor.constraint(equalTo: background.contentView.trailingAnchor, constant: -6),
      controls.topAnchor.constraint(equalTo: background.contentView.topAnchor, constant: 3),
      controls.bottomAnchor.constraint(equalTo: background.contentView.bottomAnchor, constant: -3),
    ])

    if showsTabs {
      first.addAction(action("discover"), for: .touchUpInside)
      second.addAction(action("profile"), for: .touchUpInside)
    } else {
      first.contentHorizontalAlignment = .leading
      first.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      first.addAction(action("player"), for: .touchUpInside)
      second.addAction(action("toggle"), for: .touchUpInside)
      next.addAction(action("next"), for: .touchUpInside)
      second.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
      next.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    }
    update(initial)
    updateMaterial()
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let data = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(data)
      result(nil)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateMaterial),
      name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
  }

  func view() -> UIView { background }

  private func action(_ id: String) -> UIAction {
    UIAction { [weak self] _ in self?.channel.invokeMethod("action", arguments: id) }
  }

  private func update(_ data: [String: Any]) {
    background.overrideUserInterfaceStyle = data["dark"] as? Bool == true ? .dark : .light
    if let color = data["surface"] as? NSNumber {
      let rgb = color.uint32Value
      surface = UIColor(
        red: CGFloat((rgb >> 16) & 255) / 255,
        green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    if let radius = data["radius"] as? NSNumber {
      background.maximumRadius = CGFloat(radius.doubleValue)
    }
    if UIAccessibility.isReduceTransparencyEnabled {
      background.backgroundColor = surface ?? .secondarySystemBackground
    }
    if showsTabs {
      let selected = data["selected"] as? Int ?? 0
      let showIcons = data["showIcons"] as? Bool ?? true
      tab(first, title: "发现", icon: showIcons ? "safari" : nil, selected: selected == 0)
      tab(second, title: "我的", icon: showIcons ? "person.crop.circle" : nil, selected: selected == 1)
    } else {
      let title = data["title"] as? String ?? ""
      let artist = data["artist"] as? String ?? ""
      var song = UIButton.Configuration.plain()
      song.title = title
      song.subtitle = artist.isEmpty ? nil : artist
      song.titleLineBreakMode = .byTruncatingTail
      song.subtitleLineBreakMode = .byTruncatingTail
      song.image = UIImage(systemName: "music.note")
      song.imagePadding = 8
      song.baseForegroundColor = .label
      first.configuration = song
      first.accessibilityLabel = artist.isEmpty ? title : "\(title)，\(artist)"
      first.accessibilityHint = "打开播放器"

      let loading = data["loading"] as? Bool == true
      let playing = data["playing"] as? Bool == true
      icon(second, name: playing ? "pause.fill" : "play.fill", label: playing ? "暂停" : "播放",
        loading: loading)
      icon(next, name: "forward.end.fill", label: "下一首")
      next.isEnabled = data["hasNext"] as? Bool ?? false
    }
  }

  @objc private func updateMaterial() {
    if UIAccessibility.isReduceTransparencyEnabled {
      background.effect = nil
      background.backgroundColor = surface ?? .secondarySystemBackground
    } else {
      background.backgroundColor = .clear
      if #available(iOS 26.0, *) {
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = true
        background.effect = glass
      } else {
        background.effect = UIBlurEffect(style: .systemMaterial)
      }
    }
  }

  private func tab(_ button: UIButton, title: String, icon: String?, selected: Bool) {
    var config: UIButton.Configuration = selected ? .tinted() : .plain()
    config.baseBackgroundColor = .secondarySystemFill
    config.baseForegroundColor = selected ? .label : .secondaryLabel
    config.cornerStyle = .capsule
    if let icon { config.image = UIImage(systemName: icon) }
    config.imagePadding = 5
    config.title = title
    config.titleLineBreakMode = .byTruncatingTail
    button.configuration = config
    button.accessibilityTraits = selected ? [.button, .selected] : .button
  }

  private func icon(_ button: UIButton, name: String, label: String, loading: Bool = false) {
    var config = UIButton.Configuration.plain()
    config.image = UIImage(systemName: name)
    config.baseForegroundColor = .label
    config.contentInsets = .zero
    config.showsActivityIndicator = loading
    button.configuration = config
    button.accessibilityLabel = loading ? "正在加载，点按暂停" : label
  }

  deinit { channel.setMethodCallHandler(nil) }
}

private final class NoraChromeMaterial: UIVisualEffectView {
  var maximumRadius: CGFloat = 0 {
    didSet { setNeedsLayout() }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    // Flutter's pill token can exceed the dimensions of the UIKit layer.
    layer.cornerRadius = min(maximumRadius, min(bounds.width, bounds.height) / 2)
  }
}
