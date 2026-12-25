import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/xmly_models.dart';
import '../storage/app_storage.dart';
import 'app_log.dart';

/// Local favorites and recent plays for tracks supplied by music sources.
///
/// XMPlus deliberately keeps these separate from Ximalaya's server-side
/// favorites and cloud history, so switching accounts never mixes libraries.
class MusicLibrary extends ChangeNotifier {
  MusicLibrary({required this.storage}) {
    AppLog.instance.trace('lib/services/music_library.dart::new');
    _reload();
  }

  static const _maxFavorites = 300;
  static const _maxRecent = 40;

  final AppStorage storage;
  List<Track> _favorites = const [];
  List<Track> _recent = const [];
  Future<void>? _write;
  bool _disposed = false;
  String? error;

  List<Track> get favorites => List.unmodifiable(_favorites);
  List<Track> get recent => List.unmodifiable(_recent);

  bool isFavorite(String id) => _favorites.any((track) => track.id == id);

  void _reload() {
    final raw = storage.state['musicLibrary'];
    final value = raw is Map ? raw : const {};
    _favorites = _decode(value['favorites']);
    _recent = _decode(value['recent']);
  }

  List<Track> _decode(Object? value) {
    if (value is! List) return const [];
    final result = <Track>[];
    final seen = <String>{};
    for (final item in value) {
      if (item is! Map) continue;
      try {
        final track = Track.fromJson(Map<String, dynamic>.from(item));
        if (!track.isExternal || !seen.add(track.id)) continue;
        result.add(track);
      } on FormatException {
        // Ignore a damaged entry and keep the remaining library usable.
      } on ArgumentError {
        // Ignore a damaged entry and keep the remaining library usable.
      }
    }
    return result;
  }

  Future<void> toggleFavorite(Track track) async {
    if (!track.isExternal) return;
    final next = [..._favorites];
    final index = next.indexWhere((item) => item.id == track.id);
    if (index >= 0) {
      next.removeAt(index);
    } else {
      next.insert(0, track);
      if (next.length > _maxFavorites)
        next.removeRange(_maxFavorites, next.length);
    }
    _favorites = next;
    notifyListeners();
    await _persist();
  }

  Future<void> removeFavorite(String id) async {
    if (!_favorites.any((track) => track.id == id)) return;
    _favorites = [..._favorites]..removeWhere((track) => track.id == id);
    notifyListeners();
    await _persist();
  }

  Future<void> markPlayed(Track track) async {
    if (!track.isExternal) return;
    final next = [track, ..._recent.where((item) => item.id != track.id)];
    if (next.length > _maxRecent) next.removeRange(_maxRecent, next.length);
    _recent = next;
    notifyListeners();
    await _persist();
  }

  Future<void> clearRecent() async {
    if (_recent.isEmpty) return;
    _recent = const [];
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() {
    final previous = _write;
    final operation = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // A failed earlier write must not permanently block later changes.
        }
      }
      try {
        await storage.transaction((state) {
          state['musicLibrary'] = {
            'favorites': _favorites.map((track) => track.toJson()).toList(),
            'recent': _recent.map((track) => track.toJson()).toList(),
          };
        });
        error = null;
      } catch (failure, stack) {
        error = '保存失败，请检查存储空间';
        AppLog.instance.write(
          AppLogLevel.warning,
          'music_library',
          'Saving music library failed',
          error: failure,
          stackTrace: stack,
        );
        notifyListeners();
      }
    }();
    _write = operation;
    return operation.whenComplete(() {
      if (identical(_write, operation)) _write = null;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }
}
