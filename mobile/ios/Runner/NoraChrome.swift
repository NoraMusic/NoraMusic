import Flutter
import QuartzCore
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
  private static let controlsInset: CGFloat = 6
  private struct Artwork: Equatable {
    let bytes: Data?
    let side: CGFloat
    let dark: Bool
  }

  private let background: NoraChromeMaterial
  private let channel: FlutterMethodChannel
  private let showsTabs: Bool
  private let first = UIButton(type: .system)
  private let second = UIButton(type: .system)
  private let next = UIButton(type: .system)
  private let cover = NoraChromeArtworkView()
  private var coverLeading: NSLayoutConstraint?
  private var coverWidth: NSLayoutConstraint?
  private var surface: UIColor?
  private var frostedGlass = true
  private var currentArtwork: Artwork?
  private var songIcon: UIImage?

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
      controls.leadingAnchor.constraint(equalTo: background.contentView.leadingAnchor, constant: Self.controlsInset),
      controls.trailingAnchor.constraint(equalTo: background.contentView.trailingAnchor, constant: -Self.controlsInset),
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
      // Give the track button the remaining width and keep the transport controls together.
      second.widthAnchor.constraint(equalToConstant: 44).isActive = true
      next.widthAnchor.constraint(equalTo: second.widthAnchor).isActive = true

      first.addSubview(cover)
      cover.translatesAutoresizingMaskIntoConstraints = false
      let leading = cover.leadingAnchor.constraint(equalTo: first.leadingAnchor)
      let width = cover.widthAnchor.constraint(equalToConstant: 0)
      NSLayoutConstraint.activate([
        leading, width,
        cover.centerYAnchor.constraint(equalTo: first.centerYAnchor),
        cover.heightAnchor.constraint(equalTo: cover.widthAnchor),
      ])
      coverLeading = leading
      coverWidth = width
    }
    update(initial)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let data = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "update": self?.update(data)
      case "playback": self?.updatePlayback(data)
      default:
        result(FlutterMethodNotImplemented)
        return
      }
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
    if let color = tokenColor(data["surface"]) { surface = color }
    if let radius = data["radius"] as? NSNumber {
      background.maximumRadius = CGFloat(radius.doubleValue)
    }
    frostedGlass = data["frostedGlass"] as? Bool ?? true
    updateMaterial()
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
      let leading = CGFloat((data["coverLeading"] as? NSNumber)?.doubleValue ?? 8)
      let side = CGFloat((data["coverSize"] as? NSNumber)?.doubleValue ?? 40)
      let lineWidth = CGFloat((data["ringWidth"] as? NSNumber)?.doubleValue ?? 2)
      let gap = CGFloat((data["coverGap"] as? NSNumber)?.doubleValue ?? 8)
      let outerSide = side + lineWidth
      let inset = max(0, leading - Self.controlsInset)
      coverLeading?.constant = inset
      coverWidth?.constant = outerSide
      cover.image = artworkImage(data)
      cover.configure(
        lineWidth: lineWidth,
        accent: tokenColor(data["ringColor"]) ?? first.tintColor,
        track: tokenColor(data["ringTrack"]) ?? .tertiarySystemFill,
        spinPeriod: ((data["spinPeriodMs"] as? NSNumber)?.doubleValue ?? 24_000) / 1000)
      song.contentInsets.leading = inset + outerSide + gap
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

  private func updatePlayback(_ data: [String: Any]) {
    guard !showsTabs else { return }
    let percentage = cover.updatePlayback(data)
    first.accessibilityValue = percentage.map { "\($0)%" }
  }

  private func tokenColor(_ value: Any?) -> UIColor? {
    guard let color = value as? NSNumber else { return nil }
    let argb = color.uint32Value
    return UIColor(
      red: CGFloat((argb >> 16) & 255) / 255,
      green: CGFloat((argb >> 8) & 255) / 255,
      blue: CGFloat(argb & 255) / 255,
      alpha: CGFloat(argb >> 24) / 255)
  }

  private func artworkImage(_ data: [String: Any]) -> UIImage? {
    guard let side = data["coverSize"] as? NSNumber, side.doubleValue > 0 else {
      return UIImage(systemName: "music.note")
    }
    let artwork = Artwork(
      bytes: (data["artwork"] as? FlutterStandardTypedData)?.data,
      side: CGFloat(side.doubleValue),
      dark: data["dark"] as? Bool == true)
    if currentArtwork == artwork { return songIcon }
    currentArtwork = artwork
    if let bytes = artwork.bytes, let image = UIImage(data: bytes) {
      songIcon = image
      return image
    }
    let size = CGSize(width: artwork.side, height: artwork.side)
    let bounds = CGRect(origin: .zero, size: size)
    let traits = UITraitCollection(userInterfaceStyle: artwork.dark ? .dark : .light)
    songIcon = UIGraphicsImageRenderer(size: size).image { _ in
      UIColor.tertiarySystemFill.resolvedColor(with: traits).setFill()
      UIRectFill(bounds)
      let symbol = UIImage(systemName: "music.note", withConfiguration:
        UIImage.SymbolConfiguration(pointSize: artwork.side * 0.42))?
        .withTintColor(.secondaryLabel.resolvedColor(with: traits), renderingMode: .alwaysOriginal)
      if let symbol {
        symbol.draw(at: CGPoint(x: (artwork.side - symbol.size.width) / 2,
          y: (artwork.side - symbol.size.height) / 2))
      }
    }.withRenderingMode(.alwaysOriginal)
    return songIcon
  }

  @objc private func updateMaterial() {
    guard frostedGlass && !UIAccessibility.isReduceTransparencyEnabled else {
      if background.effect != nil { background.effect = nil }
      background.backgroundColor = surface?.withAlphaComponent(1) ?? .secondarySystemBackground
      return
    }
    guard background.effect == nil else { return }
    background.backgroundColor = .clear
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = true
      background.effect = glass
    } else {
      background.effect = UIBlurEffect(style: .systemMaterial)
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

private final class NoraChromeArtworkView: UIView {
  private struct Playback {
    let trackId: String?
    let position: Double
    let duration: Double
    let rate: Double
    let moving: Bool

    init(_ data: [String: Any]) {
      trackId = data["trackId"] as? String
      position = (data["positionMs"] as? NSNumber)?.doubleValue ?? 0
      duration = (data["durationMs"] as? NSNumber)?.doubleValue ?? 0
      rate = (data["rate"] as? NSNumber)?.doubleValue ?? 1
      moving = data["moving"] as? Bool == true
    }
  }

  private let imageView = UIImageView()
  private let trackRing = CAShapeLayer()
  private let progressRing = CAShapeLayer()
  private var lineWidth: CGFloat = 0
  private var spinPeriod: TimeInterval = 24
  private var activeSpinPeriod: TimeInterval?
  private var playback: Playback?

  var image: UIImage? {
    get { imageView.image }
    set { imageView.image = newValue }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    imageView.contentMode = .scaleAspectFill
    imageView.clipsToBounds = true
    addSubview(imageView)
    for ring in [trackRing, progressRing] {
      ring.fillColor = nil
      ring.lineCap = .round
      layer.addSublayer(ring)
    }
    progressRing.strokeEnd = 0
    NotificationCenter.default.addObserver(
      self, selector: #selector(motionChanged),
      name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(stopPlaybackAnimations),
      name: UIApplication.willResignActiveNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(refreshPlaybackAnimations),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  required init?(coder: NSCoder) { return nil }

  func configure(lineWidth: CGFloat, accent: UIColor, track: UIColor, spinPeriod: TimeInterval) {
    self.spinPeriod = spinPeriod
    if self.lineWidth != lineWidth {
      self.lineWidth = lineWidth
      setNeedsLayout()
    }
    trackRing.strokeColor = track.cgColor
    progressRing.strokeColor = accent.cgColor
    updateRotation()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let side = min(bounds.width, bounds.height)
    let center = CGPoint(x: bounds.midX, y: bounds.midY)
    let diameter = max(0, side - 2 * lineWidth)
    let path = UIBezierPath(
      arcCenter: center, radius: max(0, (side - lineWidth) / 2),
      startAngle: -.pi / 2, endAngle: 3 * .pi / 2, clockwise: true).cgPath
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    imageView.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    imageView.center = center
    imageView.layer.cornerRadius = diameter / 2
    for ring in [trackRing, progressRing] {
      ring.frame = bounds
      ring.path = path
      ring.lineWidth = lineWidth
    }
    CATransaction.commit()
  }

  func updatePlayback(_ data: [String: Any]) -> Int? {
    let previous = playback
    let latest = Playback(data)
    playback = latest
    let switchedTrack = previous?.trackId != latest.trackId
    updateRotation(reset: switchedTrack)

    let progress = latest.duration > 0
      ? CGFloat(min(1, max(0, latest.position / latest.duration))) : 0
    let from = (progressRing.presentation() as? CAShapeLayer)?.strokeEnd ?? progressRing.strokeEnd
    progressRing.removeAnimation(forKey: "strokeEnd")
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    progressRing.strokeEnd = progress
    CATransaction.commit()
    // Match the Flutter mini player: interpolate nearby samples, snap on seeks or pause.
    if let previous, !switchedTrack, latest.moving, previous.moving,
      latest.duration == previous.duration, latest.rate > 0,
      canAnimatePlayback, progress > from
    {
      let interval = (latest.position - previous.position) / latest.rate / 1000
      if interval > 0, interval <= 1.1 {
        let animation = CABasicAnimation(keyPath: "strokeEnd")
        animation.fromValue = from
        animation.toValue = progress
        animation.duration = interval
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        progressRing.add(animation, forKey: "strokeEnd")
      }
    }
    return latest.duration > 0 ? Int(progress * 100) : nil
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    refreshPlaybackAnimations()
  }

  @objc private func motionChanged() {
    updateRotation(reset: UIAccessibility.isReduceMotionEnabled)
    if UIAccessibility.isReduceMotionEnabled { progressRing.removeAnimation(forKey: "strokeEnd") }
  }

  private var canAnimatePlayback: Bool {
    window != nil && !isHidden && UIApplication.shared.applicationState == .active
      && !UIAccessibility.isReduceMotionEnabled
  }

  @objc private func stopPlaybackAnimations() {
    updateRotation(allow: false)
    progressRing.removeAnimation(forKey: "strokeEnd")
  }

  @objc private func refreshPlaybackAnimations() {
    updateRotation()
    if !canAnimatePlayback { progressRing.removeAnimation(forKey: "strokeEnd") }
  }

  private func updateRotation(reset: Bool = false, allow: Bool = true) {
    let desiredPeriod = playback?.moving == true && allow && canAnimatePlayback
      ? spinPeriod : nil
    guard reset || activeSpinPeriod != desiredPeriod else { return }
    let layer = imageView.layer
    let transform = reset ? CATransform3DIdentity : layer.presentation()?.transform ?? layer.transform
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.transform = transform
    layer.removeAnimation(forKey: "coverSpin")
    CATransaction.commit()
    activeSpinPeriod = desiredPeriod
    guard let desiredPeriod else { return }
    let angle = atan2(transform.m12, transform.m11)
    let animation = CABasicAnimation(keyPath: "transform.rotation.z")
    animation.fromValue = angle
    animation.toValue = angle + 2 * .pi
    animation.duration = desiredPeriod
    animation.repeatCount = .infinity
    animation.timingFunction = CAMediaTimingFunction(name: .linear)
    layer.add(animation, forKey: "coverSpin")
  }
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
