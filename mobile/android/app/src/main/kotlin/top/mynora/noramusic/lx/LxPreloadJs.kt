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

  function byteArray(value) {
    if (typeof value === 'string') return buffer.from(value);
    if (Array.isArray(value) || ArrayBuffer.isView(value)) return new Uint8Array(value);
    throw new Error('unsupported buffer input');
  }
  function decodeBytes(value) {
    return new Uint8Array(JSON.parse(global.__nm_base64_decode_bytes(String(value))));
  }

  var buffer = {
    from: function (value, encoding) {
      if (Array.isArray(value) || ArrayBuffer.isView(value)) return new Uint8Array(value);
      if (typeof value !== 'string') fail('unsupported buffer input');
      if (encoding === 'base64') return decodeBytes(value);
      if (encoding === 'hex') {
        if (value.length % 2 !== 0) fail('hex input must have even length');
        var bytes = [];
        for (var i = 0; i < value.length; i += 2) {
          var byte = parseInt(value.slice(i, i + 2), 16);
          if (isNaN(byte)) fail('hex input contains invalid characters');
          bytes.push(byte);
        }
        return new Uint8Array(bytes);
      }
      var encoded = encodeURIComponent(value);
      var utf8 = [];
      for (var j = 0; j < encoded.length; j++) {
        if (encoded[j] === '%') {
          utf8.push(parseInt(encoded.slice(j + 1, j + 3), 16));
          j += 2;
        } else {
          utf8.push(encoded.charCodeAt(j));
        }
      }
      return new Uint8Array(utf8);
    },
    bufToString: function (value, encoding) {
      var bytes = Array.prototype.slice.call(byteArray(value));
      if (encoding === 'hex') {
        return bytes.map(function (byte) { return byte.toString(16).padStart(2, '0'); }).join('');
      }
      if (encoding === 'base64') return global.__nm_base64_encode_bytes(JSON.stringify(bytes));
      var encoded = '';
      bytes.forEach(function (byte) { encoded += '%' + byte.toString(16).padStart(2, '0'); });
      return decodeURIComponent(encoded);
    },
    toBase64: function (value) {
      return global.__nm_base64_encode(String(value));
    },
    fromBase64: function (value) {
      return global.__nm_base64_decode(String(value));
    }
  };

  var crypto = {
    md5: function (value) {
      if (typeof value !== 'string') fail('md5 value must be a string');
      return global.__nm_crypto('md5', value);
    },
    sha256: function (value) {
      if (typeof value !== 'string') fail('sha256 value must be a string');
      return global.__nm_crypto('sha256', value);
    },
    aesEncrypt: function (input, mode, key, iv) {
      var dataBytes = byteArray(input);
      var keyBytes = byteArray(key);
      var ivBytes = iv == null ? new Uint8Array(0) : byteArray(iv);
      return decodeBytes(global.__nm_aes_encrypt(
        global.__nm_base64_encode_bytes(JSON.stringify(Array.prototype.slice.call(dataBytes))),
        String(mode),
        global.__nm_base64_encode_bytes(JSON.stringify(Array.prototype.slice.call(keyBytes))),
        global.__nm_base64_encode_bytes(JSON.stringify(Array.prototype.slice.call(ivBytes)))
      ));
    },
    rsaEncrypt: function (input, publicKey) {
      if (typeof publicKey !== 'string') fail('Invalid RSA key');
      var dataBytes = byteArray(input);
      return decodeBytes(global.__nm_rsa_encrypt(
        global.__nm_base64_encode_bytes(JSON.stringify(Array.prototype.slice.call(dataBytes))),
        publicKey
      ));
    },
    randomBytes: function (size) {
      var count = Number(size);
      if (!isFinite(count) || count < 0 || Math.floor(count) !== count || count > 1048576) {
        fail('randomBytes size must be an integer between 0 and 1048576');
      }
      return decodeBytes(global.__nm_random_bytes(String(count)));
    }
  };

  global.buffer = buffer;
  global.cryptoBridge = {
    md5: function (v) { return crypto.md5(String(v)); },
    sha256: function (v) { return crypto.sha256(String(v)); },
    aesEncrypt: function (v, keySpec) { return global.__nm_crypto('aesEncrypt', json({ value: String(v), key: keySpec })); },
    aesDecrypt: function (v, keySpec) { return global.__nm_crypto('aesDecrypt', json({ value: String(v), key: keySpec })); },
    rsaEncrypt: function (v, pem) { return global.__nm_crypto('rsaEncrypt', json({ value: String(v), pem: String(pem) })); }
  };

  var lx = {
    version: '2.0.0',
    env: 'mobile',
    EVENT_NAMES: { request: 'request', inited: 'inited', updateAlert: 'updateAlert' },
    currentScriptInfo: global.__nm_script_info || {},
    utils: { buffer: buffer, crypto: crypto },
    on: function (name, handler) {
      if (name !== 'request') fail('unsupported event: ' + name);
      if (typeof handler !== 'function') fail('handler must be a function');
      handlers[name] = handler;
      return Promise.resolve();
    },
    send: function (name, payload) {
      if (name !== 'inited') fail('unsupported send: ' + name);
      if (initedSent) fail('inited already sent');
      initedSent = true;
      global.__nm_send_inited(json(payload));
      return Promise.resolve();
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
      response.statusCode = response.status;
      response.url = response.finalUrl;
      response.ok = response.status >= 200 && response.status < 300;
      if (bodyIsBase64) { response.body = body; response.bodyIsBase64 = true; }
      else if (body !== null && body !== undefined) {
        try { response.body = JSON.parse(body); }
        catch (_) { response.body = body; }
      }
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

  global.__nm_dispatch = function (requestId, source, action, infoJson, quality) {
    var handler = handlers[lx.EVENT_NAMES.request];
    if (!handler) {
      global.__nm_dispatch_failed(requestId, 'no request handler registered');
      return;
    }
    var musicInfo;
    try { musicInfo = JSON.parse(infoJson); } catch (e) {
      global.__nm_dispatch_failed(requestId, 'invalid musicInfo');
      return;
    }
    if (!musicInfo || typeof musicInfo !== 'object' || Array.isArray(musicInfo)) {
      global.__nm_dispatch_failed(requestId, 'invalid musicInfo');
      return;
    }
    if (typeof quality !== 'string' || !quality) {
      global.__nm_dispatch_failed(requestId, 'invalid quality');
      return;
    }
    var info = { type: quality, musicInfo: musicInfo };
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
          data: { type: quality, url: url }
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
