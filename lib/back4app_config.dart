import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Back4App settings.
///
/// Android debug builds read the ignored local back4app.dev.json through a
/// debug-only platform channel. Release builds use BACK4APP_APP_ID and
/// BACK4APP_CLIENT_KEY supplied as dart-defines instead.
class Back4AppConfig {
  Back4AppConfig._();

  static const String _definedApplicationId =
      String.fromEnvironment('BACK4APP_APP_ID');
  static const String _definedClientKey =
      String.fromEnvironment('BACK4APP_CLIENT_KEY');
  static const MethodChannel _debugConfigChannel =
      MethodChannel('evolve/back4app_dev_config');

  static String _applicationId = '';
  static String _clientKey = '';

  static String get applicationId => _applicationId;
  static String get clientKey => _clientKey;
  static const String serverUrl = 'https://parseapi.back4app.com';

  static bool get isConfigured =>
      applicationId.isNotEmpty && clientKey.isNotEmpty;

  static Future<bool> load() async {
    _applicationId = '';
    _clientKey = '';

    if (kDebugMode && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final content = await _debugConfigChannel.invokeMethod<String>('read');
        if (content == null) {
          throw const FormatException('The local config file was empty.');
        }
        final decoded = jsonDecode(content);
        if (decoded is! Map) {
          throw const FormatException(
            'The local Back4App config must be a JSON object.',
          );
        }
        final appId = decoded['BACK4APP_APP_ID'];
        final clientKey = decoded['BACK4APP_CLIENT_KEY'];
        _applicationId = appId is String ? appId.trim() : '';
        _clientKey = clientKey is String ? clientKey.trim() : '';
      } catch (error, stackTrace) {
        debugPrint('EVOLVE: Back4App debug config could not be loaded: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    if (_applicationId.isEmpty) {
      _applicationId = _definedApplicationId.trim();
    }
    if (_clientKey.isEmpty) {
      _clientKey = _definedClientKey.trim();
    }

    if (!isConfigured) {
      debugPrint(
        'EVOLVE: Back4App config is missing. Android debug uses the local '
        'back4app.dev.json; release builds require BACK4APP_APP_ID and '
        'BACK4APP_CLIENT_KEY dart-defines.',
      );
      return false;
    }
    return true;
  }
}

/// True when Back4App was initialised successfully at startup.
/// main.dart overrides this; login / sync code can read it to decide whether
/// the cloud is available (the app still works offline when it is false).
final backendReadyProvider = Provider<bool>((ref) => false);
