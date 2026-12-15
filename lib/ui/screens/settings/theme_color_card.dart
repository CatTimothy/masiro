import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/bloc/global/app_theme_cubit.dart';
import 'package:masiro/misc/color_compat.dart';
import 'package:masiro/misc/constant.dart';
import 'package:masiro/misc/context.dart';

class ThemeColorCard extends StatelessWidget {
  const ThemeColorCard({super.key});

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return BlocBuilder<AppThemeCubit, AppThemeData>(
      buildWhen: (prev, curr) => prev.themeColor != curr.themeColor,
      builder: (context, state) {
        final themeColor = state.themeColor;
        return Card(
          clipBehavior: Clip.hardEdge,
          child: ListTile(
            leading: const Icon(Icons.palette_rounded),
            title: Text(localizations.themeColor),
            onTap: () => _selectThemeColor(context, themeColor),
          ),
        );
      },
    );
  }

  void _selectThemeColor(BuildContext context, int themeColor) {
    final cubit = context.read<AppThemeCubit>();
    showDialog(
      context: context,
      builder: (context) {
        return _ThemeColorDialog(
          themeColor: themeColor,
          onThemeColorChanged: (color) => cubit.setThemeColor(color),
        );
      },
    );
  }
}

class _ThemeColorDialog extends StatefulWidget {
  final int themeColor;
  final void Function(int) onThemeColorChanged;

  const _ThemeColorDialog({
    required this.themeColor,
    required this.onThemeColorChanged,
  });

  @override
  State<_ThemeColorDialog> createState() => _ThemeColorDialogState();
}

class _ThemeColorDialogState extends State<_ThemeColorDialog> {
  late Color pickerColor;
  late final TextEditingController _hexController;

  /// 每次通过代码输入颜色时自增，用作 ColorPicker 的 key：
  /// 强制它按新颜色重新初始化内部 HSV 状态（否则可能仍停在旧色相）。
  int _pickerEpoch = 0;

  @override
  void initState() {
    super.initState();
    pickerColor = Color(widget.themeColor);
    _hexController = TextEditingController(text: _toHex(widget.themeColor));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  /// 0xFFRRGGBB -> "#RRGGBB"
  String _toHex(int argb) {
    final rgb = argb & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  /// 接受 "#FFFFFF" / "FFFFFF" / "#F80"，非法输入直接忽略。
  void _applyHex(String input) {
    var text = input.trim().replaceAll('#', '');
    if (text.length == 3) {
      text = text.split('').map((char) => '$char$char').join();
    }
    if (text.length != 6) {
      return;
    }
    final rgb = int.tryParse(text, radix: 16);
    if (rgb == null) {
      return;
    }
    final argb = 0xFF000000 | rgb;
    setState(() {
      pickerColor = Color(argb);
      _hexController.text = _toHex(argb);
      _pickerEpoch++;
    });
    widget.onThemeColorChanged(argb);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return AlertDialog(
      title: Text(localizations.themeColor),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      // 横屏/小屏时对话框高度有限，内容必须可滚动，否则色块会溢出对话框。
      content: SingleChildScrollView(
        child: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ColorPicker(
                key: ValueKey<int>(_pickerEpoch),
                color: pickerColor,
                padding: const EdgeInsets.only(top: 16),
                enableShadesSelection: false,
                mainAxisSize: MainAxisSize.min,
                pickersEnabled: const <ColorPickerType, bool>{
                  ColorPickerType.primary: true,
                  ColorPickerType.accent: true,
                  ColorPickerType.wheel: true,
                },
                pickerTypeLabels: {
                  ColorPickerType.primary: localizations.primaryColor,
                  ColorPickerType.accent:
                      Localizations.localeOf(context).languageCode == 'zh'
                          ? '强调色'
                          : 'Accent',
                  ColorPickerType.wheel: localizations.wheelColor,
                },
                onColorChanged: (color) {
                  setState(() => pickerColor = color);
                  widget.onThemeColorChanged(colorToArgb32(color));
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _hexController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: localizations.hexColor,
                  hintText: '#FFFFFF',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.check_rounded),
                    onPressed: () => _applyHex(_hexController.text),
                  ),
                ),
                onSubmitted: _applyHex,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          child: Text(localizations.reset),
          onPressed: () {
            widget.onThemeColorChanged(defaultThemeColor);
            context.pop();
          },
        ),
        TextButton(
          child: Text(localizations.close),
          onPressed: () => context.pop(),
        ),
      ],
    );
  }
}
