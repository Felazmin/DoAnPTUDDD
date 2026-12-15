import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class PushInstallation {
  PushInstallation({
    required this.id,
    required this.secret,
    this.owner,
    this.binding,
    this.releasePending,
  });
  factory PushInstallation.fresh() => PushInstallation(
    id: const Uuid().v4(),
    secret: List.generate(
      32,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join(),
  );
  factory PushInstallation.fromJson(Map<String, dynamic> j) => PushInstallation(
    id: j['id'] as String,
    secret: j['secret'] as String,
    owner: j['owner'] as String?,
    binding: j['binding'] as String?,
    releasePending: j['releasePending'] as String?,
  );
  final String id, secret;
  String? owner, binding, releasePending;
  Map<String, dynamic> toJson() => {
    'id': id,
    'secret': secret,
    'owner': owner,
    'binding': binding,
    'releasePending': releasePending,
  };
}

abstract interface class PushDeviceStore {
  Future<PushInstallation?> read();
  Future<void> save(PushInstallation installation);
}

class SecurePushDeviceStore implements PushDeviceStore {
  static const _key = 'sportmatch_push_installation_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  @override
  Future<PushInstallation?> read() async {
    final raw = await _storage.read(key: _key);
    return raw == null
        ? null
        : PushInstallation.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map),
          );
  }

  @override
  Future<void> save(PushInstallation i) =>
      _storage.write(key: _key, value: jsonEncode(i.toJson()));
}

class PushTap {
  const PushTap(this.noticeId, this.bindingId);
  final String noticeId, bindingId;
  static PushTap? parse(Map<String, dynamic> data) {
    final notice = data['noticeId'], binding = data['bindingId'];
    final uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return data['kind'] == 'sportmatch_notice' &&
            notice is String &&
            binding is String &&
            uuid.hasMatch(notice) &&
            uuid.hasMatch(binding)
        ? PushTap(notice, binding)
        : null;
  }

  Map<String, dynamic> toJson() => {
    'kind': 'sportmatch_notice',
    'noticeId': noticeId,
    'bindingId': bindingId,
  };
}

abstract interface class PushDeviceGateway {
  bool get supported;
  String? get projectId;
  Future<bool> initialize({
    required void Function() tokenChanged,
    required void Function(PushTap) foreground,
    required void Function(PushTap) opened,
  });
  Future<bool> permission({bool request = false});
  Future<String?> token();
  Future<void> forgetToken();
  Future<void> show(PushTap message);
  Future<void> clearDisplayed();
  Future<void> dispose();
}
