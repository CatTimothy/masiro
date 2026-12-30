import 'package:flutter/material.dart';
import 'package:masiro/data/network/failure_mapper.dart';
import 'package:masiro/data/repository/masiro_repository.dart';
import 'package:masiro/data/repository/model/user_center.dart';
import 'package:masiro/data/repository/profile_repository.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/failure_message.dart';
import 'package:masiro/misc/image_cache.dart';
import 'package:masiro/misc/profile_image_picker.dart';
import 'package:masiro/misc/sign_in_notifier.dart';
import 'package:masiro/misc/url.dart';
import 'package:masiro/ui/screens/user/avatar_crop_screen.dart';
import 'package:masiro/ui/widgets/cached_image.dart';
import 'package:masiro/ui/widgets/keyboard_control.dart';
import 'package:masiro/ui/widgets/loading_indicator.dart';

bool _isChinese(BuildContext context) =>
    Localizations.localeOf(context).languageCode.startsWith('zh');

String _localized(
  BuildContext context, {
  required String zh,
  required String en,
}) =>
    _isChinese(context) ? zh : en;

/// 个人设置。站点设置页只有头像可改，用户名和名称只读展示。
class UserSettingsScreen extends StatefulWidget {
  const UserSettingsScreen({super.key});

  @override
  State<UserSettingsScreen> createState() => _UserSettingsScreenState();
}

class _UserSettingsScreenState extends State<UserSettingsScreen> {
  UserSettings? _settings;
  CroppedAvatarImage? _avatar;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await getIt<MasiroRepository>().getUserSettings();
      if (!mounted) {
        return;
      }
      setState(() {
        _settings = settings;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = toFailure(error).localizedMessage(context.localizations());
      });
    }
  }

  Future<void> _pickAvatar() async {
    if (_saving) {
      return;
    }
    final bytes = await pickProfileImageBytes();
    if (bytes == null || !mounted) {
      return;
    }
    final cropped = await Navigator.of(context).push<CroppedAvatarImage>(
      MaterialPageRoute<CroppedAvatarImage>(
        builder: (_) => AvatarCropScreen(imageBytes: bytes),
      ),
    );
    if (cropped == null || !mounted) {
      return;
    }
    setState(() {
      _avatar = cropped;
      _error = null;
    });
  }

  Future<void> _save() async {
    final settings = _settings;
    final avatar = _avatar;
    if (_saving || settings == null || avatar == null) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repository = getIt<MasiroRepository>();
      final upload = await repository.uploadUserAvatar(
        bytes: avatar.bytes,
        width: avatar.width,
        height: avatar.height,
        csrfToken: settings.csrfToken,
        previousUrl: settings.previousUrl,
      );
      if (!mounted) {
        return;
      }
      if (!upload.ok || upload.url == null) {
        setState(() {
          _saving = false;
          _error = upload.msg ??
              _localized(
                context,
                zh: '头像上传失败，请重试',
                en: 'Could not upload the avatar. Please try again.',
              );
        });
        return;
      }
      final update = await repository.updateUserAvatar(
        avatar: upload.url!,
        csrfToken: settings.csrfToken,
        previousUrl: settings.previousUrl,
      );
      if (!mounted) {
        return;
      }
      if (!update.ok) {
        setState(() {
          _saving = false;
          _error = update.msg ??
              _localized(
                context,
                zh: '头像保存失败，请重试',
                en: 'Could not save the avatar. Please try again.',
              );
        });
        return;
      }
      try {
        await getIt<ProfileRepository>().refreshProfile();
      } catch (_) {
        // 服务端已经确认头像保存成功，资料缓存刷新失败不阻断这次修改。
      }
      notifyProfileUpdated();
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = toFailure(error).localizedMessage(context.localizations());
      });
    }
  }

  Widget _avatarPreview(UserSettings settings) {
    final image = _avatar;
    final preview = image != null
        ? ClipOval(
            child: Image.memory(
              image.bytes,
              width: 128,
              height: 128,
              fit: BoxFit.cover,
            ),
          )
        : ClipOval(
            child: CachedImage(
              width: 128,
              height: 128,
              url: (settings.avatar.isEmpty
                      ? MasiroUrl.defaultAvatar
                      : settings.avatar)
                  .toUrl(),
              fit: BoxFit.cover,
              cacheKind: ImageCacheKind.avatar,
            ),
          );
    return KeyboardControl(
      onActivate: _saving ? null : _pickAvatar,
      child: GestureDetector(
        onTap: _saving ? null : _pickAvatar,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            preview,
            Positioned(
              right: -2,
              bottom: -2,
              child: CircleAvatar(
                radius: 20,
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: Icon(
                  Icons.photo_camera_outlined,
                  color: Theme.of(context).colorScheme.onPrimary,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _readOnlyField({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Text(
        value.isEmpty ? '-' : value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(_localized(context, zh: '个人设置', en: 'Profile settings')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: AppLoadingIndicator())
            : _error != null && settings == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _load,
                            child: Text(
                              _localized(context, zh: '重试', en: 'Retry'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    children: [
                      Text(
                        _localized(
                          context,
                          zh: '用户名和名称由站点控制，App 目前只能修改头像。',
                          en:
                              'Username and name are managed by the site. The app can currently only change your avatar.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: Column(
                          children: [
                            _avatarPreview(settings!),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: _saving ? null : _pickAvatar,
                              icon: const Icon(Icons.edit_outlined),
                              label: Text(
                                _localized(
                                  context,
                                  zh: '更换头像',
                                  en: 'Change avatar',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      _readOnlyField(
                        label: _localized(context, zh: '用户名', en: 'Username'),
                        value: settings.username,
                        icon: Icons.person_outline_rounded,
                      ),
                      const SizedBox(height: 14),
                      _readOnlyField(
                        label: _localized(context, zh: '名称', en: 'Name'),
                        value: settings.name,
                        icon: Icons.badge_outlined,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 22),
                      FilledButton.icon(
                        onPressed:
                            _saving || _avatar == null ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: AppLoadingIndicator(strokeWidth: 2.5),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(
                          _saving
                              ? _localized(context, zh: '保存中…', en: 'Saving…')
                              : _localized(context, zh: '提交', en: 'Submit'),
                        ),
                      ),
                      if (_avatar == null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _localized(
                            context,
                            zh: '先选择并裁剪新头像，再点击提交。',
                            en: 'Pick and crop a new avatar before submitting.',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
      ),
    );
  }
}
