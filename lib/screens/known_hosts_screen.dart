import 'package:material_ui/material_ui.dart';
import '../models/known_host.dart';
import '../services/known_hosts_service.dart';

class KnownHostsScreen extends StatefulWidget {
  const KnownHostsScreen({super.key});

  @override
  State<KnownHostsScreen> createState() => _KnownHostsScreenState();
}

class _KnownHostsScreenState extends State<KnownHostsScreen> {
  final _service = KnownHostsService();
  List<KnownHost> _hosts = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final list = await _service.getKnownHosts();
    list.sort((a, b) => a.key.compareTo(b.key));
    if (!mounted) return;
    setState(() {
      _hosts = list;
      _isLoading = false;
    });
  }

  Future<void> _confirmForget(KnownHost host) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forget Host Key'),
        content: Text(
          'Remove the trusted key for ${host.displayName}? '
          'You will be asked to verify it again on the next connection.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('FORGET'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _service.forget(host.host, host.port);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('KNOWN HOSTS')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _hosts.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'No trusted host keys yet.\nThey are added when you accept a key on first connection.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _hosts.length,
                  itemBuilder: (context, index) {
                    final host = _hosts[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      // ListTile paints its ripple on the nearest Material, which the
                      // decoration above would hide.
                      child: Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(Icons.verified_user_outlined, color: Theme.of(context).primaryColor),
                          ),
                          title: Text(host.displayName, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            '${host.keyType}\n${host.fingerprint}',
                            style: const TextStyle(fontFamily: 'monospace', color: Colors.grey, fontSize: 11),
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            tooltip: 'Forget',
                            onPressed: () => _confirmForget(host),
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
