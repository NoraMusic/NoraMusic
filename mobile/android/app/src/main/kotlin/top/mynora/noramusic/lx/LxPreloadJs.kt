package top.mynora.noramusic.lx

/**
 * 注入到 QuickJS 的 preload 快照。对外拼写固定 `qualitys`；
 * handler 返回字符串 URL，preload 校验 HTTP(S) 与 2048 上限后包成信封。
 * 宿主桥函数统一 `__nm_` 前缀，不暴露 Java 反射/Context/文件/shell。
 */
internal object LxPreloadJs {
  val SOURCE: String =
    """
(function (global) {
  'use strict';
  var handlers = {};
  var initedSent = false;
  var httpSeq = 0;
  var httpCallbacks = {};
  var timerSeq = 0;
  var timers = {};

  function fail(message) { throw new Error(message); }
  function json(value) { return JSON.stringify(value === undefined ? null : value); }

  var lx = {
    version: '2.0.0',
    env: 'mobile',
    EVENT_NAMES: { request: 'request', inited: 'inited', updateAlert: 'updateAlert' },
    currentScriptInfo: global.__nm_script_info || {},
    on: function (name, handler) {
      if (name !== 'request') fail('unsupported event: ' + name);
      if (typeof handler !== 'function') fail('handler must be a function');
      handlers[name] = handler;
    },
    send: function (name, payload) {
      if (name !== 'inited') fail('unsupported send: ' + name);
      if (initedSent) fail('inited already sent');
      initedSent = true;
      global.__nm_send_inited(json(payload));
    },
    request: function (url, options, callback) {
      if (typeof callback !== 'function') fail('lx.request requires a callback');
      httpSeq += 1;
      var id = 'h' + httpSeq;
      httpCallbacks[id] = callback;
      global.__nm_http_request(id, String(url), json(options || {}));
      return function () {
        if (!httpCallbacks[id]) return;
        delete httpCallbacks[id];
        global.__nm_http_cancel(id);
      };
    },
    updateAlert: function (info) {
      global.__nm_update_alert(json(info || {}));
    }
  };

  global.__nm_http_done = function (id, errJson, responseJson, body, bodyIsBase64) {
    var callback = httpCallbacks[id];
    if (!callback) return;
    delete httpCallbacks[id];
    var err = errJson ? JSON.parse(errJson) : null;
    var response = responseJson ? JSON.parse(responseJson) : null;
    if (response) {
      if (bodyIsBase64) { response.body = body; response.bodyIsBase64 = true; }
      else if (body !== null && body !== undefined) { response.body = body; }
    }
    callback(err, response, response ? response.body : undefined);
  };

  global.setTimeout = function (fn, ms) {
    if (typeof fn !== 'function') fail('setTimeout requires a function');
    timerSeq += 1;
    var id = 't' + timerSeq;
    timers[id] = fn;
    global.__nm_timer_schedule(id, Number(ms) || 0);
    return id;
  };
  global.clearTimeout = function (id) {
    if (!timers[id]) return;
    delete timers[id];
    global.__nm_timer_cancel(String(id));
  };
  global.__nm_timer_fire = function (id) {
    var fn = timers[id];
    if (!fn) return;
    delete timers[id];
    fn();
  };

  global.console = {
    log: function () { global.__nm_console('log', Array.prototype.join.call(arguments, ' ')); },
    debug: function () { global.__nm_console('debug', Array.prototype.join.call(arguments, ' ')); },
    info: function () { global.__nm_console('info', Array.prototype.join.call(arguments, ' ')); },
    warn: function () { global.__nm_console('warn', Array.prototype.join.call(arguments, ' ')); },
    error: function () { global.__nm_console('error', Array.prototype.join.call(arguments, ' ')); }
  };

  global.buffer = {
    toBase64: function (value) { return global.__nm_base64_encode(String(value)); },
    fromBase64: function (value) { return global.__nm_base64_decode(String(value)); }
  };
  global.cryptoBridge = {
    md5: function (v) { return global.__nm_crypto('md5', String(v)); },
    sha256: function (v) { return global.__nm_crypto('sha256', String(v)); },
    aesEncrypt: function (v, keySpec) { return global.__nm_crypto('aesEncrypt', json({ value: String(v), key: keySpec })); },
    aesDecrypt: function (v, keySpec) { return global.__nm_crypto('aesDecrypt', json({ value: String(v), key: keySpec })); },
    rsaEncrypt: function (v, pem) { return global.__nm_crypto('rsaEncrypt', json({ value: String(v), pem: String(pem) })); }
  };

  global.__nm_dispatch = function (requestId, source, action, infoJson) {
    var handler = handlers[lx.EVENT_NAMES.request];
    if (!handler) {
      global.__nm_dispatch_failed(requestId, 'no request handler registered');
      return;
    }
    var info;
    try { info = JSON.parse(infoJson); } catch (e) { info = {}; }
    Promise.resolve()
      .then(function () { return handler({ source: source, action: action, info: info }); })
      .then(function (result) {
        var url = typeof result === 'string' ? result : (result && result.url);
        if (typeof url !== 'string') throw new Error('handler must return a url string');
        if (!/^https?:\/\//i.test(url)) throw new Error('resolved url must be http(s)');
        if (url.length > 2048) throw new Error('resolved url exceeds 2048 chars');
        global.__nm_dispatch_done(requestId, json({
          source: source,
          action: action,
          data: { type: info.type, url: url }
        }));
      })
      .catch(function (e) {
        global.__nm_dispatch_failed(requestId, String((e && e.message) || e));
      });
  };

  global.lx = lx;
})(globalThis);
""".trimIndent()
}
