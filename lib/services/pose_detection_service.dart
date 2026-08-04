import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

/// PoseDetectionService — Wraps Google ML Kit Pose Detector.
///
/// Accepts [CameraImage] frames, converts them to [InputImage], and
/// returns detected [Pose] landmarks. Handles platform-specific image
/// format differences (NV21 on Android, BGRA8888 on iOS).
class PoseDetectionService {
  late final PoseDetector _poseDetector;
  bool _isBusy = false;

  PoseDetectionService() {
    final options = PoseDetectorOptions(
      mode: PoseDetectionMode.stream,
      model: PoseDetectionModel.base,
    );
    _poseDetector = PoseDetector(options: options);
  }

  /// Whether the detector is currently processing a frame.
  bool get isBusy => _isBusy;

  /// Process a camera frame and return detected poses.
  ///
  /// Returns `null` if the detector is busy (previous frame still processing)
  /// or if the frame cannot be converted to an InputImage.
  ///
  /// [cameraImage] — The raw camera frame from the camera stream.
  /// [camera] — The camera description (needed for sensor orientation).
  Future<List<Pose>?> processFrame(
    CameraImage cameraImage,
    CameraDescription camera,
  ) async {
    if (_isBusy) return null;
    _isBusy = true;

    try {
      final inputImage = _convertCameraImage(cameraImage, camera);
      if (inputImage == null) {
        _isBusy = false;
        return null;
      }

      final poses = await _poseDetector.processImage(inputImage);
      _isBusy = false;
      return poses;
    } catch (e) {
      // ignore: avoid_print
      print('[PoseDetectionService] Error processing frame: $e');
      _isBusy = false;
      return null;
    }
  }

  /// Convert a [CameraImage] to an ML Kit [InputImage].
  ///
  /// Handles NV21 (Android) and BGRA8888 (iOS) formats.
  InputImage? _convertCameraImage(
    CameraImage cameraImage,
    CameraDescription camera,
  ) {
    final sensorOrientation = camera.sensorOrientation;

    InputImageRotation? rotation;

    if (camera.lensDirection == CameraLensDirection.front) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    }

    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(
      cameraImage.format.raw,
    );
    if (format == null) return null;

    // Concatenate all planes into a single byte buffer.
    final allBytes = WriteBuffer();
    for (final plane in cameraImage.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    final imageSize = Size(
      cameraImage.width.toDouble(),
      cameraImage.height.toDouble(),
    );

    final metadata = InputImageMetadata(
      size: imageSize,
      rotation: rotation,
      format: format,
      bytesPerRow: cameraImage.planes.first.bytesPerRow,
    );

    return InputImage.fromBytes(bytes: bytes, metadata: metadata);
  }

  /// Dispose the pose detector when no longer needed.
  Future<void> dispose() async {
    await _poseDetector.close();
  }
}
