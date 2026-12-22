import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Why a family write isn't known to have succeeded.
enum WriteFailure {
  /// The server didn't confirm in time. Firestore keeps the write queued, so
  /// it may still arrive: never say it wasn't sent.
  unconfirmed,

  /// The security rules refused it (e.g. the connection has ended).
  refused,
  failed,
}

class WriteException implements Exception {
  const WriteException(this.failure);

  final WriteFailure failure;

  @override
  String toString() => 'WriteException(${failure.name})';
}

/// How long a person waits for the server before being told it isn't confirmed.
const Duration confirmedWriteTimeout = Duration(seconds: 20);

/// Runs [write] and completes only once the server has confirmed it.
/// Throws [WriteException] otherwise. After a timeout, [onSettledLate] is
/// called if the queued write finishes after all.
Future<void> confirmedWrite(Future<void> Function() write, {void Function()? onSettledLate}) async {
  final Future<void> sent = write();
  try {
    await sent.timeout(confirmedWriteTimeout);
  } on TimeoutException {
    if (onSettledLate != null) sent.then((_) => onSettledLate(), onError: (_) => onSettledLate()).ignore();
    throw const WriteException(WriteFailure.unconfirmed);
  } on FirebaseException catch (error) {
    throw WriteException(switch (error.code) {
      'permission-denied' || 'not-found' => WriteFailure.refused,
      'unavailable' || 'deadline-exceeded' => WriteFailure.unconfirmed,
      _ => WriteFailure.failed,
    });
  }
}

/// A document this device doesn't have, before the server has answered. It
/// may exist there (e.g. a deletion still waiting to be sent), so a stream
/// must not start by calling it gone.
bool missingUnconfirmed(DocumentSnapshot<Map<String, dynamic>> s) => !s.exists && s.metadata.isFromCache;
