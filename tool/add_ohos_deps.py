"""在鸿蒙构建前把 OHOS 平台实现补进 pubspec。

为什么不用 `flutter pub add`：本仓库的 pubspec 使用了 YAML 锚点
（`isar: *isar_version`），pub 的 yaml_edit 不支持别名，会直接崩溃。
这里改为纯文本插入，只影响 CI 的工作副本，不会提交。

用法：
    python3 tool/add_ohos_deps.py [--without-webview]
"""

import sys

DEPENDENCIES = [
    ('path_provider_ohos', '^2.2.1'),
    ('shared_preferences_ohos', '^2.2.0'),
    ('url_launcher_ohos', '^6.3.0'),
    ('webview_flutter_ohos', '^3.15.0'),
]


def add(name: str, constraint: str) -> bool:
    path = 'pubspec.yaml'
    text = open(path, encoding='utf-8').read()
    if f'\n  {name}:' in text:
        return False
    text = text.replace(
        'dependencies:\n',
        f'dependencies:\n  {name}: {constraint}\n',
        1,
    )
    open(path, 'w', encoding='utf-8').write(text)
    return True


def main() -> None:
    skip_webview = '--without-webview' in sys.argv
    for name, constraint in DEPENDENCIES:
        if skip_webview and name == 'webview_flutter_ohos':
            continue
        if add(name, constraint):
            print(f'added {name}: {constraint}')


if __name__ == '__main__':
    main()
