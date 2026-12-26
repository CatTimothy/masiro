import 'package:flutter/material.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/ui/screens/login/webdav_config_dialog.dart';

class WebDavLoginButton extends StatelessWidget {
  const WebDavLoginButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.localizations().webDavSyncTitle,
      icon: const Icon(Icons.cloud_sync_outlined),
      onPressed: () => showWebDavConfigDialog(context),
    );
  }
}
