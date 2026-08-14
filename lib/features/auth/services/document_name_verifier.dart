import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class DocumentVerificationResult {
  const DocumentVerificationResult({
    required this.passed,
    required this.nameMatched,
    required this.dateOfBirthMatched,
    required this.extractedText,
    required this.detectedDateOfBirth,
    required this.message,
  });

  final bool passed;
  final bool nameMatched;
  final bool dateOfBirthMatched;
  final String extractedText;
  final DateTime? detectedDateOfBirth;
  final String message;
}

class DocumentNameVerifier {
  const DocumentNameVerifier();

  Future<DocumentVerificationResult> verify({
    required File image,
    required String firstName,
    required String middleName,
    required String lastName,
    required DateTime dateOfBirth,
  }) async {
    if (!await image.exists()) {
      return const DocumentVerificationResult(
        passed: false,
        nameMatched: false,
        dateOfBirthMatched: false,
        extractedText: '',
        detectedDateOfBirth: null,
        message: 'The scanned document could not be opened.',
      );
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final recognized = await recognizer.processImage(
        InputImage.fromFile(image),
      );

      final rawText = recognized.text.trim();

      if (rawText.isEmpty) {
        return const DocumentVerificationResult(
          passed: false,
          nameMatched: false,
          dateOfBirthMatched: false,
          extractedText: '',
          detectedDateOfBirth: null,
          message:
              'No readable text was found. Scan the document again in clear lighting.',
        );
      }

      final normalizedDocument = _normalize(rawText);
      final documentTokens = normalizedDocument
          .split(' ')
          .where((token) => token.isNotEmpty)
          .toSet();

      final normalizedFirstName = _normalize(firstName);
      final normalizedMiddleName = _normalize(middleName);
      final normalizedLastName = _normalize(lastName);

      final firstNameMatched = _containsName(
        documentTokens,
        normalizedFirstName,
      );

      final lastNameMatched = _containsName(documentTokens, normalizedLastName);

      // Middle name is optional because some documents omit it or use initials.
      final middleNameMatched =
          normalizedMiddleName.isEmpty ||
          _containsName(documentTokens, normalizedMiddleName) ||
          _containsMiddleInitial(documentTokens, normalizedMiddleName);

      final nameMatched =
          firstNameMatched && lastNameMatched && middleNameMatched;

      final detectedDob = _findMatchingDateOfBirth(rawText, dateOfBirth);

      final dobMatched = detectedDob != null;
      final passed = nameMatched && dobMatched;

      String message;

      if (!nameMatched && !dobMatched) {
        message =
            'The name and date of birth on this document do not match your registration details.';
      } else if (!nameMatched) {
        message =
            'The name on this document does not match your registration details.';
      } else if (!dobMatched) {
        message =
            'The date of birth on this document does not match your selected date of birth.';
      } else {
        message = 'Document verified. Your name and date of birth match.';
      }

      return DocumentVerificationResult(
        passed: passed,
        nameMatched: nameMatched,
        dateOfBirthMatched: dobMatched,
        extractedText: rawText,
        detectedDateOfBirth: detectedDob,
        message: message,
      );
    } catch (error) {
      return DocumentVerificationResult(
        passed: false,
        nameMatched: false,
        dateOfBirthMatched: false,
        extractedText: '',
        detectedDateOfBirth: null,
        message: 'Document recognition failed: $error',
      );
    } finally {
      await recognizer.close();
    }
  }

  bool _containsName(Set<String> documentTokens, String name) {
    final tokens = name.split(' ').where((token) => token.length >= 2).toList();

    if (tokens.isEmpty) return false;

    return tokens.every(documentTokens.contains);
  }

  bool _containsMiddleInitial(Set<String> documentTokens, String middleName) {
    final middleTokens = middleName
        .split(' ')
        .where((token) => token.isNotEmpty)
        .toList();

    if (middleTokens.isEmpty) return true;

    return middleTokens.every((token) {
      final initial = token[0];

      return documentTokens.contains(initial) ||
          documentTokens.any(
            (documentToken) =>
                documentToken.length == 1 && documentToken == initial,
          );
    });
  }

  DateTime? _findMatchingDateOfBirth(String rawText, DateTime expected) {
    final expectedDate = DateTime(expected.year, expected.month, expected.day);

    final candidates = <DateTime>[];

    final numericDatePattern = RegExp(
      r'\b([0-3]?\d)[\/\-. ]([0-1]?\d)[\/\-. ]((?:19|20)\d{2})\b',
    );

    for (final match in numericDatePattern.allMatches(rawText)) {
      final day = int.tryParse(match.group(1) ?? '');
      final month = int.tryParse(match.group(2) ?? '');
      final year = int.tryParse(match.group(3) ?? '');

      final parsed = _safeDate(year, month, day);

      if (parsed != null) {
        candidates.add(parsed);
      }
    }

    final yearFirstPattern = RegExp(
      r'\b((?:19|20)\d{2})[\/\-. ]([0-1]?\d)[\/\-. ]([0-3]?\d)\b',
    );

    for (final match in yearFirstPattern.allMatches(rawText)) {
      final year = int.tryParse(match.group(1) ?? '');
      final month = int.tryParse(match.group(2) ?? '');
      final day = int.tryParse(match.group(3) ?? '');

      final parsed = _safeDate(year, month, day);

      if (parsed != null) {
        candidates.add(parsed);
      }
    }

    final monthNames = <String, int>{
      'jan': 1,
      'january': 1,
      'feb': 2,
      'february': 2,
      'mar': 3,
      'march': 3,
      'apr': 4,
      'april': 4,
      'may': 5,
      'jun': 6,
      'june': 6,
      'jul': 7,
      'july': 7,
      'aug': 8,
      'august': 8,
      'sep': 9,
      'sept': 9,
      'september': 9,
      'oct': 10,
      'october': 10,
      'nov': 11,
      'november': 11,
      'dec': 12,
      'december': 12,
    };

    final writtenDatePattern = RegExp(
      r'\b([0-3]?\d)\s+'
      r'(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|'
      r'jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|'
      r'oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)'
      r'\s+((?:19|20)\d{2})\b',
      caseSensitive: false,
    );

    for (final match in writtenDatePattern.allMatches(rawText)) {
      final day = int.tryParse(match.group(1) ?? '');
      final monthText = (match.group(2) ?? '').toLowerCase();
      final year = int.tryParse(match.group(3) ?? '');

      final month = monthNames[monthText];

      final parsed = _safeDate(year, month, day);

      if (parsed != null) {
        candidates.add(parsed);
      }
    }

    for (final candidate in candidates) {
      if (_sameDate(candidate, expectedDate)) {
        return candidate;
      }
    }

    return null;
  }

  DateTime? _safeDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) {
      return null;
    }

    if (month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    final value = DateTime(year, month, day);

    if (value.year != year || value.month != month || value.day != day) {
      return null;
    }

    return value;
  }

  bool _sameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
