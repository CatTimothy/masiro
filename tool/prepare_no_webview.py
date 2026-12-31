#!/usr/bin/env python3
"""把当前工作副本裁成无 WebView 版本。

只改 CI/构建工作副本，不提交到仓库。步骤：
  - 用 tool/no_webview 下的替代登录/网页页覆盖原实现；
  - 删除依赖 WebView 的登录实现；
  - 从 pubspec.yaml 移除 WebView 依赖并加入外部浏览器登录所需的 puppeteer。
"""

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent
OVERLAY = ROOT / 'tool' / 'no_webview'

COPY = {
    'login_screen.dart.tmpl': 'lib/ui/screens/login/login_screen.dart',
    'web_view_screen.dart.tmpl': 'lib/ui/screens/web_view/web_view_screen.dart',
    'webview_cookies.dart.tmpl': 'lib/misc/webview_cookies.dart',
    'chrome.dart.tmpl': 'lib/misc/chrome.dart',
    'cloudflare_verify_screen.dart.tmpl':
        'lib/ui/screens/cloudflare/cloudflare_verify_screen.dart',
    'home_sections_webview.dart.tmpl': 'lib/data/repository/home_sections_webview.dart',
}

DELETE = [
    'lib/ui/screens/login/native_login_screen.dart',
    'lib/ui/screens/login/login_browser.dart',
    'lib/ui/screens/login/webview_login_screen.dart',
]

WEBVIEW_IMPORT = re.compile(r'''(?m)^\s*(?:import|export)\s+['"]package:webview_''')


def uncovered_webview_files() -> list[str]:
    """引用了 WebView 插件、却没有替代文件的源码；有的话无 WebView 版无法编译。"""
    covered = {*COPY.values(), *DELETE}
    return [
        path
        for path in (
            file.relative_to(ROOT).as_posix()
            for file in sorted((ROOT / 'lib').rglob('*.dart'))
            if WEBVIEW_IMPORT.search(file.read_text(encoding='utf-8'))
        )
        if path not in covered
    ]


def main() -> None:
    missing = uncovered_webview_files()
    if missing:
        raise RuntimeError(
            'no-webview build has no replacement for: ' + ', '.join(missing)
        )
    for source_name, target in COPY.items():
        source = OVERLAY / source_name
        if not source.exists():
            raise FileNotFoundError(source)
        (ROOT / target).write_text(source.read_text(encoding='utf-8'), encoding='utf-8')
        print(f'copied {source_name} -> {target}')

    for target in DELETE:
        path = ROOT / target
        if path.exists():
            path.unlink()
            print(f'removed {target}')

    pubspec = ROOT / 'pubspec.yaml'
    text = pubspec.read_text(encoding='utf-8')
    for name in ('webview_flutter', 'webview_cef', 'webview_flutter_android'):
        text = re.sub(rf'(?m)^  {re.escape(name)}:\s*.*\n', '', text)
    text = re.sub(
        r'(?ms)^  # 固定在具体 commit：.*?^  webview_cookie_manager:\n(?:^    [^\n]*\n)+',
        '',
        text,
    )
    text = re.sub(
        r'(?ms)^  # 用本地 fork 给 webview_cef.*?^  webview_cef:\n(?:^    [^\n]*\n)+',
        '',
        text,
    )
    for name in ('webview_flutter', 'webview_cef', 'webview_flutter_android',
                 'webview_cookie_manager'):
        if f'\n  {name}:' in text:
            raise RuntimeError(f'no-webview pubspec still contains {name}')
    if 'generate: true' not in text or '\nflutter:\n' not in text:
        raise RuntimeError('no-webview pubspec lost flutter: generate section')
    if '\n  puppeteer:' not in text:
        text = text.replace(
            'dependencies:\n',
            'dependencies:\n  puppeteer: 3.12.0\n',
            1,
        )
    pubspec.write_text(text, encoding='utf-8')
    print('updated pubspec.yaml for no-webview build')


if __name__ == '__main__':
    main()
