import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../../core/theme/yezor_theme.dart';

enum LivenessChallenge {
  centre,
  blink,
  turnLeft,
  turnRight,
  lookUp,
  lookDown,
  smile,
  holdStill,
}

class LiveFaceCheckResult {
  const LiveFaceCheckResult({
    required this.passed,
    required this.imagePath,
    required this.completedChallenges,
  });

  final bool passed;
  final String imagePath;
  final List<String> completedChallenges;
}

class LiveFaceCheckScreen extends StatefulWidget {
  const LiveFaceCheckScreen({super.key});

  @override
  State<LiveFaceCheckScreen> createState() => _LiveFaceCheckScreenState();
}

class _LiveFaceCheckScreenState extends State<LiveFaceCheckScreen> {
  CameraController? _cameraController;

  late final FaceDetector _faceDetector;

  final List<LivenessChallenge> _challenges = [
    LivenessChallenge.centre,
    LivenessChallenge.blink,
    LivenessChallenge.turnLeft,
    LivenessChallenge.turnRight,
    LivenessChallenge.lookUp,
    LivenessChallenge.lookDown,
    LivenessChallenge.smile,
    LivenessChallenge.holdStill,
  ];

  final List<String> _completedChallenges = [];

  int _challengeIndex = 0;

  bool _initialising = true;
  bool _processingFrame = false;
  bool _finishing = false;

  String _status = 'Preparing secure face check…';
  String _error = '';

  int _challengeFrames = 0;
  int _closedEyeFrames = 0;
  int _openEyeFramesAfterBlink = 0;
  int _stableFrames = 0;

  DateTime _lastFrameProcessed = DateTime.fromMillisecondsSinceEpoch(0);

  LivenessChallenge get _currentChallenge => _challenges[_challengeIndex];

  @override
  void initState() {
    super.initState();

    _faceDetector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        enableLandmarks: true,
        enableContours: true,
        enableTracking: true,
        performanceMode: FaceDetectorMode.accurate,
        minFaceSize: 0.20,
      ),
    );

    _initialiseCamera();
  }

  Future<void> _initialiseCamera() async {
    try {
      final cameras = await availableCameras();

      final frontCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        frontCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.nv21,
      );

      await controller.initialize();

      _cameraController = controller;

      if (!mounted) return;

      setState(() {
        _initialising = false;
        _status = _instructionFor(_currentChallenge);
      });

      await controller.startImageStream(_processCameraImage);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _initialising = false;
        _error = 'Camera could not be started: $error';
      });
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_processingFrame || _finishing || !mounted) return;

    final now = DateTime.now();

    if (now.difference(_lastFrameProcessed).inMilliseconds < 140) {
      return;
    }

    _lastFrameProcessed = now;
    _processingFrame = true;

    try {
      final inputImage = _inputImageFromCameraImage(image);

      if (inputImage == null) return;

      final faces = await _faceDetector.processImage(inputImage);

      if (!mounted || _finishing) return;

      if (faces.isEmpty) {
        _resetCurrentChallengeProgress();

        setState(() {
          _status = 'Place your face inside the oval';
        });

        return;
      }

      if (faces.length > 1) {
        _resetCurrentChallengeProgress();

        setState(() {
          _status = 'Only one person can be visible';
        });

        return;
      }

      final face = faces.first;

      final passed = _evaluateChallenge(face);

      if (passed) {
        await _completeCurrentChallenge();
      } else if (mounted) {
        setState(() {
          _status = _instructionFor(_currentChallenge);
        });
      }
    } catch (error) {
      debugPrint('YEZOR LIVENESS FRAME ERROR: $error');
    } finally {
      _processingFrame = false;
    }
  }

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    final controller = _cameraController;

    if (controller == null) return null;

    final camera = controller.description;

    final rotation = InputImageRotationValue.fromRawValue(
      camera.sensorOrientation,
    );

    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);

    if (format == null || image.planes.isEmpty) return null;

    final bytes = image.planes.first.bytes;

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  bool _evaluateChallenge(Face face) {
    final yaw = face.headEulerAngleY ?? 0;
    final pitch = face.headEulerAngleX ?? 0;
    final roll = face.headEulerAngleZ ?? 0;

    final leftEye = face.leftEyeOpenProbability;
    final rightEye = face.rightEyeOpenProbability;
    final smile = face.smilingProbability;

    switch (_currentChallenge) {
      case LivenessChallenge.centre:
        final centred = yaw.abs() < 11 && pitch.abs() < 11 && roll.abs() < 12;

        if (centred) {
          _challengeFrames++;
        } else {
          _challengeFrames = 0;
        }

        return _challengeFrames >= 5;

      case LivenessChallenge.blink:
        if (leftEye == null || rightEye == null) return false;

        final eyesClosed = leftEye < 0.28 && rightEye < 0.28;
        final eyesOpen = leftEye > 0.70 && rightEye > 0.70;

        if (eyesClosed) {
          _closedEyeFrames++;
        }

        if (_closedEyeFrames >= 2 && eyesOpen) {
          _openEyeFramesAfterBlink++;
        }

        return _closedEyeFrames >= 2 && _openEyeFramesAfterBlink >= 2;

      case LivenessChallenge.turnLeft:
        if (yaw > 19) {
          _challengeFrames++;
        } else {
          _challengeFrames = 0;
        }

        return _challengeFrames >= 4;

      case LivenessChallenge.turnRight:
        if (yaw < -19) {
          _challengeFrames++;
        } else {
          _challengeFrames = 0;
        }

        return _challengeFrames >= 4;

      case LivenessChallenge.lookUp:
        if (pitch > 13) {
          _challengeFrames++;
        } else {
          _challengeFrames = 0;
        }

        return _challengeFrames >= 4;

      case LivenessChallenge.lookDown:
        if (pitch < -13) {
          _challengeFrames++;
        } else {
          _challengeFrames = 0;
        }

        return _challengeFrames >= 4;

      case LivenessChallenge.smile:
        if ((smile ?? 0) > 0.72) {
          _challengeFrames++;
        } else {
          _challengeFrames = 0;
        }

        return _challengeFrames >= 4;

      case LivenessChallenge.holdStill:
        final stable = yaw.abs() < 8 && pitch.abs() < 8 && roll.abs() < 8;

        if (stable) {
          _stableFrames++;
        } else {
          _stableFrames = 0;
        }

        return _stableFrames >= 10;
    }
  }

  Future<void> _completeCurrentChallenge() async {
    final completed = _labelFor(_currentChallenge);

    _completedChallenges.add(completed);

    if (_challengeIndex >= _challenges.length - 1) {
      await _finishLivenessCheck();
      return;
    }

    if (!mounted) return;

    setState(() {
      _challengeIndex++;
      _status = '✓ $completed';
    });

    _resetCurrentChallengeProgress();

    await Future<void>.delayed(const Duration(milliseconds: 650));

    if (!mounted || _finishing) return;

    setState(() {
      _status = _instructionFor(_currentChallenge);
    });
  }

  void _resetCurrentChallengeProgress() {
    _challengeFrames = 0;
    _closedEyeFrames = 0;
    _openEyeFramesAfterBlink = 0;
    _stableFrames = 0;
  }

  Future<void> _finishLivenessCheck() async {
    if (_finishing) return;

    _finishing = true;

    if (mounted) {
      setState(() {
        _status = 'Liveness confirmed. Capturing secure selfie…';
      });
    }

    final controller = _cameraController;

    if (controller == null) {
      _finishWithError('Camera is unavailable.');
      return;
    }

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }

      final image = await controller.takePicture();

      final directory = await getTemporaryDirectory();

      final destination = File(
        '${directory.path}/yezor_liveness_'
        '${DateTime.now().millisecondsSinceEpoch}.jpg',
      );

      await File(image.path).copy(destination.path);

      if (!mounted) return;

      Navigator.of(context).pop(
        LiveFaceCheckResult(
          passed: true,
          imagePath: destination.path,
          completedChallenges: List<String>.unmodifiable(_completedChallenges),
        ),
      );
    } catch (error) {
      _finishWithError('Could not complete live verification: $error');
    }
  }

  void _finishWithError(String message) {
    _finishing = false;

    if (!mounted) return;

    setState(() {
      _error = message;
    });
  }

  String _instructionFor(LivenessChallenge challenge) {
    return switch (challenge) {
      LivenessChallenge.centre => 'Position your face inside the oval',
      LivenessChallenge.blink => 'Blink naturally',
      LivenessChallenge.turnLeft => 'Slowly turn your head left',
      LivenessChallenge.turnRight => 'Slowly turn your head right',
      LivenessChallenge.lookUp => 'Look slightly upward',
      LivenessChallenge.lookDown => 'Look slightly downward',
      LivenessChallenge.smile => 'Smile naturally',
      LivenessChallenge.holdStill => 'Look straight and hold still',
    };
  }

  String _labelFor(LivenessChallenge challenge) {
    return switch (challenge) {
      LivenessChallenge.centre => 'Face positioned',
      LivenessChallenge.blink => 'Blink completed',
      LivenessChallenge.turnLeft => 'Left turn completed',
      LivenessChallenge.turnRight => 'Right turn completed',
      LivenessChallenge.lookUp => 'Upward movement completed',
      LivenessChallenge.lookDown => 'Downward movement completed',
      LivenessChallenge.smile => 'Smile completed',
      LivenessChallenge.holdStill => 'Live face confirmed',
    };
  }

  @override
  void dispose() {
    final controller = _cameraController;

    if (controller?.value.isStreamingImages == true) {
      unawaited(controller!.stopImageStream());
    }

    controller?.dispose();
    _faceDetector.close();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!_initialising &&
                controller != null &&
                controller.value.isInitialized)
              CameraPreview(controller)
            else
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            const _FaceOvalOverlay(),
            Positioned(
              top: 12,
              left: 12,
              child: IconButton(
                onPressed: _finishing
                    ? null
                    : () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 26,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LinearProgressIndicator(
                      value: (_challengeIndex + 1) / _challenges.length,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(99),
                      color: YezorColors.primary,
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error.isNotEmpty ? _error : _status,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _error.isNotEmpty
                            ? const Color(0xFFFFA6A6)
                            : Colors.white,
                        fontSize: 17,
                        height: 1.35,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${_challengeIndex + 1} of '
                      '${_challenges.length}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FaceOvalOverlay extends StatelessWidget {
  const _FaceOvalOverlay();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(child: CustomPaint(painter: _FaceOvalPainter()));
  }
}

class _FaceOvalPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final overlay = Paint()..color = Colors.black.withValues(alpha: 0.48);

    canvas.drawRect(Offset.zero & size, overlay);

    final oval = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.42),
      width: size.width * 0.72,
      height: size.height * 0.48,
    );

    canvas.saveLayer(Offset.zero & size, Paint());

    canvas.drawRect(Offset.zero & size, overlay);

    final clearPaint = Paint()..blendMode = BlendMode.clear;

    canvas.drawOval(oval, clearPaint);

    canvas.restore();

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = YezorColors.primary;

    canvas.drawOval(oval, border);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
