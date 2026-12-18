import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/database/entity/app_configuration_entity.dart';
import 'package:masiro/data/database/json/json_store.dart';
import 'package:masiro/data/sync/sync_events.dart';
import 'package:masiro/data/sync/sync_types.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/platform.dart';

@lazySingleton
class AppConfigurationDao {
  Isar get _isar => getIt<Isar>();

  JsonStore get _json => JsonStore.instance;

  Future<AppConfigurationEntity?> getAppConfiguration() async {
    if (isOhos) {
      return _json.getAppConfiguration();
    }
    return _isar.appConfigurationEntitys.where().limit(1).findFirst();
  }

  Future<Id> putAppConfiguration(
    AppConfigurationEntity appConfiguration,
  ) async {
    if (isOhos) {
      final id = await _json.putAppConfiguration(appConfiguration);
      _notifyChanged();
      return id;
    }
    final configuration = await getAppConfiguration();
    final id = await _isar.writeTxn(() async {
      return _isar.appConfigurationEntitys.put(
        appConfiguration.copyWith(
          id: configuration?.id ?? appConfiguration.id,
        ),
      );
    });
    _notifyChanged();
    return id;
  }

  void _notifyChanged() {
    SyncEvents.instance.categoryChanged(SyncCategory.appSettings);
    SyncEvents.instance.categoryChanged(SyncCategory.readerSettings);
  }

  Future<Id> updateDbVersion(int dbVersion) async {
    final configuration = await getAppConfiguration();
    if (configuration == null) {
      throw Exception('''There is no app configuration to update.''');
    }

    if (isOhos) {
      return _json.putAppConfiguration(
        configuration.copyWith(dbVersion: dbVersion),
      );
    }

    return _isar.writeTxn(() async {
      return _isar.appConfigurationEntitys.put(
        configuration.copyWith(dbVersion: dbVersion),
      );
    });
  }
}
