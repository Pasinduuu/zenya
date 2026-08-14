class LivenessVerificationResult {
  const LivenessVerificationResult({
    required this.passed,
    required this.sessionId,
    required this.message,
  });

  final bool passed;
  final String sessionId;
  final String message;
}

abstract interface class LivenessService {
  Future<LivenessVerificationResult> startVerification();
}

class PendingLivenessService implements LivenessService {
  const PendingLivenessService();

  @override
  Future<LivenessVerificationResult> startVerification() async {
    return const LivenessVerificationResult(
      passed: false,
      sessionId: '',
      message:
          'Secure liveness verification has not been configured yet. Connect FaceTec or another certified identity provider before enabling registration.',
    );
  }
}
