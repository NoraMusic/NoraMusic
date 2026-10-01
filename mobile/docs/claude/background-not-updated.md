# 背景图片未更新 - 解决方案

## 问题

主题包已更新，但已安装的主题还是使用旧的背景图片。

## 原因

自动更新逻辑可能：
1. 还没有触发（需要应用完全重启）
2. 更新失败（权限或路径问题）
3. 需要手动卸载重装

## 解决方案

### 方案 1：完全重启应用（最简单）

1. **完全退出应用**（不是返回后台，而是杀死进程）
2. **重新运行**：`flutter run`
3. 应用启动时会自动检测并更新主题

### 方案 2：手动卸载重装（最可靠）

在应用中操作：
1. 进入设置 → 主题管理
2. **卸载** "水墨山水 Pro" 和 "宇宙奇观 Pro"
3. 返回主题商店
4. **重新下载安装**这两个主题
5. 激活查看效果

### 方案 3：清除主题缓存（强制更新）

删除已安装的主题数据，强制重新安装：

```bash
# 找到应用数据目录
find ~/Library/Containers -name "top.mynora.noramusic*" -type d 2>/dev/null

# 删除主题相关文件（需要替换实际路径）
rm -rf ~/Library/Containers/top.mynora.noramusic.dev/Data/Documents/themes
rm -rf ~/Library/Containers/top.mynora.noramusic.dev/Data/Documents/theme_fonts
```

然后重新运行应用并重新下载主题。

## 验证更新是否成功

### 查看控制台日志

运行应用时，查看控制台输出，应该看到：

```
Updating theme: ink-wash-mountains-pro
Successfully updated theme: ink-wash-mountains-pro
Updating theme: cosmic-universe-pro
Successfully updated theme: cosmic-universe-pro
```

如果看不到这些日志，说明自动更新没有触发。

### 检查背景图

更新成功后，背景图应该是：
- **水墨山水 Pro**: 水墨画风格，有山峰、瀑布、云雾
- **宇宙奇观 Pro**: 深空星系，有螺旋星系、星云、行星

## 调试：为什么自动更新没触发？

可能的原因：

1. **主题来源不是 `remote`**
   - 自动更新只针对 `AppThemeSource.remote` 的主题
   - 如果之前是从文件安装的（`local`），不会自动更新

2. **主题 ID 不匹配**
   - 检查已安装主题的 ID 是否确实是 `ink-wash-mountains-pro`

3. **更新延迟**
   - 代码中有 `await Future.delayed(const Duration(seconds: 1))`
   - 可能需要等待更长时间

## 建议的快速方案

**最快的方法是在应用中手动卸载并重新安装主题**，这样可以立即看到效果，无需调试自动更新逻辑。

卸载重装只需要：
1. 设置 → 主题管理 → 点击主题 → 卸载
2. 主题商店 → 点击主题 → 下载安装
3. 完成

这样可以立即看到新的背景图片。
