# NoraMusic iOS 开发

iOS Runner 位于 Flutter 工程的 `mobile/ios`，最低支持 iOS 18。使用仓库锁定版本 Flutter 3.47.5 和 Xcode 27.2，原生依赖通过 Swift Package Manager 解析。

底部导航和迷你播放器在 iOS 26 及以上使用系统 Liquid Glass，在较早的受支持版本使用系统材质。开启「降低透明度」时使用主题的纯色表面。

## 启动 iOS 客户端

从仓库根目录执行以下命令。

```sh
cd mobile
flutter pub get
flutter devices
flutter run -d <iOS设备ID>
```

「发现」和搜索与 Android 共用目录。搜索支持聚合、酷我、酷狗、QQ、网易和咪咕，并按单曲、歌手、歌单显示结果。可在「设置 → 音源管理」选择默认平台，使用兼容的洛雪 JS 音源解析点播。

需要使用云功能时，通过「我的 → 账号 → 云服务器」配置有效的 HTTPS 地址。

「设置」可搜索当前 iOS 可用的设置项，并在「存储与缓存」查看占用、调整上限或清理缓存。已下载的歌曲和完整的播放缓存可在「我的 → 离线与本地」播放。

在搜索结果、歌单或播放页选择「下载」，可按已启用音源支持的音质保存歌曲。通过「我的 → 下载管理」查看进度、取消或重试任务。下载与播放缓存分别管理。下载任务由应用进程执行，应用退出后未完成任务可以重试。

「设置 → 播放 → 最高音质」可设置在线播放的音质上限，也可保存全局十段均衡器曲线和预设。「设置 → 播放 → 淡入淡出」控制切歌时的音量过渡。「播放页 → 更多 → 音效」的调节随当前歌曲生效。可解码的本地音频经 `AVAudioEngine` 与 `AVAudioUnitEQ` 播放。

「我的 → 账号 → 云备份」支持导出和恢复备份页的本机歌单。登录已配置的 HTTPS 服务器后，可以查看和上传云端备份。一起听支持房间管理和聊天，共享点歌需要可用的在线音源。NAS 支持前台手动备份，Nora Agent 可以配置文字对话。

## 验证和归档

```sh
cd mobile
flutter analyze --no-fatal-warnings --no-fatal-infos
flutter test
flutter test integration_test/ios_playback_test.dart -d <iOS模拟器ID> --dart-define=NORA_IOS_MOCK_CATALOG=true
flutter build ios --simulator
flutter build ipa --no-codesign
```

集成测试用 `NORA_IOS_MOCK_CATALOG=true` 启用内置样例。测试 HTTPS 媒体时，在可信 HTTPS 目录提供同名的 `morning.wav`、`rain.wav` 和 `evening.wav`，并添加 `--dart-define=NORA_IOS_MOCK_MEDIA_BASE=https://你的服务器/样例目录/`。链接末尾保留斜杠，使用与测试歌词匹配的 24 秒音频以检查同步。

制作签名内测包时，在本地创建 `mobile/ios/Flutter/Signing.local.xcconfig`，写入 `DEVELOPMENT_TEAM = <Apple 开发团队 ID>`。Runner 的 Debug、Profile 和 Release 配置都会读取该文件，Git 会忽略它。锁屏、控制中心、灵动岛、来电、蓝牙和 AirPlay 以对应 iPhone 真机验收。
