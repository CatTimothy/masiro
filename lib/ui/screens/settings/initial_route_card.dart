import 'package:flutter/material.dart';
import 'package:masiro/data/repository/preferences_repository.dart';
import 'package:masiro/misc/context.dart';
import 'package:masiro/misc/toast.dart';

/// 选择应用启动后落在哪个页面。写进 SharedPreferences，下次启动生效。
class InitialRouteCard extends StatefulWidget {
  const InitialRouteCard({super.key});

  @override
  State<InitialRouteCard> createState() => _InitialRouteCardState();
}

class _InitialRouteCardState extends State<InitialRouteCard> {
  String _initialRoute = InitialRouteOptions.defaultValue;

  @override
  void initState() {
    super.initState();
    _initialRoute = PreferencesRepository().initialRoute;
  }

  @override
  Widget build(BuildContext context) {
    final localizations = context.localizations();

    return Card(
      clipBehavior: Clip.hardEdge,
      child: ListTile(
        leading: const Icon(Icons.start_rounded),
        title: Text(localizations.initialPage),
        subtitle: Text(_labelOf(context, _initialRoute)),
        onTap: _pick,
      ),
    );
  }

  Future<void> _pick() async {
    final localizations = context.localizations();
    final selected = await showDialog<String>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: Text(localizations.initialPage),
          children: [
            for (final route in InitialRouteOptions.all)
              ListTile(
                title: Text(_labelOf(context, route)),
                trailing: route == _initialRoute
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop(route),
              ),
          ],
        );
      },
    );
    if (selected == null) {
      return;
    }
    await PreferencesRepository().setInitialRoute(selected);
    if (!mounted) {
      return;
    }
    setState(() => _initialRoute = selected);
    localizations.initialPageHint.toast();
  }

  String _labelOf(BuildContext context, String route) {
    final localizations = context.localizations();
    return switch (route) {
      InitialRouteOptions.home => localizations.home,
      InitialRouteOptions.more => localizations.more,
      _ => localizations.favorites,
    };
  }
}
