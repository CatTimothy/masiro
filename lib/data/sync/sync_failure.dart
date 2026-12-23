import 'package:masiro/data/sync/webdav_client.dart';

enum SyncFailureKind {
  notConfigured,
  auth,
  forbidden,
  notFound,
  conflict,
  methodNotAllowed,
  insufficientStorage,
  timeout,
  network,
  protocol,
  server,
  canceled,
  password,
  format,
  unknown,
}

SyncFailureKind? syncFailureKindFromName(String? name) {
  if (name == null) {
    return null;
  }
  for (final kind in SyncFailureKind.values) {
    if (kind.name == name) {
      return kind;
    }
  }
  return null;
}

class SyncFailure {
  const SyncFailure({
    required this.kind,
    required this.message,
    required this.time,
  });

  final SyncFailureKind kind;
  final String message;
  final DateTime time;

  factory SyncFailure.fromWebDav(WebDavException error, DateTime time) {
    final kind = switch (error.kind) {
      WebDavFailureKind.invalidConfig => SyncFailureKind.notConfigured,
      WebDavFailureKind.auth => SyncFailureKind.auth,
      WebDavFailureKind.forbidden => SyncFailureKind.forbidden,
      WebDavFailureKind.notFound => SyncFailureKind.notFound,
      WebDavFailureKind.conflict => SyncFailureKind.conflict,
      WebDavFailureKind.methodNotAllowed => SyncFailureKind.methodNotAllowed,
      WebDavFailureKind.insufficientStorage =>
        SyncFailureKind.insufficientStorage,
      WebDavFailureKind.timeout => SyncFailureKind.timeout,
      WebDavFailureKind.network => SyncFailureKind.network,
      WebDavFailureKind.protocol => SyncFailureKind.protocol,
      WebDavFailureKind.server => SyncFailureKind.server,
      WebDavFailureKind.canceled => SyncFailureKind.canceled,
      WebDavFailureKind.unknown => SyncFailureKind.unknown,
    };
    return SyncFailure(kind: kind, message: error.message, time: time);
  }

  factory SyncFailure.unknown(Object error, DateTime time) {
    return SyncFailure(
      kind: SyncFailureKind.unknown,
      message: '$error',
      time: time,
    );
  }
}
