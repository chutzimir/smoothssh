import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';
import '../models/connection.dart';
import '../models/identity.dart';
import '../models/known_host.dart';
import 'identity_service.dart';
import 'known_hosts_service.dart';

/// Asks the user whether to trust a host key that is not on record, and
/// returns whether they do.
typedef HostKeyPrompter = Future<bool> Function(HostKeyCheck check);

class ActiveSession {
  final String id;
  final Connection connection;
  final Terminal terminal;
  SSHClient? client;
  SSHSession? shell;
  bool isConnected = false;

  ActiveSession({
    required this.id,
    required this.connection,
    required this.terminal,
  });
}

class SessionManager extends ChangeNotifier {
  static final SessionManager _instance = SessionManager._internal();
  factory SessionManager() => _instance;
  SessionManager._internal();

  final List<ActiveSession> sessions = [];
  String? activeSessionId;
  Future<void> _bgUpdate = Future.value();

  /// Asks the user about unknown and changed host keys. Without one, such
  /// keys are rejected.
  HostKeyPrompter? hostKeyPrompter;

  ActiveSession? get activeSession {
    if (activeSessionId == null) return null;
    try {
      return sessions.firstWhere((s) => s.id == activeSessionId);
    } catch (e) {
      return null;
    }
  }

  void setActiveSession(String id) {
    activeSessionId = id;
    notifyListeners();
  }

  /// Runs the foreground service, which keeps connections alive in the
  /// background, for as long as there are sessions.
  ///
  /// Calls are queued so that overlapping starts and stops cannot leave it in
  /// the wrong state.
  Future<void> _updateBg() => _bgUpdate = _bgUpdate.then((_) async {
        try {
          final isRunning = await FlutterForegroundTask.isRunningService;
          if (sessions.isNotEmpty && !isRunning) {
            await _startBg();
          } else if (sessions.isEmpty && isRunning) {
            _checkBg(await FlutterForegroundTask.stopService());
          }
        } catch (e) {
          debugPrint('BG Error: $e');
        }
      });

  Future<void> _startBg() async {
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'ssh_sessions',
        channelName: 'SSH sessions',
        channelDescription: 'Shown while SSH sessions are open.',
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWifiLock: true,
        // Sessions do not survive the app, so there is nothing to restart for.
        allowAutoRestart: false,
      ),
    );
    _checkBg(await FlutterForegroundTask.startService(
      serviceTypes: [ForegroundServiceTypes.specialUse],
      notificationTitle: 'SmoothSSH Active',
      notificationText: 'Background sessions running...',
    ));
  }

  void _checkBg(ServiceRequestResult result) {
    if (result is ServiceRequestFailure) debugPrint('BG Error: ${result.error}');
  }

  Future<void> startSession(Connection conn, {Identity? directIdentity}) async {
    final sessionId = const Uuid().v4();
    final terminal = Terminal(maxLines: 10000);

    final session = ActiveSession(id: sessionId, connection: conn, terminal: terminal);
    sessions.add(session);
    activeSessionId = sessionId;
    notifyListeners(); 

    terminal.write('\x1B[1;32m[SmoothSSH]\x1B[0m Initializing...\r\n');

    try {
      await _updateBg();

      late final Identity identity;
      if (directIdentity != null) {
        identity = directIdentity;
      } else {
        final identities = await IdentityService().getIdentities();
        identity = identities.firstWhere(
          (i) => i.id == conn.identityId,
          orElse: () => throw Exception('Identity not found in vault'),
        );
      }

      // Android 17 blocks connections to LAN hosts without this permission.
      // Carry on if it is denied, as hosts elsewhere remain reachable.
      await Permission.accessLocalNetwork.request();

      terminal.write('\x1B[1;32m[SmoothSSH]\x1B[0m Connecting to ${conn.host}...\r\n');

      final socket = await SSHSocket.connect(conn.host, conn.port, timeout: const Duration(seconds: 15));

      List<SSHKeyPair>? keyPairs;
      if (identity.privateKey != null && identity.privateKey!.isNotEmpty) {
        keyPairs = SSHKeyPair.fromPem(identity.privateKey!, identity.password);
      }

      session.client = SSHClient(
        socket,
        username: identity.username,
        onPasswordRequest: () => identity.password ?? '',
        identities: keyPairs,
        onVerifyHostKey: (type, fingerprint) => _verifyHostKey(
          conn,
          terminal,
          type,
          utf8.decode(fingerprint, allowMalformed: true),
        ),
      );

      session.shell = await session.client!.shell(
        pty: SSHPtyConfig(width: terminal.viewWidth, height: terminal.viewHeight),
      );

      session.isConnected = true;
      notifyListeners();

      session.shell!.stdout.listen((data) => terminal.write(utf8.decode(data, allowMalformed: true)));
      session.shell!.stderr.listen((data) => terminal.write(utf8.decode(data, allowMalformed: true)));

      terminal.onOutput = (data) {
        session.shell!.write(Uint8List.fromList(utf8.encode(data)));
      };

      terminal.onResize = (width, height, pixelWidth, pixelHeight) {
        session.shell!.resizeTerminal(width, height);
      };

      // If the connection drops, dartssh2 never completes the shell's done
      // future, so also wait on the client's.
      await Future.any([session.shell!.done, session.client!.done]);
      terminal.write('\r\n\x1B[1;31m[SmoothSSH]\x1B[0m Session ended.\r\n');

    } catch (e) {
      terminal.write('\r\n\x1B[1;31m[Error]\x1B[0m ${e.toString()}\r\n');
    } finally {
      // The terminal can outlive the connection; sending to it would throw.
      terminal.onOutput = null;
      terminal.onResize = null;
      session.isConnected = false;
      notifyListeners();
    }
  }

  /// Checks the server's host key against the known hosts, asking the user
  /// when it is unknown or has changed. Fails closed: any error rejects it.
  Future<bool> _verifyHostKey(Connection conn, Terminal terminal, String type, String fingerprint) async {
    try {
      final knownHosts = KnownHostsService();
      final check = await knownHosts.check(conn.host, conn.port, type, fingerprint);

      switch (check.status) {
        case HostKeyStatus.trusted:
          return true;
        case HostKeyStatus.unknown:
          terminal.write('\x1B[1;33m[SmoothSSH]\x1B[0m Unknown host key: $type $fingerprint\r\n');
        case HostKeyStatus.changed:
          terminal.write(
            '\x1B[1;31m[SmoothSSH] WARNING: HOST KEY HAS CHANGED!\x1B[0m\r\n'
            '  Known:     ${check.known!.keyType} ${check.known!.fingerprint}\r\n'
            '  Presented: $type $fingerprint\r\n',
          );
      }

      final prompter = hostKeyPrompter;
      final accepted = prompter != null && await prompter(check);
      if (!accepted) {
        terminal.write('\x1B[1;31m[SmoothSSH]\x1B[0m Host key not trusted.\r\n');
        return false;
      }

      await knownHosts.trust(KnownHost(
        host: conn.host,
        port: conn.port,
        keyType: type,
        fingerprint: fingerprint,
        addedAt: DateTime.now(),
      ));
      terminal.write('\x1B[1;32m[SmoothSSH]\x1B[0m Host key added to known hosts.\r\n');
      return true;
    } catch (e) {
      terminal.write('\x1B[1;31m[SmoothSSH]\x1B[0m Host key check failed: $e\r\n');
      return false;
    }
  }

  void closeSession(String id) {
    final idx = sessions.indexWhere((s) => s.id == id);
    if (idx == -1) return;

    sessions[idx].client?.close();
    sessions.removeAt(idx);

    if (sessions.isEmpty) {
      activeSessionId = null;
      _updateBg();
    } else if (activeSessionId == id) {
      activeSessionId = sessions.last.id;
    }
    notifyListeners();
  }
}