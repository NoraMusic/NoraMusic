# NoraMusic iOS 开发

iOS Runner 位于 Flutter 工程的 `mobile/ios`，最低支持 iOS 18。使用仓库锁定版本 Flutter 3.47.5 和 Xcode 27.2，原生依赖通过 Swift Package Manager 解析。

底部导航和迷你播放器在 iOS 26 及以上使用系统 Liquid Glass，在较早的受支持版本使用系统材质。开启「降低透明度」时使用主题的纯色表面。

## 启动演示版

从仓库根目录执行以下命令。

```sh
cd mobile
flutter pub get
flutter devices
flutter run -d <iOS设备ID>
```

调试版自动使用演示音源。「发现」中的「NoraMusic 试听歌单」包含晨光、雨后和暮色。也可以直接搜索歌名。应用在缓存目录生成试听音频，播放、进度、歌词、队列和最近播放均使用正式链路。

需要使用云功能时，通过「我的 → 账号 → 云服务器」配置有效的 HTTPS 地址。

「设置」可搜索当前 iOS 可用的设置项，并在「存储与缓存」查看占用、调整上限或清理缓存。已下载的歌曲和完整的播放缓存可在「我的 → 离线与本地」播放。

在试听曲目的更多菜单选择「下载 → 试听音频 WAV」。通过「我的 → 下载管理」查看进度、取消或重试，也可直接离线播放。下载的 WAV 和同名 LRC 保存于应用的持久目录。下载与播放缓存分别管理。下载任务由应用进程执行，应用退出后未完成任务可以重试。

「设置 → 均衡器与音效」保存全局十段曲线和预设。「播放页 → 更多 → 音效」的调节随当前歌曲生效。Mock 和其他可解码的本地音频经 `AVAudioEngine` 与 `AVAudioUnitEQ` 播放。HTTPS 试听音频下载后可使用本地均衡器。

「我的 → 账号 → 云备份」支持导出和恢复备份页的本机歌单。登录已配置的 HTTPS 服务器后，可以查看和上传云端备份。一起听支持房间管理和聊天，共享点歌需要可用的在线音源。NAS 支持前台手动备份，Nora Agent 可以配置文字对话。

## 验证和归档

```sh
cd mobile
flutter analyze --no-fatal-warnings --no-fatal-infos
flutter test
flutter test integration_test/ios_playback_test.dart -d <iOS模拟器ID>
flutter build ios --simulator
flutter build ipa --no-codesign --dart-define=NORA_IOS_MOCK_CATALOG=true
```

测试 HTTPS 媒体时，在可信 HTTPS 目录提供同名的 `morning.wav`、`rain.wav` 和 `evening.wav`，并向 `flutter run` 或集成测试添加 `--dart-define=NORA_IOS_MOCK_MEDIA_BASE=https://你的服务器/样例目录/`。链接末尾保留斜杠，使用与演示歌词匹配的 24 秒音频以检查同步。

普通发布构建使用本地音乐和可选云同步。演示音源以 `NORA_IOS_MOCK_CATALOG=true` 显式启用。制作签名内测包时，在 Xcode 的 Runner 目标选择持有应用标识的团队和签名配置。锁屏、控制中心、灵动岛、来电、蓝牙和 AirPlay 以对应 iPhone 真机验收。
