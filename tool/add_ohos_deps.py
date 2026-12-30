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

# git 依赖需要保留多行 YAML，不能走上面的单行约束插入。
GIT_DEPENDENCIES = [
    (
        'just_audio_ohos',
        """  just_audio_ohos:
    git:
      url: https://github.com/ClosedHarmony/just_audio_ohos.git
      ref: 6f251f641aeb5cb4e07e6b6edbb87b5983f4b2d0
""",
    ),
    (
        'audio_service_ohos',
        """  audio_service_ohos:
    path: third_party/audio_service_ohos
""",
    ),
    (
        'flutter_tts_ohos',
        """  flutter_tts_ohos:
    git:
      url: https://atomgit.com/oh-flutter/flutter_tts_ohos.git
      ref: 46703c6056c71737652fa4a104a54bf15935b87f
""",
    ),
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


def add_git(name: str, block: str) -> bool:
    path = 'pubspec.yaml'
    text = open(path, encoding='utf-8').read()
    if f'\n  {name}:' in text:
        return False
    text = text.replace('dependencies:\n', f'dependencies:\n{block}', 1)
    open(path, 'w', encoding='utf-8').write(text)
    return True


def main() -> None:
    skip_webview = '--without-webview' in sys.argv
    for name, constraint in DEPENDENCIES:
        if skip_webview and name == 'webview_flutter_ohos':
            continue
        if add(name, constraint):
            print(f'added {name}: {constraint}')
    for name, block in GIT_DEPENDENCIES:
        if add_git(name, block):
            print(f'added {name}: git')


if __name__ == '__main__':
    main()
