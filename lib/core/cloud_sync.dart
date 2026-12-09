import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:parse_server_sdk_flutter/parse_server_sdk_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

@immutable
class CloudSyncState {
  final bool isLoading;
  final bool dataLoaded;
  final String? error;

  const CloudSyncState({
    this.isLoading = false,
    this.dataLoaded = false,
    this.error,
  });
}

class CloudSyncN extends Notifier<CloudSyncState> {
  static const _className = 'UserData';
  static const _cachePrefix = 'evolve.user_data.v1.';
  static const _debounceDuration = Duration(milliseconds: 1500);

  Timer? _saveTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  ParseUser? _activeUser;
  String? _activeUserId;
  bool _dataLoaded = false;
  bool _applyingRemoteData = false;
  bool _dirty = false;
  bool _hasCachedData = false;
  bool _refreshing = false;
  int _changeVersion = 0;
  Future<bool>? _activeSave;
  Future<void> _cacheWriteQueue = Future<void>.value();

  @override
  CloudSyncState build() {
    ref.listen<Profile>(profileProvider, (previous, next) => _onDataChanged());
    ref.listen<List<Session>>(
      historyProvider,
      (previous, next) => _onDataChanged(),
    );
    ref.listen<List<double>>(
      weightsProvider,
      (previous, next) => _onDataChanged(),
    );
    ref.listen<List<Routine>>(
      routinesProvider,
      (previous, next) => _onDataChanged(),
    );

    ref.onDispose(() {
      _saveTimer?.cancel();
      unawaited(_connectivitySubscription?.cancel());
    });

    return const CloudSyncState();
  }

  Future<void> loadFromCloud(ParseUser user) async {
    final userId = user.objectId;
    if (userId == null || userId.isEmpty) {
      debugPrint('EVOLVE: Cloud sync skipped; signed-in user has no objectId.');
      state = const CloudSyncState(dataLoaded: true);
      return;
    }
    if (_activeUserId == userId && _dataLoaded) return;

    _saveTimer?.cancel();
    _activeUser = user;
    _activeUserId = userId;
    _dataLoaded = false;
    _dirty = false;
    _hasCachedData = false;
    state = const CloudSyncState(isLoading: true);

    final routineNotifier = ref.read(routinesProvider.notifier)
      ..setAccountScopedStorage(true);

    _ensureConnectivityListener();
    _CachedData? cached;
    String? loadError;

    try {
      await routineNotifier.ready;
      await _applyPayload(_defaultPayload());

      cached = await _readCache(userId);
      if (cached != null) {
        _hasCachedData = true;
        await _applyPayload(cached.data);
      }

      final remoteData = await _fetchRemoteData(user);
      if (remoteData == null) {
        if (cached != null) _dirty = true;
      } else if (cached?.pendingSync == true) {
        _dirty = true;
      } else {
        await _applyPayload(remoteData);
        _queueCacheWrite(userId, remoteData, pendingSync: false);
        await _cacheWriteQueue;
      }
    } catch (error, stackTrace) {
      loadError = error.toString();
      debugPrint('EVOLVE: cloud data load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _dirty = cached?.pendingSync == true;
    } finally {
      _dataLoaded = true;
      state = CloudSyncState(dataLoaded: true, error: loadError);
    }

    if (_dirty) _scheduleCloudSave();
  }

  Future<bool> saveToCloud({bool force = false}) {
    if (!_dataLoaded || _activeUser == null || _activeUserId == null) {
      return Future.value(false);
    }
    if (!force && !_dirty) return Future.value(true);
    final activeSave = _activeSave;
    if (activeSave != null) return activeSave;

    final operation = _saveUntilCurrent();
    _activeSave = operation;
    return operation.whenComplete(() {
      if (identical(_activeSave, operation)) _activeSave = null;
    });
  }

  Future<void> endUserSession({required bool clearLocalCache}) async {
    final userId = _activeUserId;
    _saveTimer?.cancel();
    _activeUser = null;
    _activeUserId = null;
    _dataLoaded = false;
    _dirty = false;
    _hasCachedData = false;
    _applyingRemoteData = false;
    ref.read(routinesProvider.notifier).setAccountScopedStorage(false);

    await _cacheWriteQueue;
    if (clearLocalCache && userId != null) {
      await _clearCache(userId);
    }
    state = const CloudSyncState();
  }

  Future<bool> _saveUntilCurrent() async {
    var force = true;
    while (true) {
      if (!_dataLoaded || _activeUser == null || _activeUserId == null) {
        return false;
      }
      if (!force && !_dirty) return true;

      final version = _changeVersion;
      final payload = _snapshot();
      _queueCacheWrite(_activeUserId!, payload, pendingSync: true);
      await _cacheWriteQueue;

      final user = _activeUser;
      if (user == null || _activeUserId == null) return false;
      final saved = await _saveSnapshot(user, payload);
      if (!saved) return false;

      if (version == _changeVersion) {
        _dirty = false;
        _queueCacheWrite(_activeUserId!, payload, pendingSync: false);
        await _cacheWriteQueue;
        if (version == _changeVersion) return true;
        _dirty = true;
      }
      force = false;
    }
  }

  Future<bool> _saveSnapshot(
    ParseUser user,
    Map<String, dynamic> payload,
  ) async {
    try {
      final query = QueryBuilder<ParseObject>(ParseObject(_className))
        ..whereEqualTo('owner', user)
        ..orderByDescending('updatedAt');
      final queryResponse = await query.query();
      if (!queryResponse.success) {
        throw StateError(
          queryResponse.error?.message ?? 'Could not query UserData.',
        );
      }

      ParseObject? row;
      for (final result in queryResponse.results ?? const []) {
        if (result is ParseObject) {
          row = result;
          break;
        }
      }
      row ??= ParseObject(_className);

      final acl = ParseACL(owner: user)
        ..setPublicReadAccess(allowed: false)
        ..setPublicWriteAccess(allowed: false);
      row
        ..set<ParseUser>('owner', user)
        ..set<Map<String, dynamic>>(
          'profile',
          payload['profile'] as Map<String, dynamic>,
        )
        ..set<List<dynamic>>('history', payload['history'] as List<dynamic>)
        ..set<List<dynamic>>('weights', payload['weights'] as List<dynamic>)
        ..set<List<dynamic>>('routines', payload['routines'] as List<dynamic>)
        ..setACL<ParseACL>(acl);

      final response = await row.save();
      if (!response.success) {
        throw StateError(
          response.error?.message ?? 'Could not save UserData.',
        );
      }
      return true;
    } catch (error, stackTrace) {
      debugPrint('EVOLVE: cloud data save failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  Future<Map<String, dynamic>?> _fetchRemoteData(ParseUser user) async {
    final query = QueryBuilder<ParseObject>(ParseObject(_className))
      ..whereEqualTo('owner', user)
      ..orderByDescending('updatedAt');
    final response = await query.query();
    if (!response.success) {
      throw StateError(response.error?.message ?? 'Could not load UserData.');
    }

    for (final result in response.results ?? const []) {
      if (result is ParseObject) {
        return {
          'profile': result.get<dynamic>('profile'),
          'history': result.get<dynamic>('history'),
          'weights': result.get<dynamic>('weights'),
          'routines': result.get<dynamic>('routines'),
        };
      }
    }
    return null;
  }

  Future<void> _applyPayload(Map<String, dynamic> payload) async {
    _applyingRemoteData = true;
    try {
      ref
          .read(profileProvider.notifier)
          .update(Profile.fromJson(_asMap(payload['profile'])));

      final history = <Session>[];
      final rawHistory = payload['history'];
      if (rawHistory is List) {
        for (final value in rawHistory) {
          final json = _asMap(value);
          if (json.isEmpty) continue;
          try {
            history.add(Session.fromJson(json));
          } catch (error) {
            debugPrint('EVOLVE: invalid saved session skipped: $error');
          }
        }
      }
      ref.read(historyProvider.notifier).replaceAll(history);

      final weights = <double>[];
      final rawWeights = payload['weights'];
      if (rawWeights is List) {
        for (final value in rawWeights) {
          final weight = weightEntryFromJson(value);
          if (weight != null) weights.add(weight);
        }
      }
      ref.read(weightsProvider.notifier).replaceAll(weights);

      final rawRoutines = payload['routines'];
      final routines = <Routine>[];
      if (rawRoutines is List) {
        for (final value in rawRoutines) {
          final json = _asMap(value);
          if (json.isEmpty) continue;
          try {
            final routine = Routine.fromJson(json);
            if (routine.id.isNotEmpty && routine.name.isNotEmpty) {
              routines.add(routine);
            }
          } catch (error) {
            debugPrint('EVOLVE: invalid saved routine skipped: $error');
          }
        }
      } else {
        routines.addAll(seedRoutines);
      }
      if (routines.isEmpty) routines.addAll(seedRoutines);
      await ref.read(routinesProvider.notifier).replaceAll(routines);
    } finally {
      _applyingRemoteData = false;
    }
  }

  Map<String, dynamic> _defaultPayload() => {
        'profile': const Profile().toJson(),
        'history': <Map<String, dynamic>>[],
        'weights': <double>[],
        'routines': seedRoutines.map((routine) => routine.toJson()).toList(),
      };

  Map<String, dynamic> _snapshot() => {
        'profile': ref.read(profileProvider).toJson(),
        'history': ref
            .read(historyProvider)
            .map((session) => session.toJson())
            .toList(growable: false),
        'weights': ref
            .read(weightsProvider)
            .map(weightEntryToJson)
            .toList(growable: false),
        'routines': ref
            .read(routinesProvider)
            .map((routine) => routine.toJson())
            .toList(growable: false),
      };

  Future<_CachedData?> _readCache(String userId) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final encoded = preferences.getString(_cacheKey(userId));
      if (encoded == null || encoded.isEmpty) return null;

      final decoded = jsonDecode(encoded);
      if (decoded is! Map) {
        throw const FormatException('Saved user cache is not an object.');
      }
      final cache = _asMap(decoded);
      final data = _asMap(cache['data']);
      if (data.isEmpty) {
        throw const FormatException('Saved user cache has no data.');
      }
      return _CachedData(data, cache['pendingSync'] == true);
    } catch (error, stackTrace) {
      debugPrint('EVOLVE: local user cache could not be read: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  void _onDataChanged() {
    final userId = _activeUserId;
    if (_applyingRemoteData || !_dataLoaded || userId == null) return;

    _dirty = true;
    _changeVersion++;
    _queueCacheWrite(userId, _snapshot(), pendingSync: true);
    _scheduleCloudSave();
  }

  void _queueCacheWrite(
    String userId,
    Map<String, dynamic> data, {
    required bool pendingSync,
  }) {
    final encoded = jsonEncode({
      'data': data,
      'pendingSync': pendingSync,
      'cachedAt': DateTime.now().toUtc().toIso8601String(),
    });
    _cacheWriteQueue = _cacheWriteQueue.then((_) async {
      try {
        final preferences = await SharedPreferences.getInstance();
        final saved = await preferences.setString(_cacheKey(userId), encoded);
        if (saved && _activeUserId == userId) _hasCachedData = true;
        if (!saved) {
          debugPrint('EVOLVE: local user cache was not saved.');
        }
      } catch (error, stackTrace) {
        debugPrint('EVOLVE: local user cache could not be saved: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
  }

  Future<void> _clearCache(String userId) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_cacheKey(userId));
    } catch (error, stackTrace) {
      debugPrint('EVOLVE: local user cache could not be cleared: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  String _cacheKey(String userId) => '$_cachePrefix$userId';

  void _scheduleCloudSave() {
    if (!_dataLoaded || _activeUserId == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(_debounceDuration, () {
      unawaited(saveToCloud());
    });
  }

  void _ensureConnectivityListener() {
    if (_connectivitySubscription != null) return;
    try {
      _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
        _onConnectivityChanged,
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('EVOLVE: connectivity updates failed: $error');
          debugPrintStack(stackTrace: stackTrace);
        },
      );
    } catch (error, stackTrace) {
      debugPrint('EVOLVE: connectivity updates unavailable: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    if (!_dataLoaded ||
        _activeUserId == null ||
        results.every((result) => result == ConnectivityResult.none)) {
      return;
    }
    if (_dirty) {
      _saveTimer?.cancel();
      _saveTimer = Timer(Duration.zero, () {
        unawaited(saveToCloud());
      });
    } else {
      unawaited(_refreshFromCloud());
    }
  }

  Future<void> _refreshFromCloud() async {
    final user = _activeUser;
    final userId = _activeUserId;
    if (_refreshing || !_dataLoaded || user == null || userId == null) return;

    _refreshing = true;
    try {
      final data = await _fetchRemoteData(user);
      if (_activeUserId != userId) return;
      if (data == null) {
        if (_hasCachedData) {
          _dirty = true;
          _scheduleCloudSave();
        }
      } else if (!_dirty) {
        await _applyPayload(data);
        _queueCacheWrite(userId, data, pendingSync: false);
      }
    } catch (error, stackTrace) {
      debugPrint('EVOLVE: cloud refresh failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _refreshing = false;
    }
  }

  static Map<String, dynamic> _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return {
        for (final entry in value.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
    }
    return const {};
  }
}

class _CachedData {
  const _CachedData(this.data, this.pendingSync);

  final Map<String, dynamic> data;
  final bool pendingSync;
}

final cloudSyncProvider =
    NotifierProvider<CloudSyncN, CloudSyncState>(CloudSyncN.new);
