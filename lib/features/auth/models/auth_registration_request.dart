class AuthRegistrationRequest {
  const AuthRegistrationRequest({
    required this.name,
    required this.email,
    required this.password,
  });

  final String name;
  final String email;
  final String password;
}