# Phase 4: 组件替换系统 - 实施计划

## 📋 目标

允许主题通过脚本替换应用的 UI 组件，实现深度定制化界面。

**核心能力**:
- 注册自定义 Widget
- 替换现有组件
- 组件生命周期管理
- 与原生组件的桥接

**预计时间**: 1.5 周（简化版）

---

## 🎯 实施策略

### 原计划 vs 实际调整

**原计划**（2 周）:
- Week 6: 组件注册系统
- Week 7: 示例组件和集成测试

**调整后计划**（1.5 周）:
- ✅ 组件注册 API 已在 Phase 2 完成（ThemeContext）
- 🔄 Week 1: 可替换组件定义 + Widget 桥接
- 🔄 Week 2: 示例实现 + 文档

---

## 📅 Week 1: 组件系统核心（5 天）

### Day 1-2: 可替换组件定义

#### 目标
定义哪些组件可以被主题替换

#### 任务清单

**1. 组件 ID 常量** (1 小时)
```dart
// lib/theme/replaceable_components.dart
class ReplaceableComponents {
  // 播放器相关
  static const String playerPage = 'player_page';
  static const String nowPlayingBar = 'now_playing_bar';
  static const String playerControls = 'player_controls';
  static const String playButton = 'play_button';
  static const String progressBar = 'progress_bar';
  
  // 列表相关
  static const String trackListItem = 'track_list_item';
  static const String playlistCard = 'playlist_card';
  static const String albumCard = 'album_card';
  
  // 页面
  static const String libraryPage = 'library_page';
  static const String searchPage = 'search_page';
  
  // 通用组件
  static const String appBar = 'app_bar';
  static const String bottomNavBar = 'bottom_nav_bar';
}
```

**2. 组件元数据系统** (3 小时)
```dart
class ComponentMetadata {
  final String id;
  final String displayName;
  final String description;
  final bool isReplaceable;
  final Map<String, Type> requiredProps;
  final WidgetBuilder? defaultBuilder;
}

class ComponentRegistry {
  final Map<String, ComponentMetadata> _metadata = {};
  
  void register(ComponentMetadata metadata) {
    _metadata[metadata.id] = metadata;
  }
  
  ComponentMetadata? getMetadata(String id) {
    return _metadata[id];
  }
}
```

**3. 组件上下文** (2 小时)
```dart
class ComponentContext {
  final BuildContext flutterContext;
  final ThemeContext themeContext;
  final Map<String, dynamic> props;
  
  // 辅助方法
  T? getProp<T>(String key) => props[key] as T?;
  T getRequiredProp<T>(String key) {
    final value = props[key];
    if (value == null) {
      throw Exception('Required prop $key not found');
    }
    return value as T;
  }
}
```

**交付物**:
- ✅ replaceable_components.dart (~150 行)
- ✅ component_registry.dart (~200 行)
- ✅ 15-20 个可替换组件定义

### Day 3: Widget 桥接系统

#### 目标
让 Lua 可以创建 Flutter Widget

#### 任务清单

**1. Widget 构建器接口** (2 小时)
```dart
abstract class ThemeWidgetBuilder {
  Widget build(ComponentContext context);
}

class LuaWidgetBuilder implements ThemeWidgetBuilder {
  LuaWidgetBuilder(this.luaFunction);
  
  final dynamic luaFunction; // Lua 函数引用
  
  @override
  Widget build(ComponentContext context) {
    // 调用 Lua 函数，返回 Widget 描述
    // 将描述转换为 Flutter Widget
  }
}
```

**2. Widget 描述 DSL** (4 小时)
```lua
-- Lua 端 Widget 描述
function createPlayerPage(props)
    return {
        type = "Column",
        children = {
            {
                type = "Image",
                url = props.coverUrl,
                width = 300,
                height = 300,
            },
            {
                type = "Text",
                text = props.trackName,
                style = {
                    fontSize = 24,
                    fontWeight = "bold",
                }
            },
            {
                type = "PlayButton",
                isPlaying = props.isPlaying,
                onTap = "togglePlay",
            }
        }
    }
end
```

**3. Widget 工厂** (3 小时)
```dart
class WidgetFactory {
  Widget createFromDescription(Map<String, dynamic> desc, ComponentContext ctx) {
    final type = desc['type'] as String;
    
    switch (type) {
      case 'Column':
        return _createColumn(desc, ctx);
      case 'Row':
        return _createRow(desc, ctx);
      case 'Text':
        return _createText(desc, ctx);
      case 'Image':
        return _createImage(desc, ctx);
      // ... 更多组件
    }
  }
}
```

**交付物**:
- ✅ widget_builder.dart (~150 行)
- ✅ widget_factory.dart (~300 行)
- ✅ 支持 10+ 基础 Widget 类型

### Day 4: 组件生命周期

#### 目标
管理自定义组件的创建、更新和销毁

#### 任务清单

**1. 生命周期接口** (2 小时)
```dart
abstract class ComponentLifecycle {
  void onMount(ComponentContext context);
  void onUpdate(ComponentContext context);
  void onUnmount(ComponentContext context);
}

class LuaComponentLifecycle implements ComponentLifecycle {
  final LuaThemeRuntime runtime;
  final String componentId;
  
  @override
  void onMount(ComponentContext context) {
    runtime.callFunction('${componentId}_onMount', [context.props]);
  }
}
```

**2. 组件状态管理** (3 小时)
```dart
class ComponentState {
  final String componentId;
  final Map<String, dynamic> state = {};
  
  void setState(String key, dynamic value) {
    state[key] = value;
    notifyListeners();
  }
  
  dynamic getState(String key) => state[key];
}

class ComponentStateManager {
  final Map<String, ComponentState> _states = {};
  
  ComponentState getOrCreate(String componentId) {
    return _states.putIfAbsent(
      componentId,
      () => ComponentState(componentId),
    );
  }
}
```

**3. 事件处理** (3 小时)
```dart
class ComponentEventBus {
  final Map<String, List<Function>> _listeners = {};
  
  void on(String event, Function callback) {
    _listeners.putIfAbsent(event, () => []).add(callback);
  }
  
  void emit(String event, [dynamic data]) {
    final listeners = _listeners[event];
    if (listeners != null) {
      for (final listener in listeners) {
        listener(data);
      }
    }
  }
}
```

**交付物**:
- ✅ component_lifecycle.dart (~200 行)
- ✅ 生命周期钩子集成
- ✅ 事件系统

### Day 5: 原生组件集成

#### 目标
让自定义组件可以调用原生组件和服务

#### 任务清单

**1. 组件桥接** (3 小时)
```dart
// 在 ThemeContext 中暴露原生组件
class ThemeContextImpl {
  Widget buildNativeComponent(String id, Map<String, dynamic> props) {
    switch (id) {
      case 'NowPlayingBar':
        return NowPlayingBar(
          track: props['track'],
          onTap: props['onTap'],
        );
      // ... 更多原生组件
    }
  }
}
```

```lua
-- Lua 端使用原生组件
function createCustomPlayer(props)
    return {
        type = "Column",
        children = {
            -- 自定义封面
            { type = "CustomCover", url = props.coverUrl },
            
            -- 使用原生播放控制
            { type = "NativeComponent", id = "NowPlayingBar" },
        }
    }
end
```

**2. 服务访问** (3 小时)
```dart
// 暴露服务到 Lua
class ThemeServiceBridge {
  void bindServices(LuaState lua, ThemeContext context) {
    // playback 服务
    lua.pushDartClosure((ls) {
      context.playback.play();
      return 0;
    }, 0);
    lua.setField(-2, 'play');
    
    // navigation 服务
    lua.pushDartClosure((ls) {
      final route = ls.toStr(1);
      context.router.push(route);
      return 0;
    }, 0);
    lua.setField(-2, 'navigate');
  }
}
```

**3. Props 验证** (2 小时)
```dart
class PropsValidator {
  void validate(
    Map<String, dynamic> props,
    ComponentMetadata metadata,
  ) {
    for (final entry in metadata.requiredProps.entries) {
      if (!props.containsKey(entry.key)) {
        throw Exception('Missing required prop: ${entry.key}');
      }
      
      final value = props[entry.key];
      if (!_isTypeCompatible(value, entry.value)) {
        throw Exception('Invalid type for prop ${entry.key}');
      }
    }
  }
}
```

**交付物**:
- ✅ native_component_bridge.dart (~150 行)
- ✅ service_bridge.dart (~100 行)
- ✅ props_validator.dart (~100 行)

---

## 📅 Week 2: 示例实现和文档（3 天）

### Day 6-7: 示例组件实现

#### 目标
创建 2-3 个完整的自定义组件示例

#### 示例 1: 自定义播放器页面

**Lua 实现**:
```lua
-- custom-player-theme/scripts/components/player_page.lua
function createPlayerPage(props)
    return {
        type = "Stack",
        children = {
            -- 背景模糊
            {
                type = "BlurredBackground",
                imageUrl = props.track.coverUrl,
                blur = 20,
            },
            
            -- 主内容
            {
                type = "Column",
                mainAxisAlignment = "center",
                children = {
                    -- 封面
                    {
                        type = "ClipRRect",
                        borderRadius = 16,
                        child = {
                            type = "Image",
                            url = props.track.coverUrl,
                            width = 300,
                            height = 300,
                        }
                    },
                    
                    { type = "SizedBox", height = 32 },
                    
                    -- 曲目信息
                    {
                        type = "Text",
                        text = props.track.name,
                        style = { fontSize = 24, fontWeight = "bold" }
                    },
                    {
                        type = "Text",
                        text = props.track.artist,
                        style = { fontSize = 16, color = 0x99FFFFFF }
                    },
                    
                    { type = "SizedBox", height = 48 },
                    
                    -- 进度条
                    {
                        type = "ProgressBar",
                        position = props.position,
                        duration = props.duration,
                        onSeek = "seekTo",
                    },
                    
                    { type = "SizedBox", height = 24 },
                    
                    -- 播放控制
                    {
                        type = "Row",
                        mainAxisAlignment = "center",
                        children = {
                            { type = "IconButton", icon = "skip_previous", onTap = "previous" },
                            { type = "PlayButton", isPlaying = props.isPlaying, onTap = "togglePlay" },
                            { type = "IconButton", icon = "skip_next", onTap = "next" },
                        }
                    }
                }
            }
        }
    }
end

-- 注册组件
function onLoad()
    context.registerComponent("player_page", createPlayerPage)
end
```

#### 示例 2: 自定义曲目列表项

```lua
function createTrackListItem(props)
    return {
        type = "InkWell",
        onTap = "playTrack",
        child = {
            type = "Container",
            padding = { all = 12 },
            child = {
                type = "Row",
                children = {
                    -- 封面缩略图
                    {
                        type = "ClipRRect",
                        borderRadius = 4,
                        child = {
                            type = "Image",
                            url = props.track.coverUrl,
                            width = 48,
                            height = 48,
                        }
                    },
                    
                    { type = "SizedBox", width = 12 },
                    
                    -- 信息
                    {
                        type = "Expanded",
                        child = {
                            type = "Column",
                            crossAxisAlignment = "start",
                            children = {
                                {
                                    type = "Text",
                                    text = props.track.name,
                                    maxLines = 1,
                                    overflow = "ellipsis",
                                },
                                {
                                    type = "Text",
                                    text = props.track.artist,
                                    style = { fontSize = 12, color = 0x99FFFFFF }
                                }
                            }
                        }
                    },
                    
                    -- 时长
                    {
                        type = "Text",
                        text = props.track.duration,
                        style = { fontSize = 12, color = 0x99FFFFFF }
                    }
                }
            }
        }
    }
end
```

#### 示例 3: 自定义底部导航栏

```lua
function createBottomNavBar(props)
    local items = {
        { icon = "library_music", label = "Library", route = "/library" },
        { icon = "search", label = "Search", route = "/search" },
        { icon = "person", label = "Profile", route = "/profile" },
    }
    
    local children = {}
    for i, item in ipairs(items) do
        local isSelected = props.currentRoute == item.route
        table.insert(children, {
            type = "Expanded",
            child = {
                type = "InkWell",
                onTap = function() context.navigate(item.route) end,
                child = {
                    type = "Column",
                    mainAxisAlignment = "center",
                    children = {
                        {
                            type = "Icon",
                            icon = item.icon,
                            color = isSelected and 0xFF2196F3 or 0x99FFFFFF,
                            size = 24,
                        },
                        {
                            type = "Text",
                            text = item.label,
                            style = {
                                fontSize = 12,
                                color = isSelected and 0xFF2196F3 or 0x99FFFFFF,
                            }
                        }
                    }
                }
            }
        })
    end
    
    return {
        type = "Container",
        height = 72,
        decoration = {
            color = 0xFF1E1E1E,
            boxShadow = { offsetY = -2, blurRadius = 4, color = 0x33000000 }
        },
        child = {
            type = "Row",
            children = children,
        }
    }
end
```

**交付物**:
- ✅ 3 个完整示例组件
- ✅ 示例主题包

### Day 8: 文档和测试

#### 文档内容

1. **组件替换指南** (~2000 字)
   - 可替换组件列表
   - Widget DSL 参考
   - Props 和事件
   - 生命周期

2. **API 参考** (~1500 字)
   - registerComponent()
   - replaceComponent()
   - Widget 类型
   - 样式属性

3. **最佳实践** (~1000 字)
   - 性能优化
   - 状态管理
   - 错误处理
   - 调试技巧

**交付物**:
- ✅ component-replacement-guide.md
- ✅ widget-dsl-reference.md
- ✅ best-practices.md

---

## 📊 Phase 4 交付清单

### 代码文件

| 文件 | 预计行数 | 功能 |
|------|---------|------|
| replaceable_components.dart | 150 | 组件 ID 常量 |
| component_registry.dart | 200 | 组件注册表 |
| component_context.dart | 100 | 组件上下文 |
| widget_builder.dart | 150 | Widget 构建器 |
| widget_factory.dart | 300 | Widget 工厂 |
| component_lifecycle.dart | 200 | 生命周期管理 |
| native_component_bridge.dart | 150 | 原生组件桥接 |
| service_bridge.dart | 100 | 服务桥接 |
| props_validator.dart | 100 | Props 验证 |
| **示例主题** | 400 | 3 个示例组件 |
| **总计** | **~1,850** | **10 个文件** |

### 功能交付

- ✅ 15-20 个可替换组件定义
- ✅ Widget DSL（支持 10+ Widget 类型）
- ✅ 组件生命周期管理
- ✅ 事件系统
- ✅ 原生组件和服务桥接
- ✅ Props 验证
- ✅ 3 个完整示例
- ✅ 完整文档

---

## 🎯 验收标准

### Phase 4 验收

- [ ] 可以通过 Lua 注册自定义组件
- [ ] Widget DSL 可以描述常见布局
- [ ] 自定义组件可以使用原生组件
- [ ] 组件生命周期正常工作
- [ ] 事件处理正常
- [ ] Props 验证有效
- [ ] 3 个示例组件可以正常运行
- [ ] 文档完整清晰

---

## 🚀 开始实施

准备开始 Phase 4 - Day 1: 可替换组件定义！
