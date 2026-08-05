enum AuthRole { admin, user }

extension AuthRoleX on AuthRole {
  String get value => switch (this) {
        AuthRole.admin => 'admin',
        AuthRole.user => 'user',
      };

  static AuthRole fromValue(String? value) {
    return switch (value?.toLowerCase()) {
      'admin' => AuthRole.admin,
      _ => AuthRole.user,
    };
  }
}