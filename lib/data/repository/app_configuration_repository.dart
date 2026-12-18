import 'package:flutter/material.dart';
import 'package:injectable/injectable.dart';
import 'package:isar/isar.dart';
import 'package:masiro/data/database/dao/app_configuration_dao.dart';
import 'package:masiro/data/repository/adapter/app_configuration_entity_adapter.dart';
import 'package:masiro/data/repository/model/app_configuration.dart';
import 'package:masiro/di/get_it.dart';
import 'package:masiro/misc/constant.dart';

@lazySingleton
class AppConfigurationRepository {
  final _appConfigurationDao = getIt<AppConfigurationDao>();

  Future<AppConfiguration> getAppConfiguration() async {
    final config = await _appConfigurationDao.getAppConfiguration();
    // 正常情况下启动迁移会写入默认配置；但鸿蒙首次启动、或 JSON 文件写入失败时
    // 仍可能为空，这里返回默认值，避免 `!` 抛异常把整页打成「未知错误」。
    if (config == null) {
      return const AppConfiguration(
        id: 0,
        dbVersion: 0,
        themeMode: ThemeMode.system,
        themeColor: defaultThemeColor,
        fontSize: defaultFontSize,
      );
    }
    return appConfigurationEntityToModel(config);
  }

  Future<Id> putAppConfiguration(
    AppConfiguration appConfiguration,
  ) async {
    final entity = appConfigurationToEntity(appConfiguration);
    return _appConfigurationDao.putAppConfiguration(entity);
  }

  Future<Id> setThemeColor(int themeColor) async {
    final config = await getAppConfiguration();
    final nextConfig = config.copyWith(themeColor: themeColor);
    return putAppConfiguration(nextConfig);
  }

  Future<Id> setThemeMode(ThemeMode themeMode) async {
    final config = await getAppConfiguration();
    final nextConfig = config.copyWith(themeMode: themeMode);
    return putAppConfiguration(nextConfig);
  }
}
