import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/auth/models/auth_route_target.dart';
import '../../../features/auth/providers/auth_providers.dart';
import '../models/guardian_relationship.dart';
import '../models/user_experience.dart';
import '../repositories/firestore_relationship_repository.dart';
import '../repositories/relationship_repository.dart';
import '../services/relationship_service.dart';

final relationshipServiceProvider = Provider<RelationshipService>((ref) {
  return RelationshipService(ref.watch(firestoreProvider));
});

final relationshipRepositoryProvider = Provider<RelationshipRepository>((ref) {
  return FirestoreRelationshipRepository(ref.watch(relationshipServiceProvider));
});

/// Resolves whether the current user should see the Guardian or Protected Person
/// product experience, based on their accepted relationships.
final userExperienceProvider = FutureProvider<UserExperience>((ref) async {
  try {
    final user = await ref.watch(currentAppUserProvider.future);
    // Diagnostics include the user's uid: debug builds only.
    if (kDebugMode) {
      debugPrint('[ROUTING DEBUG] Firebase UID: ${user?.uid}');
      debugPrint('[ROUTING DEBUG] AuthRole: ${user?.role.name}');
    }
    if (user == null) {
      return UserExperience.guardian;
    }
    final experience = await ref.watch(relationshipRepositoryProvider).resolveExperience(user.uid);
    if (kDebugMode) debugPrint('[ROUTING DEBUG] userExperience: ${experience.name}');
    return experience;
  } catch (e) {
    if (kDebugMode) debugPrint('[ROUTING DEBUG] ERROR in userExperienceProvider: $e');
    // Catch Firestore permission/index errors or any other unhandled exceptions
    // to prevent the app from hanging permanently on the splash screen.
    return UserExperience.guardian;
  }
});

/// Accepted relationships where the current user is the guardian.
final guardianRelationshipsProvider =
    StreamProvider<List<GuardianRelationship>>((ref) async* {
  final user = await ref.watch(currentAppUserProvider.future);
  if (user == null) {
    yield <GuardianRelationship>[];
    return;
  }
  yield* ref
      .watch(relationshipRepositoryProvider)
      .getRelationshipsForGuardian(user.uid);
});

/// Accepted relationship where the current user is the protected person.
final myGuardianRelationshipProvider =
    StreamProvider<GuardianRelationship?>((ref) async* {
  final user = await ref.watch(currentAppUserProvider.future);
  if (user == null) {
    yield null;
    return;
  }
  yield* ref
      .watch(relationshipRepositoryProvider)
      .getRelationshipsForProtectedPerson(user.uid)
      .map((list) => list.isNotEmpty ? list.first : null);
});

/// Pending code invitations the current user created as a guardian.
final createdInvitationsProvider =
    StreamProvider<List<GuardianRelationship>>((ref) async* {
  final user = await ref.watch(currentAppUserProvider.future);
  if (user == null) {
    yield <GuardianRelationship>[];
    return;
  }
  yield* ref
      .watch(relationshipRepositoryProvider)
      .getPendingInvitationsCreatedBy(user.uid);
});

/// One relationship the current user takes part in, live (participant-only
/// read). Null when it doesn't exist; an error when it isn't theirs.
final relationshipByIdProvider = StreamProvider.autoDispose
    .family<GuardianRelationship?, String>((ref, String id) {
  return ref.watch(relationshipRepositoryProvider).watchRelationship(id);
});

/// Pending relationship invitations for the current user.
final pendingInvitationsProvider =
    StreamProvider<List<GuardianRelationship>>((ref) async* {
  final user = await ref.watch(currentAppUserProvider.future);
  if (user == null) {
    yield <GuardianRelationship>[];
    return;
  }
  yield* ref
      .watch(relationshipRepositoryProvider)
      .getPendingInvitations(user.uid);
});

/// Primary application route resolver.
///
/// Executes in two decoupled stages:
/// 1. AuthRole resolution via [authRepositoryProvider] (login vs admin vs standard user).
/// 2. If AuthRole resolves to standard user, [userExperienceProvider] resolves
///    the product experience (guardian vs protectedPerson) from relationships.
final initialAppRouteProvider = FutureProvider.autoDispose<AuthRouteTarget>((ref) async {
  try {
    final AuthRouteTarget initialAuthRoute =
        await ref.watch(authRepositoryProvider).resolveInitialRoute();

    if (initialAuthRoute != AuthRouteTarget.user) {
      if (kDebugMode) {
        debugPrint('[ROUTING DEBUG] initialAppRoute: ${initialAuthRoute.routeName} (Not a normal user)');
      }
      return initialAuthRoute;
    }

    final UserExperience experience = await ref.watch(userExperienceProvider.future);
    final finalRoute = AuthRouteTargetX.fromExperience(experience);
    if (kDebugMode) {
      debugPrint('[ROUTING DEBUG] initialAppRoute: ${finalRoute.routeName} (Experience: ${experience.name})');
    }
    return finalRoute;
  } catch (e) {
    if (kDebugMode) debugPrint('[ROUTING DEBUG] ERROR in initialAppRouteProvider: $e');
    return AuthRouteTarget.user;
  }
});
