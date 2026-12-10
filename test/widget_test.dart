import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smoothssh/main.dart';
import 'package:smoothssh/models/known_host.dart';
import 'package:smoothssh/screens/home_screen.dart';
import 'package:smoothssh/screens/identity_list_screen.dart';
import 'package:smoothssh/screens/known_hosts_screen.dart';
import 'package:smoothssh/screens/libraries_screen.dart';
import 'package:smoothssh/screens/snippet_list_screen.dart';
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

  // Each screen lists its rows as ListTiles on a coloured card. Flutter
  // asserts, failing the test, if a tile's ink would be hidden by the card.
  group('list screens render their rows', () {
    final connection = {'id': 'c1', 'label': 'Build Box', 'host': 'build.example.com', 'identityId': 'i1'};

    Future<void> render(WidgetTester tester, Widget screen) async {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
    }

    testWidgets('connections', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'smooth_ssh_connections_list': jsonEncode([connection]),
      });
      await render(tester, const HomeScreen());
      expect(find.text('Build Box'), findsOneWidget);
    });

    testWidgets('identities', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'smooth_ssh_identities_vault': jsonEncode([
          {'id': 'i1', 'nickname': 'Deploy', 'username': 'deploy'},
        ]),
      });
      await render(tester, const IdentityListScreen());
      expect(find.text('Deploy'), findsOneWidget);
    });

    testWidgets('snippets', (tester) async {
      // An empty vault gets the default snippets.
      await render(tester, const SnippetListScreen());
      expect(find.text('Docker PS'), findsOneWidget);
    });

    testWidgets('known hosts', (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'smooth_ssh_known_hosts': jsonEncode([
          KnownHost(
            host: 'example.com',
            port: 2222,
            keyType: 'ssh-ed25519',
            fingerprint: 'SHA256:AAAA',
            addedAt: DateTime(2026),
          ).toJson(),
        ]),
      });
      await render(tester, const KnownHostsScreen());
      expect(find.text('[example.com]:2222'), findsOneWidget);
    });

    testWidgets('libraries', (tester) async {
      await render(tester, LibrariesScreen());
      expect(find.byType(ListTile), findsWidgets);
    });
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
