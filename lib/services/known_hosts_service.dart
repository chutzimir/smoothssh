import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/known_host.dart';

/// How a host key presented by a server compares with the one on record.
enum HostKeyStatus {
  /// It matches the key on record.
  trusted,

  /// There is no key on record for this host and port.
  unknown,

  /// A different key is on record: the server was reinstalled or its keys
  /// regenerated, or someone is intercepting the connection.
  changed,
}

/// The outcome of checking a server's host key, with what the user needs to
/// see to decide whether to trust it.
class HostKeyCheck {
  final String host;
  final int port;
  final String keyType;
  final String fingerprint;
  final HostKeyStatus status;

  /// The key on record, when [status] is [HostKeyStatus.changed] or
  /// [HostKeyStatus.trusted].
  final KnownHost? known;

  HostKeyCheck({
    required this.host,
    required this.port,
    required this.keyType,
    required this.fingerprint,
    required this.status,
    this.known,
  });

  /// Compares a presented key with the one on record, if any.
  ///
  /// A key of another type counts as changed: dartssh2 picks the type from a
  /// fixed preference order, so the server offering a different one means it
  /// lost the old key, or is not the same server.
  factory HostKeyCheck.compare({
    required String host,
    required int port,
    required String keyType,
    required String fingerprint,
    KnownHost? known,
  }) {
    final HostKeyStatus status;
    if (known == null) {
      status = HostKeyStatus.unknown;
    } else if (known.keyType == keyType && known.fingerprint == fingerprint) {
      status = HostKeyStatus.trusted;
    } else {
      status = HostKeyStatus.changed;
    }
    return HostKeyCheck(
      host: host,
      port: port,
      keyType: keyType,
      fingerprint: fingerprint,
      status: status,
      known: known,
    );
  }
}

/// Stores the host keys the user has trusted, one per host and port.
class KnownHostsService {
  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );

  final String _key = 'smooth_ssh_known_hosts';

  Future<List<KnownHost>> getKnownHosts() async {
    final data = await _storage.read(key: _key);
    if (data == null) return [];

    try {
      final List<dynamic> decoded = jsonDecode(data);
      return decoded.map((e) => KnownHost.fromJson(e)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<KnownHost?> lookup(String host, int port) async {
    final key = KnownHost.keyFor(host, port);
    for (final h in await getKnownHosts()) {
      if (h.key == key) return h;
    }
    return null;
  }

  Future<HostKeyCheck> check(String host, int port, String keyType, String fingerprint) async {
    return HostKeyCheck.compare(
      host: host,
      port: port,
      keyType: keyType,
      fingerprint: fingerprint,
      known: await lookup(host, port),
    );
  }

  /// Records [host] as trusted, replacing any key on record for its host and
  /// port.
  Future<void> trust(KnownHost host) async {
    final all = await getKnownHosts();
    all.removeWhere((h) => h.key == host.key);
    all.add(host);
    await _write(all);
  }

  Future<void> forget(String host, int port) async {
    final key = KnownHost.keyFor(host, port);
    final all = await getKnownHosts();
    all.removeWhere((h) => h.key == key);
    await _write(all);
  }

  Future<void> _write(List<KnownHost> all) =>
      _storage.write(key: _key, value: jsonEncode(all.map((e) => e.toJson()).toList()));
}
