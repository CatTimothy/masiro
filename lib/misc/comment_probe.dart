/// 评论编辑器抓取脚本：在 WebView 里打开站点原生的评论框，
/// 把「表情 / @ / 图片上传」用到的请求和插入的图片地址都记到日志里。
///
/// 日志前缀 `webview-js:`，导出发我即可。
const String commentProbeScript = r'''
(function () {
  if (window.__masiroCommentProbe) return;
  window.__masiroCommentProbe = true;

  function log(s) {
    try {
      MasiroDiag.postMessage(String(s).substring(0, 1200));
    } catch (e) {}
  }

  // 脱敏：登录/改密这类请求里的密码、token 一律替换掉，避免日志泄露
  function redact(text) {
    if (!text) return text;
    var safe = String(text);
    safe = safe.replace(/(password=)[^&\s]*/gi, '$1***');
    safe = safe.replace(/(\"password\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(_token=)[^&\s]*/gi, '$1***');
    safe = safe.replace(/(\"csrf[^\"]*\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(X-CSRF-TOKEN:\s*)[^\r\n]*/gi, '$1***');
    return safe;
  }

  // 1) 抓 fetch / XHR
  var of = window.fetch;
  if (of) {
    window.fetch = function (input, init) {
      try {
        var url = typeof input === 'string' ? input : (input && input.url);
        log('fetch ' + ((init && init.method) || 'GET') + ' ' + url);
        if (init && init.body) {
          var b = init.body;
          if (typeof b !== 'string') {
            try { b = JSON.stringify(b); } catch (e) { b = '[object]'; }
          }
          log('fetch-body ' + redact(b));
        }
      } catch (e) {}
      var result = of.apply(this, arguments);
      try {
        var url2 = typeof input === 'string' ? input : (input && input.url);
        result.then(function (res) {
          try {
            res.clone().text().then(function (t) {
              log('fetch-response ' + url2 + ' status=' + res.status +
                  ' body=' + redact(String(t)).substring(0, 1500));
            });
          } catch (e) {}
        });
      } catch (e) {}
      return result;
    };
  }
  var oo = XMLHttpRequest.prototype.open;
  var os = XMLHttpRequest.prototype.send;
  var orsc = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (m, u) {
    this.__m = m;
    this.__u = u;
    return oo.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function (body) {
    try {
      log('xhr ' + this.__m + ' ' + this.__u);
      if (body) {
        log(
          'xhr-body ' +
              (typeof body === 'string' ? redact(body) : '[formdata]'),
        );
      }
      var self = this;
      self.addEventListener('load', function () {
        try {
          var text = self.responseText || '';
          log('xhr-response ' + self.__u + ' status=' + self.status +
              ' body=' + redact(text).substring(0, 1500));
        } catch (e) {}
      });
    } catch (e) {}
    return os.apply(this, arguments);
  };

  // 2) 监听编辑器里插入的表情图 / @ 用户
  function watch() {
    var box = document.querySelector('#editor') ||
        document.querySelector('.w-e-text') || document.body;
    var obs = new MutationObserver(function (muts) {
      muts.forEach(function (m) {
        Array.prototype.forEach.call(m.addedNodes || [], function (n) {
          if (!n || n.nodeType !== 1) return;
          var imgs = n.tagName === 'IMG' ? [n] :
              (n.querySelectorAll ? n.querySelectorAll('img') : []);
          Array.prototype.forEach.call(imgs, function (img) {
            if (img.src) {
              log('emoji-img ' + img.src + ' | alt=' + img.alt +
                  ' | class=' + img.className);
            }
          });
          if (n.className && /at-u/.test(n.className)) {
            log('at-user ' + n.outerHTML);
          }
        });
      });
    });
    obs.observe(box, { childList: true, subtree: true });
    log('probe-ready url=' + location.href);
  }

  // 3) 记录工具栏点击，知道点了哪一类
  document.addEventListener('click', function (e) {
    try {
      var t = e.target && e.target.closest ? e.target.closest('.w-e-menu') : null;
      if (t) {
        var i = t.querySelector('i');
        log('toolbar-click ' + (i ? i.className : t.textContent));
      }
    } catch (e2) {}
    try {
      var btn = e.target && e.target.closest ? e.target.closest('#comment-btn') : null;
      if (btn) log('comment-dialog-opened');
    } catch (e3) {}
  }, true);

  if (document.readyState === 'complete') {
    watch();
  } else {
    window.addEventListener('load', watch);
  }
})();
''';
