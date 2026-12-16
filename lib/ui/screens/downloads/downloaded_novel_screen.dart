import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/offline_download.dart';
import 'package:masiro/misc/router.dart';

/// 已下载小说的章节列表：只列离线章节，点开直接进阅读页。
class DownloadedNovelScreen extends StatelessWidget {
  final int novelId;

  const DownloadedNovelScreen({super.key, required this.novelId});

  @override
  Widget build(BuildContext context) {
    final manager = OfflineDownloadManager.instance;
    return AnimatedBuilder(
      animation: manager,
      builder: (context, _) {
        final task = manager.taskForNovel(novelId);
        if (task == null) {
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: const Text('已下载'),
            ),
            body: const Center(child: Text('没有找到下载记录')),
          );
        }
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            title: Text(
              task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          body: task.chapterIds.isEmpty
              ? const Center(child: Text('还没有下载章节'))
              : ListView.builder(
                  itemCount: task.chapterIds.length,
                  itemBuilder: (context, index) {
                    final chapterId = task.chapterIds[index];
                    final completed =
                        task.completedChapterIds.contains(chapterId);
                    final includeImages = task.chapterModes[chapterId] ?? false;
                    final title =
                        task.chapterTitles[chapterId] ?? '章节 $chapterId';
                    return ListTile(
                      leading: Icon(
                        completed
                            ? Icons.menu_book_rounded
                            : Icons.downloading_rounded,
                      ),
                      title: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        completed
                            ? (includeImages ? '文字+图' : '仅文字')
                            : '未下载',
                      ),
                      onTap: completed
                          ? () => context.push(
                                RoutePath.reader,
                                extra: {
                                  'novelId': novelId,
                                  'chapterId': chapterId,
                                },
                              )
                          : null,
                    );
                  },
                ),
        );
      },
    );
  }
}
