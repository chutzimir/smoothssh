/// A server host key the user has chosen to trust, like a line of OpenSSH's
/// known_hosts file.
class KnownHost {
  final String host;
  final int port;

  /// The host key algorithm, for example `ssh-ed25519`.
  final String keyType;

  /// The OpenSSH-style fingerprint, `SHA256:<base64>`, as `ssh-keygen -l`
  /// prints it.
  final String fingerprint;

  final DateTime addedAt;

  KnownHost({
    required this.host,
    required this.port,
    required this.keyType,
    required this.fingerprint,
    required this.addedAt,
  });

  /// The key hosts are stored under. Host names are case-insensitive, and the
  /// same host can run different servers, with different keys, on other ports.
  static String keyFor(String host, int port) => '${host.trim().toLowerCase()}:$port';

  String get key => keyFor(host, port);

  /// The host as OpenSSH writes it: `[host]:port` unless the port is 22.
  String get displayName => port == 22 ? host : '[$host]:$port';

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'keyType': keyType,
    'fingerprint': fingerprint,
    'addedAt': addedAt.toIso8601String(),
  };

  factory KnownHost.fromJson(Map<String, dynamic> json) => KnownHost(
    host: json['host'],
    port: json['port'] ?? 22,
    keyType: json['keyType'],
    fingerprint: json['fingerprint'],
    addedAt: DateTime.tryParse(json['addedAt'] ?? '') ?? DateTime.now(),
  );
}
