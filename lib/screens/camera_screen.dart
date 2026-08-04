import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../logic/fall_detection_logic.dart';
import '../painters/pose_painter.dart';
import '../services/firebase_service.dart';
import '../services/whatsapp_service.dart';
import '../utils/constants.dart';

/// CameraScreen — Main screen combining live camera, pose overlay, fall
/// detection, Firestore logging, and WhatsApp alerts.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  // -------------------------------------------------------------------------
  // Dependencies
  // -------------------------------------------------------------------------
  final FallDetector _fallDetector = FallDetector();
  final FirebaseService _firebaseService = FirebaseService();
  final WhatsAppService _whatsAppService = WhatsAppService();

  // -------------------------------------------------------------------------
  // Camera
  // -------------------------------------------------------------------------
  List<CameraDescription> _cameras = [];
  CameraController? _cameraController;
  int _cameraIndex = 0;
  bool _isCameraInitialized = false;

  // -------------------------------------------------------------------------
  // Pose Detection (ML Kit)
  // -------------------------------------------------------------------------
  PoseDetector? _poseDetector;
  bool _isDetecting = false;
  List<Pose> _detectedPoses = [];

  // -------------------------------------------------------------------------
  // FPS tracking
  // -------------------------------------------------------------------------
  int _frameCount = 0;
  DateTime _lastFpsUpdate = DateTime.now();
  double _fps = 0;

  // -------------------------------------------------------------------------
  // UI State
  // -------------------------------------------------------------------------
  bool _fallAlertVisible = false;
  String _statusText = 'Initializing...';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializePoseDetector();
    _initializeCameras();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    _poseDetector?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Handle camera lifecycle — stop when backgrounded, resume when foregrounded.
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    if (state == AppLifecycleState.inactive) {
      _cameraController?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initializeCamera(_cameras[_cameraIndex]);
    }
  }

  // -------------------------------------------------------------------------
  // Initialization
  // -------------------------------------------------------------------------

  void _initializePoseDetector() {
    final options = PoseDetectorOptions(
      mode: PoseDetectionMode.stream,
      model: PoseDetectionModel.base,
    );
    _poseDetector = PoseDetector(options: options);
  }

  Future<void> _initializeCameras() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _statusText = 'No cameras available');
        return;
      }

      // Default to the back camera (index 0), or front if only one camera.
      _cameraIndex = 0;
      await _initializeCamera(_cameras[_cameraIndex]);
    } catch (e) {
      print('[CameraScreen] Error initializing cameras: $e');
      setState(() => _statusText = 'Camera error: $e');
    }
  }

  Future<void> _initializeCamera(CameraDescription camera) async {
    _cameraController?.dispose();

    _cameraController = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21, // NV21 for Android, system default for iOS.
    );

    try {
      await _cameraController!.initialize();

      // Start the image stream for real-time pose detection.
      await _cameraController!.startImageStream(_processImage);

      setState(() {
        _isCameraInitialized = true;
        _statusText = 'Monitoring...';
      });
    } catch (e) {
      print('[CameraScreen] Error starting camera: $e');
      setState(() => _statusText = 'Camera init failed: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Camera Toggle
  // -------------------------------------------------------------------------

  Future<void> _toggleCamera() async {
    if (_cameras.length < 2) return;

    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _initializeCamera(_cameras[_cameraIndex]);
  }

  // -------------------------------------------------------------------------
  // Image Processing Pipeline
  // -------------------------------------------------------------------------

  Future<void> _processImage(CameraImage cameraImage) async {
    if (_isDetecting || _poseDetector == null) return;
    _isDetecting = true;

    try {
      final inputImage = _buildInputImage(cameraImage);
      if (inputImage == null) {
        _isDetecting = false;
        return;
      }

      final poses = await _poseDetector!.processImage(inputImage);

      // Update FPS counter.
      _frameCount++;
      final now = DateTime.now();
      final elapsed = now.difference(_lastFpsUpdate).inMilliseconds;
      if (elapsed > 1000) {
        _fps = (_frameCount / elapsed) * 1000;
        _frameCount = 0;
        _lastFpsUpdate = now;
      }

      // Update poses for the painter.
      if (mounted) {
        setState(() {
          _detectedPoses = poses;
        });
      }

      // Run fall detection on the first detected pose.
      if (poses.isNotEmpty) {
        _evaluateFall(poses.first);
      }
    } catch (e) {
      print('[CameraScreen] Error in image processing: $e');
    } finally {
      _isDetecting = false;
    }
  }

  /// Convert CameraImage to ML Kit InputImage.
  InputImage? _buildInputImage(CameraImage cameraImage) {
    final camera = _cameras[_cameraIndex];
    final sensorOrientation = camera.sensorOrientation;

    // Map device orientation to degrees.
    // In stream mode with locked portrait, we use portraitUp.
    InputImageRotation? rotation;

    if (camera.lensDirection == CameraLensDirection.front) {
      rotation = InputImageRotationValue.fromRawValue(
        sensorOrientation,
      );
    } else {
      rotation = InputImageRotationValue.fromRawValue(
        sensorOrientation,
      );
    }

    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(
      cameraImage.format.raw,
    );
    if (format == null) return null;

    final allBytes = WriteBuffer();
    for (final plane in cameraImage.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(
          cameraImage.width.toDouble(),
          cameraImage.height.toDouble(),
        ),
        rotation: rotation,
        format: format,
        bytesPerRow: cameraImage.planes.first.bytesPerRow,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Fall Detection & Alerting
  // -------------------------------------------------------------------------

  void _evaluateFall(Pose pose) {
    // Convert Pose landmarks to the Map<String, Point<double>> format
    // expected by FallDetector.
    final landmarks = <String, Point<double>>{};

    final mapping = {
      PoseLandmarkType.leftShoulder: 'leftShoulder',
      PoseLandmarkType.rightShoulder: 'rightShoulder',
      PoseLandmarkType.leftHip: 'leftHip',
      PoseLandmarkType.rightHip: 'rightHip',
      PoseLandmarkType.leftKnee: 'leftKnee',
      PoseLandmarkType.rightKnee: 'rightKnee',
    };

    for (final entry in mapping.entries) {
      final lm = pose.landmarks[entry.key];
      if (lm != null) {
        landmarks[entry.value] = Point<double>(lm.x, lm.y);
      }
    }

    final fallDetected = _fallDetector.checkForFall(landmarks);

    if (fallDetected) {
      print('[CameraScreen] *** FALL DETECTED ***');
      _triggerFallAlert();
    }
  }

  Future<void> _triggerFallAlert() async {
    // Show visual alert.
    if (mounted) {
      setState(() {
        _fallAlertVisible = true;
        _statusText = 'FALL DETECTED — Alert Sent';
      });
    }

    // 1. Log to Firestore.
    final logSuccess = await _firebaseService.logFallEvent();

    // 2. Send WhatsApp alert (only if Firestore log succeeded).
    if (logSuccess) {
      await _whatsAppService.sendFallAlert(DateTime.now());
    }

    // 3. Reset the visual alert after a delay.
    Future.delayed(Duration(seconds: kFallAlertDisplaySeconds), () {
      if (mounted) {
        setState(() {
          _fallAlertVisible = false;
          _statusText = 'Monitoring...';
        });
      }
    });
  }

  // -------------------------------------------------------------------------
  // UI
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'PatientWatch',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.black87,
        actions: [
          // Camera toggle button.
          if (_cameras.length > 1)
            IconButton(
              icon: const Icon(Icons.cameraswitch_rounded),
              tooltip: 'Toggle Camera',
              onPressed: _toggleCamera,
            ),
        ],
      ),
      body: _isCameraInitialized ? _buildCameraView() : _buildLoadingView(),
    );
  }

  Widget _buildLoadingView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: Colors.cyanAccent),
          const SizedBox(height: 16),
          Text(
            _statusText,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraView() {
    final camera = _cameras[_cameraIndex];
    final isFrontCamera = camera.lensDirection == CameraLensDirection.front;

    // Determine the rotation for the painter.
    final rotation = InputImageRotationValue.fromRawValue(
      camera.sensorOrientation,
    ) ?? InputImageRotation.rotation0deg;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Camera preview.
        CameraPreview(_cameraController!),

        // Pose skeleton overlay.
        if (_detectedPoses.isNotEmpty && _cameraController != null)
          CustomPaint(
            painter: PosePainter(
              poses: _detectedPoses,
              imageSize: Size(
                _cameraController!.value.previewSize!.height,
                _cameraController!.value.previewSize!.width,
              ),
              rotation: rotation,
              isFrontCamera: isFrontCamera,
            ),
          ),

        // Status bar at the top.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: _fallAlertVisible
                ? Colors.red.withValues(alpha: 0.85)
                : Colors.green.withValues(alpha: 0.6),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  Icon(
                    _fallAlertVisible
                        ? Icons.warning_rounded
                        : Icons.monitor_heart_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _statusText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  // FPS display for debugging.
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_fps.toStringAsFixed(1)} FPS',
                      style: const TextStyle(
                        color: Colors.yellowAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Detected poses count (debug info).
        Positioned(
          bottom: 16,
          left: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Poses: ${_detectedPoses.length}',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
