import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/models/auth_failure.dart';
import '../../auth/providers/auth_providers.dart';

class UserDashboard extends ConsumerWidget {
  const UserDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('User Dashboard'),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              try {
                await ref.read(authControllerProvider.notifier).logout();
              } on AuthFailure catch (error) {
                if (!context.mounted) {
                  return;
                }

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(error.message)),
                );
              }
            },
            child: const Text('Logout'),
          ),
        ],
      ),
      body: const Center(
        child: Text('User Dashboard Placeholder'),
      ),
    );
  }
}