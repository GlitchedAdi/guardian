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

/// How long route resolution may take before the user is told it's slow and
/// offered Try again / Sign out (it keeps resolving meanwhile).
const Duration routeResolutionSlowAfter = Duration(seconds: 5);

/// Resolves whether the current user should see the Guardian or Protected Person
/// product experience, based on their accepted relationships.
///
/// Fails (as [ExperienceUnresolved] or the read's error) when that can't be
/// established; a failure is never turned into Guardian. Callers show an
/// explicit unresolved state instead (see SplashScreen).
final userExperienceProvider = FutureProvider<UserExperience>((ref) async {
  final user = await ref.watch(currentAppUserProvider.future);
  // Diagnostics include the user's uid: debug builds only.
  if (kDebugMode) {
    debugPrint('[ROUTING DEBUG] Firebase UID: ${user?.uid}');
    debugPrint('[ROUTING DEBUG] AuthRole: ${user?.role.name}');
  }
  if (user == null) {
    throw const ExperienceUnresolved('No signed-in profile.');
  }
  final experience = await ref.watch(relationshipRepositoryProvider).resolveExperience(user.uid);
  if (kDebugMode) debugPrint('[ROUTING DEBUG] userExperience: ${experience.name}');
  return experience;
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

/// Every guardian the current user is connected to. Most people have one
/// (see [myGuardianRelationshipProvider]); an alert must reach all of them.
final myGuardiansProvider = StreamProvider<List<GuardianRelationship>>((ref) async* {
  final user = await ref.watch(currentAppUserProvider.future);
  if (user == null) {
    yield <GuardianRelationship>[];
    return;
  }
  yield* ref
      .watch(relationshipRepositoryProvider)
      .getRelationshipsForProtectedPerson(user.uid);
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
///
/// Either stage failing fails the route: there is no default destination.
final initialAppRouteProvider = FutureProvider.autoDispose<AuthRouteTarget>((ref) async {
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
});
