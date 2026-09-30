import 'package:flutter/material.dart';
import 'component_context.dart';

/// 组件生命周期接口
///
/// 自定义组件可以实现此接口来响应生命周期事件
abstract class ComponentLifecycle {
  /// 组件挂载时调用
  void onMount(ComponentContext context);

  /// 组件更新时调用（Props 变化）
  void onUpdate(ComponentContext context, Map<String, dynamic> prevProps);

  /// 组件卸载时调用
  void onUnmount(ComponentContext context);
}

/// 组件生命周期管理器
///
/// 管理所有自定义组件的生命周期
class ComponentLifecycleManager {
  ComponentLifecycleManager._();

  static final ComponentLifecycleManager instance = ComponentLifecycleManager._();

  final Map<String, ComponentLifecycle> _lifecycles = {};
  final Map<String, Map<String, dynamic>> _mountedComponents = {};

  /// 注册生命周期处理器
  void registerLifecycle(String componentId, ComponentLifecycle lifecycle) {
    _lifecycles[componentId] = lifecycle;
  }

  /// 移除生命周期处理器
  void unregisterLifecycle(String componentId) {
    _lifecycles.remove(componentId);
  }

  /// 触发 onMount 事件
  void triggerMount(String componentId, ComponentContext context) {
    final lifecycle = _lifecycles[componentId];
    if (lifecycle != null) {
      try {
        lifecycle.onMount(context);
        _mountedComponents[componentId] = Map.from(context.props);
      } catch (e, stackTrace) {
        debugPrint('❌ Error in onMount for $componentId: $e');
        debugPrint('Stack trace: $stackTrace');
      }
    }
  }

  /// 触发 onUpdate 事件
  void triggerUpdate(String componentId, ComponentContext context) {
    final lifecycle = _lifecycles[componentId];
    final prevProps = _mountedComponents[componentId];

    if (lifecycle != null && prevProps != null) {
      try {
        lifecycle.onUpdate(context, prevProps);
        _mountedComponents[componentId] = Map.from(context.props);
      } catch (e, stackTrace) {
        debugPrint('❌ Error in onUpdate for $componentId: $e');
        debugPrint('Stack trace: $stackTrace');
      }
    }
  }

  /// 触发 onUnmount 事件
  void triggerUnmount(String componentId, ComponentContext context) {
    final lifecycle = _lifecycles[componentId];
    if (lifecycle != null) {
      try {
        lifecycle.onUnmount(context);
        _mountedComponents.remove(componentId);
      } catch (e, stackTrace) {
        debugPrint('❌ Error in onUnmount for $componentId: $e');
        debugPrint('Stack trace: $stackTrace');
      }
    }
  }

  /// 检查组件是否已挂载
  bool isMounted(String componentId) {
    return _mountedComponents.containsKey(componentId);
  }

  /// 获取已挂载的组件 Props
  Map<String, dynamic>? getMountedProps(String componentId) {
    return _mountedComponents[componentId];
  }

  /// 清理所有生命周期
  void clear() {
    _lifecycles.clear();
    _mountedComponents.clear();
  }
}

/// 带生命周期的组件 Widget
///
/// 自动管理组件生命周期的 StatefulWidget
class LifecycleComponentWidget extends StatefulWidget {
  const LifecycleComponentWidget({
    super.key,
    required this.componentId,
    required this.context,
    required this.builder,
  });

  final String componentId;
  final ComponentContext context;
  final Widget Function(ComponentContext) builder;

  @override
  State<LifecycleComponentWidget> createState() =>
      _LifecycleComponentWidgetState();
}

class _LifecycleComponentWidgetState extends State<LifecycleComponentWidget> {
  late ComponentLifecycleManager _manager;

  @override
  void initState() {
    super.initState();
    _manager = ComponentLifecycleManager.instance;
    _manager.triggerMount(widget.componentId, widget.context);
  }

  @override
  void didUpdateWidget(LifecycleComponentWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 检查 Props 是否变化
    if (widget.context.props != oldWidget.context.props) {
      _manager.triggerUpdate(widget.componentId, widget.context);
    }
  }

  @override
  void dispose() {
    _manager.triggerUnmount(widget.componentId, widget.context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(widget.context);
  }
}

/// 组件状态管理
///
/// 为组件提供状态存储和更新通知
class ComponentState extends ChangeNotifier {
  ComponentState(this.componentId);

  final String componentId;
  final Map<String, dynamic> _state = {};

  /// 获取状态值
  T? get<T>(String key) {
    final value = _state[key];
    if (value is T) return value;
    return null;
  }

  /// 获取状态值或默认值
  T getOrDefault<T>(String key, T defaultValue) {
    return get<T>(key) ?? defaultValue;
  }

  /// 设置状态值并通知监听者
  void set(String key, dynamic value) {
    if (_state[key] != value) {
      _state[key] = value;
      notifyListeners();
    }
  }

  /// 批量设置状态
  void setAll(Map<String, dynamic> updates) {
    bool hasChanges = false;
    for (final entry in updates.entries) {
      if (_state[entry.key] != entry.value) {
        _state[entry.key] = entry.value;
        hasChanges = true;
      }
    }
    if (hasChanges) {
      notifyListeners();
    }
  }

  /// 移除状态值
  void remove(String key) {
    if (_state.remove(key) != null) {
      notifyListeners();
    }
  }

  /// 清空所有状态
  void clear() {
    if (_state.isNotEmpty) {
      _state.clear();
      notifyListeners();
    }
  }

  /// 获取所有状态
  Map<String, dynamic> getAll() {
    return Map.unmodifiable(_state);
  }

  /// 检查状态是否存在
  bool has(String key) {
    return _state.containsKey(key);
  }
}

/// 组件状态管理器
///
/// 管理所有组件的状态
class ComponentStateManager {
  ComponentStateManager._();

  static final ComponentStateManager instance = ComponentStateManager._();

  final Map<String, ComponentState> _states = {};

  /// 获取或创建组件状态
  ComponentState getOrCreate(String componentId) {
    return _states.putIfAbsent(
      componentId,
      () => ComponentState(componentId),
    );
  }

  /// 获取组件状态（不存在则返回 null）
  ComponentState? get(String componentId) {
    return _states[componentId];
  }

  /// 移除组件状态
  void remove(String componentId) {
    final state = _states.remove(componentId);
    state?.dispose();
  }

  /// 清空所有状态
  void clear() {
    for (final state in _states.values) {
      state.dispose();
    }
    _states.clear();
  }

  /// 获取统计信息
  Map<String, dynamic> getStats() {
    return {
      'componentCount': _states.length,
      'components': _states.keys.toList(),
    };
  }
}

/// 带状态的组件 Widget
///
/// 使用 ComponentState 的 StatefulWidget
class StatefulComponentWidget extends StatefulWidget {
  const StatefulComponentWidget({
    super.key,
    required this.componentId,
    required this.context,
    required this.builder,
  });

  final String componentId;
  final ComponentContext context;
  final Widget Function(ComponentContext, ComponentState) builder;

  @override
  State<StatefulComponentWidget> createState() =>
      _StatefulComponentWidgetState();
}

class _StatefulComponentWidgetState extends State<StatefulComponentWidget> {
  late ComponentState _componentState;

  @override
  void initState() {
    super.initState();
    _componentState =
        ComponentStateManager.instance.getOrCreate(widget.componentId);
    _componentState.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    _componentState.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(widget.context, _componentState);
  }
}

/// 组件事件总线
///
/// 在组件之间传递事件
class ComponentEventBus {
  ComponentEventBus._();

  static final ComponentEventBus instance = ComponentEventBus._();

  final Map<String, List<Function>> _listeners = {};

  /// 订阅事件
  void on(String event, Function callback) {
    _listeners.putIfAbsent(event, () => []).add(callback);
  }

  /// 取消订阅事件
  void off(String event, Function callback) {
    final listeners = _listeners[event];
    if (listeners != null) {
      listeners.remove(callback);
      if (listeners.isEmpty) {
        _listeners.remove(event);
      }
    }
  }

  /// 发送事件
  void emit(String event, [dynamic data]) {
    final listeners = _listeners[event];
    if (listeners != null) {
      // 复制监听器列表，避免在回调中修改列表导致问题
      final listenersCopy = List<Function>.from(listeners);
      for (final listener in listenersCopy) {
        try {
          listener(data);
        } catch (e, stackTrace) {
          debugPrint('❌ Error in event listener for "$event": $e');
          debugPrint('Stack trace: $stackTrace');
        }
      }
    }
  }

  /// 发送异步事件
  Future<void> emitAsync(String event, [dynamic data]) async {
    final listeners = _listeners[event];
    if (listeners != null) {
      final listenersCopy = List<Function>.from(listeners);
      for (final listener in listenersCopy) {
        try {
          final result = listener(data);
          if (result is Future) {
            await result;
          }
        } catch (e, stackTrace) {
          debugPrint('❌ Error in async event listener for "$event": $e');
          debugPrint('Stack trace: $stackTrace');
        }
      }
    }
  }

  /// 订阅一次性事件
  void once(String event, Function callback) {
    void wrapper(dynamic data) {
      off(event, wrapper);
      callback(data);
    }

    on(event, wrapper);
  }

  /// 移除所有监听器
  void removeAllListeners([String? event]) {
    if (event != null) {
      _listeners.remove(event);
    } else {
      _listeners.clear();
    }
  }

  /// 获取事件监听器数量
  int listenerCount(String event) {
    return _listeners[event]?.length ?? 0;
  }

  /// 获取所有事件名称
  List<String> get events => _listeners.keys.toList();

  /// 获取统计信息
  Map<String, dynamic> getStats() {
    return {
      'eventCount': _listeners.length,
      'events': events,
      'totalListeners': _listeners.values.fold<int>(
        0,
        (sum, listeners) => sum + listeners.length,
      ),
    };
  }
}
