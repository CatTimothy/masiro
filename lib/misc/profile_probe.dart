/// 个人主页 / 个人设置抓取脚本（只在带调试工具的包里使用）。
///
/// 用法：日志页右上角调试菜单打开个人主页，或从站点右上角菜单进入设置。
/// 页面加载后会自动把 HTML、表单/链接摘要、fetch/XHR 请求和响应写到日志；
/// 切换 tab 或上传头像后，点页面右下角「抓取当前页」可以再抓一次当前 DOM。
///
/// 日志前缀 `webview-js:`，脱敏 token/password 后分享日志即可。
const String profileProbeScript = r'''
(function () {
  if (window.__masiroProfileProbe) return;
  window.__masiroProfileProbe = true;

  function log(s) {
    try {
      MasiroDiag.postMessage(String(s).substring(0, 1800));
    } catch (e) {}
  }

  // 不记录 cookie，只脱敏页面/请求里的 token 和密码。
  function redact(text) {
    if (!text) return text;
    var safe = String(text);
    var tokenInputs = document.querySelectorAll('input[name="_token"]');
    for (var i = 0; i < tokenInputs.length; i++) {
      var value = tokenInputs[i].value;
      if (value && value.length > 8) {
        safe = safe.split(String(value)).join('***');
      }
    }
    safe = safe.replace(/(name="_token"[^>]*value=")[^"]*/gi, '$1***');
    safe = safe.replace(/(value=")[^"]*("[^>]*name="_token")/gi, '$1***$2');
    safe = safe.replace(/(_token=)[^&\s"'<>]*/gi, '$1***');
    safe = safe.replace(/(\"_token\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(\"csrf[^\"]*\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(password=)[^&\s]*/gi, '$1***');
    safe = safe.replace(/(\"password\"\s*:\s*\")[^\"]*/gi, '$1***');
    safe = safe.replace(/(name="password"[^>]*value=")[^"]*/gi, '$1***');
    safe = safe.replace(/(X-CSRF-TOKEN:\s*)[^\r\n]*/gi, '$1***');
    return safe;
  }

  function describeBody(body) {
    if (body == null) return '';
    if (typeof body === 'string') {
      return redact(body).substring(0, 3000);
    }
    if (typeof FormData !== 'undefined' && body instanceof FormData) {
      var parts = [];
      body.forEach(function (value, key) {
        if (typeof value === 'string') {
          var shown = redact(value);
          if (shown.length > 600) {
            shown = shown.substring(0, 600) + '...';
          }
          parts.push(key + '=' + shown + ' (len=' + value.length + ')');
        } else {
          parts.push(
            key + '=[file name=' + (value.name || '') +
            ' size=' + (value.size || '') +
            ' type=' + (value.type || '') + ']'
          );
        }
      });
      return parts.join('&').substring(0, 3000);
    }
    if (typeof URLSearchParams !== 'undefined' &&
        body instanceof URLSearchParams) {
      return redact(body.toString()).substring(0, 3000);
    }
    try {
      return redact(JSON.stringify(body)).substring(0, 3000);
    } catch (e) {
      return '[' + (body && body.constructor ? body.constructor.name : 'body') + ']';
    }
  }

  function describeResponse(res, url) {
    try {
      res.clone().text().then(function (text) {
        log(
          'page-fetch-response ' + url + ' status=' + res.status +
          ' body=' + redact(String(text)).substring(0, 3000)
        );
      });
    } catch (e) {}
  }

  // 1) fetch
  var originalFetch = window.fetch;
  if (originalFetch) {
    window.fetch = function (input, init) {
      try {
        var url = typeof input === 'string' ? input : (input && input.url);
        log('page-fetch ' + ((init && init.method) || 'GET') + ' ' + url);
        if (init && init.body != null) {
          log('page-fetch-body ' + url + ' ' + describeBody(init.body));
        }
      } catch (e) {}
      var result = originalFetch.apply(this, arguments);
      try {
        var url2 = typeof input === 'string' ? input : (input && input.url);
        result.then(function (res) {
          describeResponse(res, url2);
        });
      } catch (e) {}
      return result;
    };
  }

  // 2) XHR
  var originalOpen = XMLHttpRequest.prototype.open;
  var originalSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (method, url) {
    this.__m = method;
    this.__u = url;
    return originalOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function (body) {
    try {
      log('page-xhr ' + this.__m + ' ' + this.__u);
      if (body != null) {
        log('page-xhr-body ' + this.__u + ' ' + describeBody(body));
      }
      var self = this;
      self.addEventListener('load', function () {
        try {
          var text = self.responseText || '';
          log(
            'page-xhr-response ' + self.__u + ' status=' + self.status +
            ' body=' + redact(String(text)).substring(0, 3000)
          );
        } catch (e) {}
      });
    } catch (e) {}
    return originalSend.apply(this, arguments);
  };

  function summarize() {
    try {
      var forms = [];
      var formNodes = document.querySelectorAll('form');
      for (var i = 0; i < formNodes.length; i++) {
        var form = formNodes[i];
        var fields = [];
        var inputs = form.querySelectorAll('input, textarea, select');
        for (var j = 0; j < inputs.length; j++) {
          var input = inputs[j];
          fields.push(
            (input.name || input.id || '?') + ':' +
            (input.type || input.tagName.toLowerCase()) +
            (input.value ? '=***' : '')
          );
        }
        forms.push({
          id: form.id || '',
          action: form.getAttribute('action') || '',
          method: form.getAttribute('method') || '',
          fields: fields,
          html: form.outerHTML.substring(0, 2500)
        });
      }
      log('page-forms ' + redact(JSON.stringify(forms)).substring(0, 6000));
    } catch (e) {}

    try {
      var links = [];
      var nodes = document.querySelectorAll('a[href]');
      for (var i = 0; i < nodes.length && i < 250; i++) {
        var a = nodes[i];
        var text = (a.textContent || '').replace(/\s+/g, ' ').trim();
        if (!text && !a.href) continue;
        links.push({
          text: text.substring(0, 80),
          href: a.getAttribute('href') || '',
          cls: a.className || ''
        });
      }
      log('page-links ' + redact(JSON.stringify(links)).substring(0, 8000));
    } catch (e) {}

    try {
      var scripts = [];
      var nodes = document.querySelectorAll('script[src]');
      for (var i = 0; i < nodes.length; i++) {
        scripts.push(nodes[i].src);
      }
      log('page-scripts ' + redact(JSON.stringify(scripts)).substring(0, 3000));
    } catch (e) {}
  }

  function dumpPage(reason) {
    try {
      summarize();
      var root = window.__masiroProbeBodyOnly
        ? (document.body ? document.body.outerHTML : '')
        : (document.documentElement.outerHTML || '');
      var html = redact(root);
      var step = 1500;
      log(
        'page-html-begin reason=' + reason + ' url=' + location.href +
        ' title=' + document.title + ' len=' + html.length
      );
      for (var i = 0; i < html.length; i += step) {
        log('page-html[' + i + '] ' + html.substring(i, i + step));
      }
      log('page-html-end reason=' + reason + ' len=' + html.length);
    } catch (e) {
      log('page-html-error ' + String(e));
    }
  }

  function addCaptureButton() {
    if (window.__masiroProbeBodyOnly) return;
    if (document.getElementById('masiro-capture-btn')) return;
    var btn = document.createElement('button');
    btn.id = 'masiro-capture-btn';
    btn.type = 'button';
    btn.textContent = '抓取当前页（调试）';
    btn.setAttribute(
      'style',
      'position:fixed;right:12px;bottom:84px;z-index:2147483647;' +
      'padding:10px 14px;border:0;border-radius:20px;' +
      'background:#1976d2;color:#fff;font-size:14px;' +
      'box-shadow:0 3px 10px rgba(0,0,0,.35);'
    );
    btn.addEventListener('click', function (event) {
      event.preventDefault();
      event.stopPropagation();
      dumpPage('manual');
    }, true);
    document.body.appendChild(btn);
  }

  function onReady() {
    log('page-probe-ready url=' + location.href + ' title=' + document.title);
    addCaptureButton();
    setTimeout(function () { dumpPage('load'); }, 1200);
  }

  window.addEventListener('hashchange', function () {
    setTimeout(function () { dumpPage('hashchange'); }, 900);
  });
  window.addEventListener('popstate', function () {
    setTimeout(function () { dumpPage('popstate'); }, 900);
  });

  if (document.readyState === 'complete') {
    onReady();
  } else {
    window.addEventListener('load', onReady);
  }
})();
''';

/// 抓包中心使用的轻量模式：只导出 body、不添加浮动“抓取当前页”按钮。
/// 表单、链接、脚本地址、XHR 仍会正常记录，主要减少重复导出和日志体积。
const String pageCaptureProbeScript =
    'window.__masiroProbeBodyOnly = true;\n$profileProbeScript';
