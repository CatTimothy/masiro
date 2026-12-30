import 'package:masiro/data/repository/model/failure.dart';
import 'package:masiro/l10n/app_localizations.dart';

/// 把 [Failure] 渲染成当前语言的用户文案。
///
/// 所有面向用户的错误提示都必须经过这里，禁止把 `e.toString()` 直接展示。
extension FailureMessage on Failure {
  String localizedMessage(AppLocalizations localizations) {
    switch (type) {
      case FailureType.network:
        return localizations.errorNetwork;
      case FailureType.timeout:
        return localizations.errorTimeout;
      case FailureType.unauthorized:
        return localizations.errorUnauthorized;
      case FailureType.forbidden:
        return localizations.errorForbidden;
      case FailureType.cloudflareChallenge:
        return localizations.errorCloudflareChallenge;
      case FailureType.notFound:
        return localizations.errorNotFound;
      case FailureType.server:
        return localizations.errorServer;
      case FailureType.parse:
        return localizations.errorParse;
      case FailureType.unknown:
        return localizations.errorUnknown;
    }
  }
}
