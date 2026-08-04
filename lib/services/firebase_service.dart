import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/constants.dart';

/// FirebaseService — Handles Firestore event logging for fall events.
///
/// Writes fall event documents to the [kFallEventsCollection] collection
/// with structured fields for downstream analysis.
class FirebaseService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Logs a fall event to Firestore.
  ///
  /// Returns `true` if the write succeeded, `false` if it failed.
  /// Errors are caught and printed to the console (not thrown).
  ///
  /// [patientId] — Optional patient identifier. Defaults to [kDefaultPatientId].
  /// [note] — Optional note to attach to the event document.
  Future<bool> logFallEvent({String? patientId, String? note}) async {
    try {
      await _firestore.collection(kFallEventsCollection).add({
        'timestamp': FieldValue.serverTimestamp(),
        'deviceId': kDefaultDeviceId,
        'patientId': patientId ?? kDefaultPatientId,
        'status': 'detected',
        'note': note ?? 'Automatic fall detection alert',
      });

      print('[FirebaseService] Fall event logged successfully.');
      return true;
    } catch (e) {
      print('[FirebaseService] Error logging fall event: $e');
      return false;
    }
  }
}
