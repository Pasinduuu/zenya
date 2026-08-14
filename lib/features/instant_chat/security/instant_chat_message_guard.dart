class InstantChatMessageValidation {
  const InstantChatMessageValidation({
    required this.allowed,
    required this.cleanedMessage,
    required this.message,
  });

  final bool allowed;
  final String cleanedMessage;
  final String message;
}

class InstantChatMessageGuard {
  const InstantChatMessageGuard();

  static const int maximumLength = 1000;

  InstantChatMessageValidation validate(String rawMessage) {
    final cleaned = rawMessage
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();

    if (cleaned.isEmpty) {
      return const InstantChatMessageValidation(
        allowed: false,
        cleanedMessage: '',
        message: 'Write a message first.',
      );
    }

    if (cleaned.length > maximumLength) {
      return const InstantChatMessageValidation(
        allowed: false,
        cleanedMessage: '',
        message: 'Messages can contain up to 1,000 characters.',
      );
    }

    if (_containsContactDetails(cleaned)) {
      return const InstantChatMessageValidation(
        allowed: false,
        cleanedMessage: '',
        message:
            'For your safety, do not share phone numbers, email addresses or social accounts in Instant Chat.',
      );
    }

    if (_containsSuspiciousLink(cleaned)) {
      return const InstantChatMessageValidation(
        allowed: false,
        cleanedMessage: '',
        message: 'Links are disabled in Instant Chat for safety.',
      );
    }

    return InstantChatMessageValidation(
      allowed: true,
      cleanedMessage: cleaned,
      message: '',
    );
  }

  bool _containsContactDetails(String value) {
    final lower = value.toLowerCase();

    final emailPattern = RegExp(
      r'\b[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,}\b',
      caseSensitive: false,
    );

    final phonePattern = RegExp(r'(?<!\d)(?:\+?\d[\s().\-]*){8,15}(?!\d)');

    final socialPatterns = <RegExp>[
      RegExp(r'\bwhats\s*app\b', caseSensitive: false),
      RegExp(r'\btelegram\b', caseSensitive: false),
      RegExp(r'\bsnap\s*chat\b', caseSensitive: false),
      RegExp(r'\binstagram\b', caseSensitive: false),
      RegExp(r'\binsta\b', caseSensitive: false),
      RegExp(r'\bonly\s*fans\b', caseSensitive: false),
      RegExp(r'\bdiscord\b', caseSensitive: false),
    ];

    if (emailPattern.hasMatch(value) || phonePattern.hasMatch(value)) {
      return true;
    }

    return socialPatterns.any((pattern) => pattern.hasMatch(lower));
  }

  bool _containsSuspiciousLink(String value) {
    return RegExp(
      r'(https?://|www\.|[a-z0-9\-]+\.(com|net|org|io|me|app)\b)',
      caseSensitive: false,
    ).hasMatch(value);
  }
}
