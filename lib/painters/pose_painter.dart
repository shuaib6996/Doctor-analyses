import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

/// PosePainter — CustomPainter that draws a skeleton overlay on the camera preview.
///
/// Takes detected [Pose] objects and draws circles at each landmark plus
/// lines connecting them to form a body skeleton. Handles coordinate
/// transformation from image space to canvas space, including front-camera
/// mirroring.
class PosePainter extends CustomPainter {
  final List<Pose> poses;
  final Size imageSize;
  final InputImageRotation rotation;
  final bool isFrontCamera;

  PosePainter({
    required this.poses,
    required this.imageSize,
    required this.rotation,
    required this.isFrontCamera,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintLandmark = Paint()
      ..color = Colors.greenAccent
      ..style = PaintingStyle.fill
      ..strokeWidth = 2.0;

    final paintLine = Paint()
      ..color = Colors.cyanAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    final paintFallLine = Paint()
      ..color = Colors.redAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;

    for (final pose in poses) {
      // Draw all landmarks as circles.
      for (final landmark in pose.landmarks.values) {
        final point = _transformPoint(
          landmark.x,
          landmark.y,
          size,
        );
        canvas.drawCircle(point, 6, paintLandmark);
      }

      // Draw skeleton lines connecting landmarks.
      _drawLine(canvas, pose, PoseLandmarkType.leftShoulder,
          PoseLandmarkType.rightShoulder, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.leftShoulder,
          PoseLandmarkType.leftElbow, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.leftElbow,
          PoseLandmarkType.leftWrist, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.rightShoulder,
          PoseLandmarkType.rightElbow, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.rightElbow,
          PoseLandmarkType.rightWrist, paintLine, size);

      // Torso lines (highlighted in red for fall-detection relevance).
      _drawLine(canvas, pose, PoseLandmarkType.leftShoulder,
          PoseLandmarkType.leftHip, paintFallLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.rightShoulder,
          PoseLandmarkType.rightHip, paintFallLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.leftHip,
          PoseLandmarkType.rightHip, paintFallLine, size);

      // Legs.
      _drawLine(canvas, pose, PoseLandmarkType.leftHip,
          PoseLandmarkType.leftKnee, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.leftKnee,
          PoseLandmarkType.leftAnkle, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.rightHip,
          PoseLandmarkType.rightKnee, paintLine, size);
      _drawLine(canvas, pose, PoseLandmarkType.rightKnee,
          PoseLandmarkType.rightAnkle, paintLine, size);
    }
  }

  /// Draws a line between two pose landmarks if both exist.
  void _drawLine(
    Canvas canvas,
    Pose pose,
    PoseLandmarkType type1,
    PoseLandmarkType type2,
    Paint paint,
    Size canvasSize,
  ) {
    final lm1 = pose.landmarks[type1];
    final lm2 = pose.landmarks[type2];
    if (lm1 == null || lm2 == null) return;

    final p1 = _transformPoint(lm1.x, lm1.y, canvasSize);
    final p2 = _transformPoint(lm2.x, lm2.y, canvasSize);
    canvas.drawLine(p1, p2, paint);
  }

  /// Transforms a point from image coordinates to canvas coordinates.
  ///
  /// Accounts for:
  ///   - Image vs. canvas size scaling
  ///   - Image rotation (portrait vs. landscape sensor)
  ///   - Front camera mirroring
  Offset _transformPoint(double x, double y, Size canvasSize) {
    double adjustedX = x;
    double adjustedY = y;

    // The image dimensions depend on rotation.
    double imageWidth;
    double imageHeight;

    switch (rotation) {
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        imageWidth = imageSize.width;
        imageHeight = imageSize.height;
        break;
      case InputImageRotation.rotation90deg:
      case InputImageRotation.rotation270deg:
        // When rotated 90/270, width and height are swapped.
        imageWidth = imageSize.height;
        imageHeight = imageSize.width;
        break;
    }

    // Scale from image space to canvas space.
    final scaleX = canvasSize.width / imageWidth;
    final scaleY = canvasSize.height / imageHeight;

    adjustedX *= scaleX;
    adjustedY *= scaleY;

    // Mirror horizontally for front camera.
    if (isFrontCamera) {
      adjustedX = canvasSize.width - adjustedX;
    }

    return Offset(adjustedX, adjustedY);
  }

  @override
  bool shouldRepaint(PosePainter oldDelegate) {
    return oldDelegate.poses != poses;
  }
}
