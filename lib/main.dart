import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';
import 'core/router/router.dart';
import 'core/theme/theme.dart';
import 'core/widgets/guardian_scroll_behavior.dart';
import 'features/auth/providers/auth_providers.dart';
import 'features/push/push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const ProviderScope(child: GuardianApp()));
}

class GuardianApp extends ConsumerWidget {
  const GuardianApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authStateChangesProvider, (previous, next) {
      final bool listenerEnabled = ref.read(authListenerEnabledProvider);
      if (!listenerEnabled) {
        return;
      }

      final User? currentUser = next.asData?.value;

      if (currentUser == null) {
        AppRouter.router.goNamed('login');
        return;
      }
    });

    // Registers this device for whoever signs in, and lets go of it after.
    if (pushEnabled) ref.listen(pushStateProvider, (_, _) {});

    return MaterialApp.router(
      title: 'Guardian',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      scrollBehavior: const GuardianScrollBehavior(),
      routerConfig: AppRouter.router,
    );
  }
}
