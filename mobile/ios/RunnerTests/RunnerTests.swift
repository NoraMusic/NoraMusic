import Flutter
import UIKit
import XCTest
@testable import Runner

class RunnerTests: XCTestCase {
  @MainActor
  func testChromeAppliesFrostedGlassPreferenceAtCreationAndOnUpdate() throws {
    for mode in ["player", "tabs"] {
      let messenger = ChromeMessenger()
      let factory = NoraChromeFactory(messenger: messenger)
      var snapshot: [String: Any] = [
        "mode": mode, "surface": 0x608F9AAA, "frostedGlass": false,
      ]
      let chrome = factory.create(
        withFrame: CGRect(x: 0, y: 0, width: 335, height: 58),
        viewIdentifier: 0, arguments: snapshot)
      defer { withExtendedLifetime(chrome) {} }
      let view = try XCTUnwrap(chrome.view() as? UIVisualEffectView)
      let controls = try XCTUnwrap(view.contentView.subviews.first)
      XCTAssertNil(view.effect)
      XCTAssertEqual(try XCTUnwrap(view.backgroundColor).cgColor.alpha, 1)

      snapshot["frostedGlass"] = true
      try messenger.update(snapshot)
      if UIAccessibility.isReduceTransparencyEnabled {
        XCTAssertNil(view.effect)
      } else {
        XCTAssertNotNil(view.effect)
      }

      snapshot["frostedGlass"] = false
      try messenger.update(snapshot)
      XCTAssertNil(view.effect)
      XCTAssertEqual(try XCTUnwrap(view.backgroundColor).cgColor.alpha, 1)
      XCTAssertTrue(view.contentView.subviews.first === controls)
    }
  }

  @MainActor
  func testMiniPlayerKeepsTransportControlsAligned() throws {
    let messenger = ChromeMessenger()
    let factory = NoraChromeFactory(messenger: messenger)
    let shortTrack: [String: Any] = [
      "mode": "player", "title": "听海", "artist": "张惠妹",
      "coverLeading": 12, "coverSize": 52, "coverGap": 12,
      "playing": true, "hasNext": true,
    ]
    let chrome = factory.create(
      withFrame: CGRect(x: 0, y: 0, width: 335, height: 58),
      viewIdentifier: 0, arguments: shortTrack)
    defer { withExtendedLifetime(chrome) {} }
    let view = try XCTUnwrap(chrome.view() as? UIVisualEffectView)
    let controls = try XCTUnwrap(view.contentView.subviews.first as? UIStackView)
    let pause = try XCTUnwrap(controls.arrangedSubviews[1] as? UIButton)
    let next = try XCTUnwrap(controls.arrangedSubviews[2] as? UIButton)

    for (width, dark) in [(CGFloat(335), false), (CGFloat(280), true), (CGFloat(460), true)] {
      view.frame.size = CGSize(width: width, height: dark ? 82 : 58)
      view.traitOverrides.preferredContentSizeCategory = dark ? .accessibilityMedium : .large
      var track = shortTrack
      track["dark"] = dark
      try messenger.update(track)
      view.layoutIfNeeded()
      let pauseFrame = pause.frame
      let nextFrame = next.frame
      XCTAssertEqual(pauseFrame.width, 44)
      XCTAssertEqual(nextFrame.width, 44)
      XCTAssertGreaterThanOrEqual(pauseFrame.height, 44)
      XCTAssertEqual(pause.accessibilityLabel, "暂停")
      let buttonCenter = CGPoint(x: pause.bounds.midX, y: pause.bounds.midY)
      XCTAssertTrue(view.hitTest(pause.convert(buttonCenter, to: view), with: nil) === pause)
      pause.sendActions(for: .touchUpInside)
      XCTAssertEqual(messenger.lastCall?.method, "action")
      XCTAssertEqual(messenger.lastCall?.arguments as? String, "toggle")

      track["title"] = "一首用来验证长标题在迷你播放器里截断的歌曲"
      track["artist"] = "歌手一 / 歌手二 / 歌手三"
      track["playing"] = false
      try messenger.update(track)
      view.layoutIfNeeded()
      XCTAssertEqual(pause.frame, pauseFrame)
      XCTAssertEqual(next.frame, nextFrame)
      XCTAssertEqual(pause.accessibilityLabel, "播放")
    }
  }
}

private final class ChromeMessenger: NSObject, FlutterBinaryMessenger {
  private let codec = FlutterStandardMethodCodec.sharedInstance()
  private var handler: FlutterBinaryMessageHandler?
  private(set) var lastCall: FlutterMethodCall?

  func update(_ snapshot: [String: Any]) throws {
    let handler = try XCTUnwrap(handler)
    handler(codec.encode(FlutterMethodCall(methodName: "update", arguments: snapshot))) { _ in }
  }

  func send(onChannel channel: String, message: Data?) {
    if let message { lastCall = codec.decodeMethodCall(message) }
  }

  func send(onChannel channel: String, message: Data?, binaryReply: FlutterBinaryReply?) {
    send(onChannel: channel, message: message)
    binaryReply?(nil)
  }

  func setMessageHandlerOnChannel(
    _ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?
  ) -> FlutterBinaryMessengerConnection {
    self.handler = handler
    return 1
  }

  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {
    handler = nil
  }
}
