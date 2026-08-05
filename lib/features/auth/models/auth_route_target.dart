import 'auth_role.dart';

enum AuthRouteTarget { login, admin, user }

extension AuthRouteTargetX on AuthRouteTarget {
  String get routeName => switch (this) {
        AuthRouteTarget.login => 'login',
        AuthRouteTarget.admin => 'admin',
        AuthRouteTarget.user => 'user',
      };

  String get path => switch (this) {
        AuthRouteTarget.login => '/login',
        AuthRouteTarget.admin => '/admin',
        AuthRouteTarget.user => '/user',
      };

  static AuthRouteTarget fromRole(AuthRole role) {
    return switch (role) {
      AuthRole.admin => AuthRouteTarget.admin,
      AuthRole.user => AuthRouteTarget.user,
    };
  }
}