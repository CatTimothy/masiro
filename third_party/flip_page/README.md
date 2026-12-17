# flip_page（仅折纸几何参考）

`lib/ui/screens/reader/corner_peel.dart` 中的 `CornerFoldGeometry` 参考了
[flip_page](https://github.com/frisble/flip_page) 的 `FoldGeometry` 折纸数学
（折线、半平面裁剪、反射矩阵），并改写为本项目 PageView 叠加层使用的实现。
本项目没有直接依赖 flip_page 的 Flutter 组件。

原项目版本 0.1.4，MIT License，Copyright (c) 2026 Nicola Mazzocato。
完整许可证见同目录 LICENSE。
