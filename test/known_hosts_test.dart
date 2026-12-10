import 'package:flutter_test/flutter_test.dart';
import 'package:smoothssh/models/known_host.dart';
import 'package:smoothssh/services/known_hosts_service.dart';

void main() {
  final known = KnownHost(
    host: 'example.com',
    port: 22,
    keyType: 'ssh-ed25519',
    fingerprint: 'SHA256:AAAA',
    addedAt: DateTime(2026, 1, 1),
  );

  HostKeyStatus statusOf(String type, String fingerprint, KnownHost? k) =>
      HostKeyCheck.compare(host: 'example.com', port: 22, keyType: type, fingerprint: fingerprint, known: k).status;

  group('HostKeyCheck.compare', () {
    test('no key on record is unknown', () {
      expect(statusOf('ssh-ed25519', 'SHA256:AAAA', null), HostKeyStatus.unknown);
    });

    test('same type and fingerprint is trusted', () {
      expect(statusOf('ssh-ed25519', 'SHA256:AAAA', known), HostKeyStatus.trusted);
    });

    test('different fingerprint is changed', () {
      expect(statusOf('ssh-ed25519', 'SHA256:BBBB', known), HostKeyStatus.changed);
    });

    test('different key type is changed', () {
      expect(statusOf('rsa-sha2-512', 'SHA256:AAAA', known), HostKeyStatus.changed);
    });
  });

  group('KnownHost', () {
    test('key ignores host case and whitespace but not port', () {
      expect(KnownHost.keyFor(' Example.COM ', 22), KnownHost.keyFor('example.com', 22));
      expect(KnownHost.keyFor('example.com', 22), isNot(KnownHost.keyFor('example.com', 2222)));
    });

    test('displayName follows OpenSSH', () {
      expect(known.displayName, 'example.com');
      expect(
        KnownHost(host: 'h', port: 2222, keyType: 't', fingerprint: 'f', addedAt: DateTime(2026)).displayName,
        '[h]:2222',
      );
    });

    test('round-trips through JSON', () {
      final copy = KnownHost.fromJson(known.toJson());
      expect(copy.key, known.key);
      expect(copy.keyType, known.keyType);
      expect(copy.fingerprint, known.fingerprint);
      expect(copy.addedAt, known.addedAt);
    });
  });
}
