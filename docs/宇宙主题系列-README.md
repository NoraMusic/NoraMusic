# 宇宙系列主题包

本目录包含三套精美的宇宙主题，让你的音乐播放器仿佛置身于浩瀚星空。

## 🌌 主题列表

### 1. Cosmic Universe（宇宙深空）

**文件：** `cosmic-universe.noratheme`

**风格特点：**
- 深邃的宇宙深空背景
- 神秘的深紫色调
- 星空实拍背景图片
- 适合夜晚聆听，沉浸式体验

**色彩方案：**
- 底色：深空蓝黑 `#0A0E27`
- 强调色：深紫 `#7C4DFF`
- 文字色：淡紫白 `#E8EAF6`

**背景参数：**
```json
"backgroundImage": "宇宙星空高清图"
"backgroundImageOpacity": 0.28
"backgroundImageBlur": 2.0
```

---

### 2. Galaxy Nebula（星云银河）

**文件：** `galaxy-nebula.noratheme`

**风格特点：**
- 梦幻的星云效果
- 紫粉渐变色调
- 银河系星云背景
- 浪漫而神秘的视觉体验

**色彩方案：**
- 底色：深紫黑 `#1A0B2E`
- 强调色：亮紫粉 `#E040FB`
- 文字色：淡紫粉 `#F3E5F5`

**背景参数：**
```json
"backgroundImage": "星云银河背景"
"backgroundImageOpacity": 0.22
"backgroundImageBlur": 1.5
```

---

### 3. Aurora Space（极光星空）

**文件：** `aurora-space.noratheme`

**风格特点：**
- 绚丽的极光效果
- 青蓝色调为主
- 极光星空背景
- 充满科技感和未来感

**色彩方案：**
- 底色：深海军蓝 `#0D1B2A`
- 强调色：青蓝 `#00D9FF`
- 文字色：淡蓝紫 `#E0E7FF`

**背景参数：**
```json
"backgroundImage": "极光星空背景"
"backgroundImageOpacity": 0.25
"backgroundImageBlur": 2.5
```

---

## 📦 安装方法

### 方法一：通过应用内安装

1. 打开 NoraMusic
2. 进入 **设置 > 主题设置**
3. 点击 **从本地安装**
4. 选择对应的 `.noratheme` 文件
5. 点击 **应用**

### 方法二：直接复制到配置目录（开发者）

```bash
# 复制主题文件到应用配置目录
cp cosmic-universe.noratheme ~/.noramusic/themes/
cp galaxy-nebula.noratheme ~/.noramusic/themes/
cp aurora-space.noratheme ~/.noramusic/themes/
```

---

## 🎨 主题对比

| 主题 | 色调 | 氛围 | 适合场景 |
|------|------|------|----------|
| **Cosmic Universe** | 深紫蓝 | 深邃神秘 | 夜晚独处、深度聆听 |
| **Galaxy Nebula** | 紫粉渐变 | 梦幻浪漫 | 放松休闲、冥想 |
| **Aurora Space** | 青蓝科技 | 未来科幻 | 专注工作、创作 |

---

## 🌟 设计说明

### 色彩选择

所有宇宙主题都采用了深色背景，配合明亮的强调色：

1. **Cosmic Universe** - 深紫色呼应宇宙的神秘感
2. **Galaxy Nebula** - 紫粉色模拟星云的绚丽色彩
3. **Aurora Space** - 青蓝色还原极光的冷峻美感

### 背景图片

每个主题都使用了高质量的宇宙实拍图片：

- **Cosmic Universe** - 星空深邃，星点闪烁
- **Galaxy Nebula** - 星云流动，色彩斑斓
- **Aurora Space** - 极光舞动，光影交织

背景图片经过精心调节：
- 适当的不透明度（0.22-0.28）保证内容清晰可读
- 轻微模糊（1.5-2.5px）营造柔和氛围
- 与主题色调完美融合

### 视觉层次

采用三层视觉结构：

1. **底层** - 深色纯色背景（确保基础可读性）
2. **中层** - 宇宙背景图片（营造氛围）
3. **顶层** - 半透明卡片与内容（保持清晰）

---

## 💡 使用建议

### Cosmic Universe 适合：
- 🌙 夜晚使用
- 🎧 沉浸式音乐体验
- 📚 阅读播客歌词
- 🧘 冥想放松

### Galaxy Nebula 适合：
- ✨ 追求视觉美感
- 💖 浪漫氛围
- 🎨 创意工作
- 🌸 轻松休闲

### Aurora Space 适合：
- 💻 编程工作
- 🚀 科技爱好者
- 🎮 游戏配乐
- ⚡ 专注任务

---

## 🔧 自定义调整

如果你想调整主题效果，可以编辑 `.noratheme` 文件中的以下参数：

### 调节背景图片亮度
```json
"backgroundImageOpacity": 0.3  // 增加数值让背景更明显
```

### 调节背景模糊程度
```json
"backgroundImageBlur": 3.0  // 增加数值让背景更模糊柔和
```

### 更换背景图片
```json
"backgroundImage": "你的图片URL"
```

### 调节强调色
```json
"accent": "#你的颜色"  // 改变主题的强调色
```

---

## 📸 效果预览

### Cosmic Universe
- 底色：深邃的宇宙黑蓝
- 卡片：半透明深色卡片悬浮
- 文字：高对比度明亮文字
- 背景：闪烁星空若隐若现

### Galaxy Nebula
- 底色：神秘的深紫黑
- 卡片：淡紫半透明材质
- 文字：柔和的紫粉文字
- 背景：星云流动如梦如幻

### Aurora Space
- 底色：深邃的海军蓝
- 卡片：冷色调半透明
- 文字：清爽的淡蓝文字
- 背景：极光流动炫彩夺目

---

## ⚠️ 注意事项

1. **网络连接** - 首次使用需要下载背景图片，请确保网络连接
2. **缓存** - 图片会被缓存，后续使用无需重新下载
3. **性能** - 背景图片经过优化，对性能影响很小
4. **深色模式** - 这些主题设计用于深色模式场景，在强光下可能需要调高屏幕亮度

---

## 📝 技术规格

### 主题包版本
- Schema Version: 1
- 支持的应用版本: NoraMusic 1.0.0+

### 文件格式
- 格式: JSON
- 编码: UTF-8
- 扩展名: .noratheme

### 图片来源
- 所有背景图片来自 Unsplash
- 遵循 Unsplash License
- 可用于个人和商业用途

---

## 🎁 彩蛋

三个主题的强调色分别对应：

- **Cosmic Universe** - 紫色代表宇宙射线
- **Galaxy Nebula** - 粉紫代表氢α发射线
- **Aurora Space** - 青蓝代表氧气极光

这些都是真实的宇宙色彩！

---

## 📮 反馈与建议

如果你对这些主题有任何建议或发现问题，欢迎反馈：

- 💬 在应用内通过"意见反馈"提交
- 📧 发送邮件到主题设计团队
- 🐛 在 GitHub Issues 中报告问题

---

**享受你的星际音乐之旅！** 🚀🎵✨
