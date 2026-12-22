import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/providers/auth_providers.dart';
import '../family/services/confirmed_write.dart';
import 'jpeg_metadata.dart';

/// Largest photo the rules accept (a Firestore document holds 1 MiB).
const int maxPhotoBytes = 716800;

enum PhotoRequestStatus { pending, sent, declined }

class PhotoRequest {
  const PhotoRequest({required this.status, this.requestedAt, this.answeredAt});

  final PhotoRequestStatus status;
  final DateTime? requestedAt;
  final DateTime? answeredAt;

  static PhotoRequest? fromMap(Map<String, dynamic>? map) {
    final PhotoRequestStatus? status = PhotoRequestStatus.values.asNameMap()[map?['status']];
    if (map == null || status == null) return null;
    final Object? requested = map['requestedAt'];
    final Object? answered = map['answeredAt'];
    return PhotoRequest(
      status: status,
      requestedAt: requested is Timestamp ? requested.toDate() : null,
      answeredAt: answered is Timestamp ? answered.toDate() : null,
    );
  }
}

/// The latest photo the protected person sent. No earlier photos are kept.
class SharedPhoto {
  const SharedPhoto({required this.bytes, required this.takenAt, this.pending = false});

  final Uint8List bytes;
  final DateTime takenAt;

  /// Sent from this device but not confirmed by the server yet.
  final bool pending;

  static SharedPhoto? fromMap(Map<String, dynamic>? map, {bool pending = false}) {
    final Object? image = map?['image'];
    final Object? taken = map?['takenAt'];
    if (image is! Blob || taken is! Timestamp) return null;
    return SharedPhoto(bytes: image.bytes, takenAt: taken.toDate(), pending: pending);
  }
}

enum PhotoProblem { noCamera, noPermission, unreadable, tooLarge }

class PhotoException implements Exception {
  const PhotoException(this.problem);

  final PhotoProblem problem;
}

/// Takes a photo with this device's own camera app, by hand.
abstract class PhotoSource {
  bool get hasCamera;

  /// Null when the person backs out. Throws [PhotoException].
  Future<SharedPhoto?> take();

  /// A photo taken just before the system closed Guardian to make room for
  /// the camera (Android). Given out once; null when there is none.
  Future<SharedPhoto?> recoverLost();
}

class CameraPhotoSource implements PhotoSource {
  final ImagePicker _picker = ImagePicker();

  @override
  bool get hasCamera => _picker.supportsImageSource(ImageSource.camera);

  @override
  Future<SharedPhoto?> take() async {
    if (!hasCamera) throw const PhotoException(PhotoProblem.noCamera);
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
        requestFullMetadata: false,
      );
    } on PlatformException catch (error) {
      throw PhotoException(error.code.contains('denied') || error.code.contains('restricted')
          ? PhotoProblem.noPermission
          : PhotoProblem.noCamera);
    }
    if (file == null) return null;
    return SharedPhoto(bytes: preparePhoto(await file.readAsBytes()), takenAt: DateTime.now());
  }

  @override
  Future<SharedPhoto?> recoverLost() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final XFile? file = (await _picker.retrieveLostData()).file;
      if (file == null) return null;
      return SharedPhoto(bytes: preparePhoto(await file.readAsBytes()), takenAt: await file.lastModified());
    } catch (_) {
      return null; // The request is still there: they can take another one.
    }
  }
}

/// The bytes that may be sent: no embedded metadata, within the size limit.
Uint8List preparePhoto(Uint8List original) {
  final Uint8List? clean = stripJpegMetadata(original);
  if (clean == null) throw const PhotoException(PhotoProblem.unreadable);
  if (clean.length > maxPhotoBytes) throw const PhotoException(PhotoProblem.tooLarge);
  return clean;
}

/// guardian_relationships/{id}/photos/{request|latest} (see firestore.rules).
abstract class PhotoRepository {
  Stream<PhotoRequest?> watchRequest(String relationshipId);
  Stream<SharedPhoto?> watchLatest(String relationshipId);

  /// The guardian asks. Refused while an earlier request is unanswered.
  Future<void> request(String relationshipId);

  /// The protected person sends [photo], answering a request if [answering].
  Future<void> send(String relationshipId, SharedPhoto photo, {required bool answering});
  Future<void> decline(String relationshipId);
  Future<void> removeLatest(String relationshipId);
}

class FirestorePhotoRepository implements PhotoRepository {
  FirestorePhotoRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String id, String photo) =>
      _firestore.collection('guardian_relationships').doc(id).collection('photos').doc(photo);

  static Map<String, dynamic> _answer(PhotoRequestStatus status) => <String, dynamic>{
        'status': status.name,
        'answeredAt': FieldValue.serverTimestamp(),
      };

  @override
  Stream<PhotoRequest?> watchRequest(String relationshipId) => _doc(relationshipId, 'request')
      .snapshots()
      .map((DocumentSnapshot<Map<String, dynamic>> s) => PhotoRequest.fromMap(s.data()));

  @override
  Stream<SharedPhoto?> watchLatest(String relationshipId) => _doc(relationshipId, 'latest')
      .snapshots(includeMetadataChanges: true)
      .map((DocumentSnapshot<Map<String, dynamic>> s) =>
          SharedPhoto.fromMap(s.data(), pending: s.metadata.hasPendingWrites));

  @override
  Future<void> request(String relationshipId) =>
      confirmedWrite(() => _doc(relationshipId, 'request').set(<String, dynamic>{
            'status': PhotoRequestStatus.pending.name,
            'requestedAt': FieldValue.serverTimestamp(),
            'answeredAt': null,
          }));

  @override
  Future<void> send(String relationshipId, SharedPhoto photo, {required bool answering}) =>
      confirmedWrite(() {
        final WriteBatch batch = _firestore.batch()
          ..set(_doc(relationshipId, 'latest'), <String, dynamic>{
            'image': Blob(photo.bytes),
            'takenAt': Timestamp.fromDate(photo.takenAt),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        if (answering) {
          batch.update(_doc(relationshipId, 'request'), _answer(PhotoRequestStatus.sent));
        }
        return batch.commit();
      });

  @override
  Future<void> decline(String relationshipId) => confirmedWrite(
      () => _doc(relationshipId, 'request').update(_answer(PhotoRequestStatus.declined)));

  @override
  Future<void> removeLatest(String relationshipId) =>
      confirmedWrite(() => _doc(relationshipId, 'latest').delete());
}

final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  return FirestorePhotoRepository(ref.watch(firestoreProvider));
});

final photoSourceProvider = Provider<PhotoSource>((ref) => CameraPhotoSource());

/// See [PhotoSource.recoverLost]. Invalidate once it's sent or refused.
final lostPhotoProvider =
    FutureProvider<SharedPhoto?>((ref) => ref.watch(photoSourceProvider).recoverLost());

final photoRequestProvider =
    StreamProvider.autoDispose.family<PhotoRequest?, String>((ref, String relationshipId) {
  return ref.watch(photoRepositoryProvider).watchRequest(relationshipId);
});

final latestPhotoProvider =
    StreamProvider.autoDispose.family<SharedPhoto?, String>((ref, String relationshipId) {
  return ref.watch(photoRepositoryProvider).watchLatest(relationshipId);
});
