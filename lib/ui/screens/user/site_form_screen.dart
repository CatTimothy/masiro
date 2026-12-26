import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/screens/settings/site_form_view.dart';

/// 全屏站点表单（拍卖新增、申请新增）。
class SiteFormScreen extends StatelessWidget {
  const SiteFormScreen({
    super.key,
    required this.url,
    required this.title,
  });

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SiteFormView(
          url: url,
          submitLabel: context.localizations().submit,
          reloadOnSuccess: false,
          onSaved: () {
            if (context.mounted) {
              context.pop(true);
            }
          },
        ),
      ),
    );
  }
}
