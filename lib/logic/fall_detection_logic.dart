import 'dart:math';

import '../utils/constants.dart';

/// FallDetector — Pure logic class for detecting fall events from pose data.
///
/// This class encapsulates the fall-detection algorithm. It is intentionally
/// separated from any UI or Flutter framework code so it can be unit-tested
/// independently.
///
/// Algorithm overview:
///   1. Torso angle check: is the body tilted beyond a threshold?
///   2. Vertical velocity check: did the hip midpoint drop rapidly?
///   3. Both conditions must be true simultaneously for a fall to be declared.
///   4. A cooldown period prevents duplicate alerts for the same event.
class FallDetector {
  // -------------------------------------------------------------------------
  // Internal state
  // -------------------------------------------------------------------------

  /// History of hip-midpoint Y positions with timestamps for velocity calc.
  final List<_TimestampedPosition> _hipHistory = [];

  /// Timestamp of the last detected fall (for cooldown enforcement).
  DateTime? _lastFallTime;

  /// Whether a fall was detected on the most recent call to [checkForFall].
  bool _fallDetected = false;

  bool get isFallDetected => _fallDetected;

  // -------------------------------------------------------------------------
  // Public API
  // -------------------------------------------------------------------------

  /// Analyzes the given pose landmarks and returns `true` if a fall is detected.
  ///
  /// [landmarks] is a Map of landmark type name to its (x, y) position in
  /// image coordinates. Expected keys include:
  ///   - 'leftShoulder', 'rightShoulder'
  ///   - 'leftHip', 'rightHip'
  ///   - 'leftKnee', 'rightKnee'
  ///
  /// Returns `true` if a new fall event is detected (not during cooldown).
  bool checkForFall(Map<String, Point<double>> landmarks) {
    _fallDetected = false;

    // --- Cooldown check ---
    if (_lastFallTime != null) {
      final elapsed = DateTime.now().difference(_lastFallTime!).inSeconds;
      if (elapsed < kFallCooldownSeconds) {
        // Still in cooldown — do not trigger another fall.
        return false;
      }
    }

    // --- Extract key landmarks ---
    final leftShoulder = landmarks['leftShoulder'];
    final rightShoulder = landmarks['rightShoulder'];
    final leftHip = landmarks['leftHip'];
    final rightHip = landmarks['rightHip'];

    // Need at least shoulders and hips to evaluate.
    if (leftShoulder == null ||
        rightShoulder == null ||
        leftHip == null ||
        rightHip == null) {
      return false;
    }

    // --- Calculate torso midpoint positions ---
    final shoulderMid = Point<double>(
      (leftShoulder.x + rightShoulder.x) / 2.0,
      (leftShoulder.y + rightShoulder.y) / 2.0,
    );
    final hipMid = Point<double>(
      (leftHip.x + rightHip.x) / 2.0,
      (leftHip.y + rightHip.y) / 2.0,
    );

    // -----------------------------------------------------------------------
    // CONDITION 1: Torso angle from vertical
    // -----------------------------------------------------------------------
    // The torso vector goes from hip-midpoint to shoulder-midpoint.
    // In image coordinates, Y increases downward, so a standing person has
    // shoulder.y < hip.y (negative dy). We measure the angle of this vector
    // relative to the vertical axis (straight up = 0°).
    //
    // atan2 gives us the angle; we compare against kFallAngleThreshold.
    final dx = shoulderMid.x - hipMid.x;
    final dy = shoulderMid.y - hipMid.y;

    // Angle from vertical in degrees. Vertical = 0°, horizontal = 90°.
    // We use abs(atan2(dx, -dy)) because "up" in image space is -dy.
    final torsoAngleDeg = (atan2(dx, -dy)).abs() * (180.0 / pi);

    final bool angleCondition = torsoAngleDeg > kFallAngleThreshold;

    // -----------------------------------------------------------------------
    // CONDITION 2: Rapid vertical drop (hip velocity)
    // -----------------------------------------------------------------------
    // Track the hip midpoint's Y-coordinate over time. Compute the velocity
    // (pixels/second) of the downward movement. In image coordinates,
    // increasing Y = downward, so a positive velocity means falling down.
    final now = DateTime.now();
    _hipHistory.add(_TimestampedPosition(now, hipMid.y));

    // Remove entries older than the time window.
    final cutoff = now.subtract(
      Duration(milliseconds: kFallTimeWindowMs.toInt()),
    );
    _hipHistory.removeWhere((entry) => entry.timestamp.isBefore(cutoff));

    bool velocityCondition = false;

    if (_hipHistory.length >= 2) {
      final oldest = _hipHistory.first;
      final newest = _hipHistory.last;

      final dtMs =
          newest.timestamp.difference(oldest.timestamp).inMilliseconds;

      if (dtMs > 0) {
        // Positive deltaY = downward movement in image space.
        final deltaY = newest.y - oldest.y;
        final velocityPxPerSec = (deltaY / dtMs) * 1000.0;

        // We only care about downward velocity (positive in image coords).
        velocityCondition = velocityPxPerSec > kFallVelocityThreshold;
      }
    }

    // -----------------------------------------------------------------------
    // FALL DECISION: both conditions must be true
    // -----------------------------------------------------------------------
    if (angleCondition && velocityCondition) {
      _fallDetected = true;
      _lastFallTime = DateTime.now();
      _hipHistory.clear(); // Reset history after detection.
      return true;
    }

    return false;
  }

  /// Resets the detector state. Useful for testing or re-initialization.
  void reset() {
    _hipHistory.clear();
    _lastFallTime = null;
    _fallDetected = false;
  }
}

/// Internal helper — a Y-position paired with its timestamp.
class _TimestampedPosition {
  final DateTime timestamp;
  final double y;

  _TimestampedPosition(this.timestamp, this.y);
}
