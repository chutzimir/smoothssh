import 'package:material_ui/material_ui.dart';
import '../services/known_hosts_service.dart';

/// Asks whether to trust a host key that is unknown or has changed. Returns
/// true only if the user explicitly trusts it.
Future<bool> showHostKeyDialog(BuildContext context, HostKeyCheck check) async {
  final changed = check.status == HostKeyStatus.changed;
  final hostName = check.port == 22 ? check.host : '${check.host}:${check.port}';

  final result = await showDialog<bool>(
    context: context,
    // A stray tap must not decide this either way.
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        icon: Icon(
          changed ? Icons.gpp_bad : Icons.gpp_maybe,
          color: changed ? Colors.redAccent : Colors.amber,
          size: 40,
        ),
        title: Text(
          changed ? 'HOST KEY HAS CHANGED' : 'Unknown Host',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: changed ? Colors.redAccent : null,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (changed)
                Text(
                  'The key presented by $hostName does not match the one you '
                  'trusted before. Someone may be intercepting this connection '
                  '(man-in-the-middle attack), or the server was reinstalled or '
                  'had its keys replaced.\n\n'
                  'Do not continue unless you know why the key changed.',
                )
              else
                Text(
                  'This is the first connection to $hostName. Check that the '
                  'fingerprint matches the server\'s before trusting it. On the '
                  'server, run:\n\nssh-keygen -lf /etc/ssh/ssh_host_*_key.pub',
                ),
              if (changed) ...[
                const SizedBox(height: 16),
                _FingerprintBox(
                  label: 'Trusted key',
                  keyType: check.known!.keyType,
                  fingerprint: check.known!.fingerprint,
                ),
              ],
              const SizedBox(height: 16),
              _FingerprintBox(
                label: changed ? 'Presented key' : 'Host key',
                keyType: check.keyType,
                fingerprint: check.fingerprint,
                highlight: changed,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: changed ? Colors.redAccent : null,
            ),
            child: Text(changed ? 'TRUST NEW KEY' : 'TRUST & CONNECT'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('DISCONNECT'),
          ),
        ],
      ),
    ),
  );
  return result ?? false;
}

class _FingerprintBox extends StatelessWidget {
  final String label;
  final String keyType;
  final String fingerprint;
  final bool highlight;

  const _FingerprintBox({
    required this.label,
    required this.keyType,
    required this.fingerprint,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: highlight ? Colors.redAccent : Colors.grey.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: const TextStyle(fontSize: 11, color: Colors.grey, letterSpacing: 1)),
          const SizedBox(height: 4),
          Text(keyType, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          const SizedBox(height: 2),
          SelectableText(fingerprint, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ],
      ),
    );
  }
}
