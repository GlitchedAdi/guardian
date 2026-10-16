import 'package:flutter/material.dart';

import 'widgets/widgets.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthPage(
      title: 'Log in',
      message: 'Access Guardian with your email and password.',
      child: LoginForm(),
    );
  }
}
