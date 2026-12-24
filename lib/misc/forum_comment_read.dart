/// 论坛帖子评论的 `read` 参数。
///
/// 站点 JS 的切换逻辑：全部评论是 `read=1`，只看楼主是 `read=2`。
int postCommentReadParam({required bool onlyAuthor}) => onlyAuthor ? 2 : 1;
