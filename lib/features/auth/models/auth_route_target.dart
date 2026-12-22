import 'auth_role.dart';
import '../../family/models/user_experience.dart';

enum AuthRouteTarget { login, admin, user, protectedPerson }

extension AuthRouteTargetX on AuthRouteTarget {
  String get routeName => switch (this) {
        AuthRouteTarget.login => 'login',
        AuthRouteTarget.admin => 'admin',
        AuthRouteTarget.user => 'user',
        AuthRouteTarget.protectedPerson => 'protected',
      };

  String get path => switch (this) {
        AuthRouteTarget.login => '/login',
        AuthRouteTarget.admin => '/admin',
        AuthRouteTarget.user => '/user',
        AuthRouteTarget.protectedPerson => '/protected',
      };

  static AuthRouteTarget fromRole(AuthRole role) {
    return switch (role) {
      AuthRole.admin => AuthRouteTarget.admin,
      AuthRole.user => AuthRouteTarget.user,
    };
  }

  static AuthRouteTarget fromExperience(UserExperience experience) {
    return switch (experience) {
      UserExperience.guardian => AuthRouteTarget.user,
      UserExperience.protectedPerson => AuthRouteTarget.protectedPerson,
    };
  }
}