import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:masiro/misc/platform.dart';

class CachedImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;

  const CachedImage({
    super.key,
    required this.url,
    required this.width,
    required this.height,
    this.fit,
  });

  @override
  Widget build(BuildContext context) {
    // 鸿蒙没有 sqflite，flutter_cache_manager 无法建缓存库；直接走网络图片，
    // 否则阅读页里的插图会让整页加载失败。
    if (isOhos) {
      return Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        loadingBuilder: (context, child, progress) {
          if (progress == null) {
            return child;
          }
          return Container(
            color: Colors.black45,
            child: Center(
              child: SizedBox(
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  value: progress.expectedTotalBytes == null
                      ? null
                      : progress.cumulativeBytesLoaded /
                            progress.expectedTotalBytes!,
                ),
              ),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return Container(
            width: width,
            height: height,
            color: Colors.black45,
            child: const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.white54),
            ),
          );
        },
      );
    }
    return CachedNetworkImage(
      width: width,
      height: height,
      imageUrl: url,
      fit: fit,
      progressIndicatorBuilder: (context, url, progress) {
        return Container(
          color: Colors.black45,
          child: Center(
            child: SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(
                value: progress.progress,
              ),
            ),
          ),
        );
      },
      errorWidget: (context, url, error) {
        return Container(
          color: Colors.black45,
          child: const Center(
            child: Icon(Icons.error),
          ),
        );
      },
    );
  }
}
