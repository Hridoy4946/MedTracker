import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/app_provider.dart';
import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'services/notification_service.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.initialize();
  final provider = AppProvider();
  await provider.restoreSession();

  runApp(
    ChangeNotifierProvider.value(
      value: provider,
      child: const MedTrackerApp(),
    ),
  );
}

class MedTrackerApp extends StatelessWidget {
  const MedTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppProvider>().currentUser;
    return MaterialApp(
      title: 'MedTracker',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: user == null ? const AuthScreen() : const MainShell(),
    );
  }
}