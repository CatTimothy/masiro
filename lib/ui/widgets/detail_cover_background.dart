import 'package:flutter/material.dart';
import 'package:masiro/misc/motion.dart';
import 'package:masiro/ui/widgets/cached_image.dart';

/// 详情页背景：每次进入页面，等图片首帧和路由转场都就绪后淡入。
class DetailCoverBackground extends StatefulWidget {
  const DetailCoverBackground({
    super.key,
    required this.url,
  });

  final String url;

  @override
  State<DetailCoverBackground> createState() => _DetailCoverBackgroundState();
}

class _DetailCoverBackgroundState extends State<DetailCoverBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _opacity;
  Animation<double>? _routeAnimation;
  bool _imageReady = false;
  bool _routeReady = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = motionDuration(
      context,
      const Duration(milliseconds: 200),
    );
    _listenToRoute();
  }

  @override
  void didUpdateWidget(covariant DetailCoverBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _imageReady = false;
      _started = false;
      _controller.value = 0;
    }
  }

  void _listenToRoute() {
    final animation = ModalRoute.of(context)?.animation;
    if (identical(animation, _routeAnimation)) {
      if (animation == null ||
          animation.status == AnimationStatus.completed ||
          reduceMotionOf(context)) {
        _routeReady = true;
        _maybeStart();
      }
      return;
    }
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _routeAnimation = animation;
    if (animation == null ||
        animation.status == AnimationStatus.completed ||
        reduceMotionOf(context)) {
      _routeReady = true;
      _maybeStart();
      return;
    }
    _routeReady = false;
    animation.addStatusListener(_onRouteStatus);
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeReady = true;
      _maybeStart();
    }
  }

  void _onFirstFrame() {
    if (!mounted || _imageReady) {
      return;
    }
    _imageReady = true;
    _maybeStart();
  }

  void _maybeStart() {
    if (_started || !_imageReady || !_routeReady) {
      return;
    }
    _started = true;
    if (_controller.duration == Duration.zero) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF1E1E1E)),
        FadeTransition(
          opacity: _opacity,
          child: CachedImage(
            url: widget.url,
            fit: BoxFit.cover,
            showProgressIndicator: false,
            showErrorPlaceholder: false,
            fadeInDuration: Duration.zero,
            onFirstFrame: _onFirstFrame,
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.45),
                Colors.black.withValues(alpha: 0.55),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
