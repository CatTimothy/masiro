import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/database/entity/app_configuration_entity.dart';
import 'package:masiro/data/database/json/json_store.dart';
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
      return _json.putAppConfiguration(appConfiguration);
    }
    final configuration = await getAppConfiguration();
    return _isar.writeTxn(() async {
      return _isar.appConfigurationEntitys.put(
        appConfiguration.copyWith(
          id: configuration?.id ?? appConfiguration.id,
        ),
      );
    });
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
