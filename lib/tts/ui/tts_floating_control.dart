import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:masiro/tts/reader_tts_service.dart';
import 'package:masiro/tts/tts_log.dart';
import 'package:masiro/tts/ui/tts_overlay_controller.dart';

/// App 内听书悬浮控制条。使用真正的 ReaderTtsService 状态，不依赖某个阅读页。
class TtsFloatingControl extends StatefulWidget {
  const TtsFloatingControl({super.key, this.backgroundOnly = false});

  /// true：只在阅读页不可见且开启“退出后继续播放”时显示。
  final bool backgroundOnly;

  @override
  State<TtsFloatingControl> createState() => _TtsFloatingControlState();
}

class _TtsFloatingControlState extends State<TtsFloatingControl> {
  Offset? _offset;
  bool? _lastShown;

  @override
  Widget build(BuildContext context) {
    final service = ReaderTtsService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        service,
        TtsOverlayController.style,
        TtsOverlayController.mode,
      ]),
      builder: (context, _) {
        final mode = TtsOverlayController.mode.value;
        final show = service.isActive &&
            (widget.backgroundOnly
                ? mode == TtsOverlayMode.background
                : mode == TtsOverlayMode.reader);
        if (_lastShown != show) {
          _lastShown = show;
          TtsLog.i(
            'overlay background=${widget.backgroundOnly} show=$show '
            'mode=${mode.name} '
            'active=${service.isActive} '
            'continue=${service.playAfterLeavingReader}',
          );
        }
        if (!show) {
          return const SizedBox.shrink();
        }
        final overlayStyle = TtsOverlayController.style.value;
        final media = MediaQuery.of(context);
        final size = media.size;
        const width = 204.0;
        const height = 52.0;
        final fallback = Offset(
          size.width - width - 12,
          size.height - height - media.padding.bottom - 92,
        );
        final raw = _offset ?? fallback;
        final position = Offset(
          raw.dx
              .clamp(
                8.0,
                (size.width - width - 8).clamp(8.0, double.infinity),
              )
              .toDouble(),
          raw.dy
              .clamp(
                media.padding.top + 8,
                (size.height - height - media.padding.bottom - 8)
                    .clamp(media.padding.top + 8, double.infinity),
              )
              .toDouble(),
        );
        return Stack(
          children: [
            Positioned(
              left: position.dx,
              top: position.dy,
              child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (details) {
              final current = _offset ?? position;
              setState(() {
                _offset = current + details.delta;
              });
            },
            child: Material(
              elevation: 6,
              color: overlayStyle.backgroundColor,
              borderRadius: BorderRadius.circular(26),
              child: IconTheme(
                data: IconThemeData(color: overlayStyle.foregroundColor),
                child: SizedBox(
                width: width,
                height: height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                    _controlButton(
                      icon: service.isPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      tooltip: service.isPaused ? '继续播放' : '暂停',
                      onPressed: service.isPaused
                          ? service.resume
                          : service.pause,
                    ),
                    _controlButton(
                      icon: Icons.remove_rounded,
                      tooltip: '减速',
                      onPressed: () =>
                          service.setRate(service.rate - 0.1),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        '${service.rate.toStringAsFixed(1)}×',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: overlayStyle.foregroundColor,
                        ),
                      ),
                    ),
                    _controlButton(
                      icon: Icons.add_rounded,
                      tooltip: '加速',
                      onPressed: () =>
                          service.setRate(service.rate + 0.1),
                    ),
                    _controlButton(
                      icon: Icons.stop_rounded,
                      tooltip: '停止听书',
                      onPressed: service.stop,
                    ),
                    ],
                  ),
                ),
              ),
              ),
            ),
          ),
        ),
          ],
        );
      },
    );
  }

  Widget _controlButton({
    required IconData icon,
    required String tooltip,
    required Future<void> Function() onPressed,
    double iconSize = 20,
  }) {
    return Semantics(
      button: true,
      label: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: InkResponse(
          onTap: () => onPressed(),
          radius: 20,
          hoverColor: Colors.white24,
          child: SizedBox(
            width: 36,
            height: 40,
            child: Center(
              child: Icon(icon, size: iconSize),
            ),
          ),
        ),
      ),
    );
  }
}
