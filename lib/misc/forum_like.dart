/// 论坛帖子点赞/取消点赞接口路径。
///
/// [like] 表示目标状态：true 点赞、false 取消点赞。
String forumPostThumbUpPath({required bool like}) =>
    like ? 'admin/doThumbUp' : 'admin/cancelThumbUp';
