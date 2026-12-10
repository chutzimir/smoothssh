import 'package:material_ui/material_ui.dart';
import 'theme/app_theme.dart';
import 'services/settings_service.dart';
import 'services/session_manager.dart';
import 'widgets/host_key_dialog.dart';
import 'screens/dashboard_screen.dart';
import 'screens/lock_screen.dart';

final ValueNotifier<ThemeConfig> themeNotifier = ValueNotifier(
  ThemeConfig(baseTheme: 'dark', accentColor: 'blue')
);

bool globalIsAppLocked = false;

/// Lets services show dialogs, such as the host key prompt, over any screen.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final settings = SettingsService();
  final savedTheme = await settings.getThemeConfig();
  themeNotifier.value = savedTheme;
  
  globalIsAppLocked = await settings.isAppLockEnabled();

  SessionManager().hostKeyPrompter = (check) async {
    final context = navigatorKey.currentContext;
    // With nowhere to ask, reject the key rather than trust it blindly.
    if (context == null || !context.mounted) return false;
    return showHostKeyDialog(context, check);
  };
  
  runApp(const SmoothSSHApp());
}

class SmoothSSHApp extends StatefulWidget {
  const SmoothSSHApp({super.key});

  @override
  State<SmoothSSHApp> createState() => _SmoothSSHAppState();
}

class _SmoothSSHAppState extends State<SmoothSSHApp> with WidgetsBindingObserver {
  
  Key _lockKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && globalIsAppLocked) {
      setState(() {
        _lockKey = UniqueKey();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeConfig>(
      valueListenable: themeNotifier,
      builder: (context, currentConfig, _) {
        final currentTheme = AppTheme.getTheme(currentConfig);
        
        return MaterialApp(
          title: 'SmoothSSH',
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: currentTheme,
          
          builder: (context, child) {
            return Container(
              color: currentTheme.scaffoldBackgroundColor, 
              child: child,
            );
          },
          
          home: globalIsAppLocked 
              ? LockScreen(key: _lockKey, child: const DashboardScreen()) 
              : const DashboardScreen(),
        );
      },
    );
  }
}