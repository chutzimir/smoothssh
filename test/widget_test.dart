import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smoothssh/main.dart';
import 'package:smoothssh/models/known_host.dart';
import 'package:smoothssh/services/known_hosts_service.dart';
import 'package:smoothssh/widgets/host_key_dialog.dart';

void main() {
  setUp(() {
    // Tests have no network, and no platform side for secure storage.
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('app starts on the dashboard and lists saved connections', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'smooth_ssh_connections_list': jsonEncode([
        {'id': 'c1', 'label': 'Build Box', 'host': 'build.example.com', 'identityId': 'i1', 'group': 'Work'},
      ]),
    });

    await tester.pumpWidget(const SmoothSSHApp());
    await tester.pumpAndSettle();

    // The dashboard lists groups; a group lists its connections.
    final group = find.text('Work');
    await tester.scrollUntilVisible(group, 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('1 Servers'), findsOneWidget);

    await tester.tap(group);
    await tester.pumpAndSettle();
    expect(find.text('Build Box'), findsOneWidget);
    expect(find.text('build.example.com'), findsOneWidget);
  });

  group('host key dialog', () {
    HostKeyCheck check(KnownHost? known) => HostKeyCheck.compare(
          host: 'example.com',
          port: 22,
          keyType: 'ssh-ed25519',
          fingerprint: 'SHA256:NEW',
          known: known,
        );

    final oldKey = KnownHost(
      host: 'example.com',
      port: 22,
      keyType: 'ssh-ed25519',
      fingerprint: 'SHA256:OLD',
      addedAt: DateTime(2026),
    );

    /// Shows the dialog for [c], taps [button], and returns the dialog's answer.
    Future<bool?> answer(WidgetTester tester, HostKeyCheck c, String? button) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showHostKeyDialog(context, c),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      if (button != null) {
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
      }
      return result;
    }

    testWidgets('unknown host shows its fingerprint', (tester) async {
      await answer(tester, check(null), null);
      expect(find.text('Unknown Host'), findsOneWidget);
      expect(find.text('SHA256:NEW'), findsOneWidget);
    });

    testWidgets('unknown host is rejected by DISCONNECT', (tester) async {
      expect(await answer(tester, check(null), 'DISCONNECT'), isFalse);
    });

    testWidgets('unknown host is trusted by TRUST & CONNECT', (tester) async {
      expect(await answer(tester, check(null), 'TRUST & CONNECT'), isTrue);
    });

    testWidgets('changed key shows both fingerprints', (tester) async {
      await answer(tester, check(oldKey), null);
      expect(find.text('HOST KEY HAS CHANGED'), findsOneWidget);
      expect(find.text('SHA256:OLD'), findsOneWidget);
      expect(find.text('SHA256:NEW'), findsOneWidget);
    });

    testWidgets('changed key is trusted only by TRUST NEW KEY', (tester) async {
      expect(await answer(tester, check(oldKey), 'TRUST NEW KEY'), isTrue);
    });

    testWidgets('tapping outside does not dismiss the dialog', (tester) async {
      await answer(tester, check(oldKey), null);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('HOST KEY HAS CHANGED'), findsOneWidget);
    });
  });
}
