import 'dart:io';

import 'package:flutter/services.dart';

class NativeDocumentScanner {
  const NativeDocumentScanner();

  static const MethodChannel _channel = MethodChannel(
    'au.com.seraphcode.yezor/document_scanner',
  );

  Future<List<File>> scan() async {
    if (!Platform.isIOS) {
      throw PlatformException(
        code: 'unsupported-platform',
        message:
            'Native VisionKit document scanning is currently available on iOS.',
      );
    }

    final paths = await _channel.invokeListMethod<String>('scanDocument');

    if (paths == null || paths.isEmpty) {
      return const <File>[];
    }

    return paths.map(File.new).toList();
  }
}
