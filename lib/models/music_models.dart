/// Shared models for the music sources added to XMPlus.
///
/// The original Listen1 and Bili FM implementations use different runtimes.
/// These small, immutable models keep their data at the playback boundary so
/// every source can use XMPlus's existing queue and audio controls.
library;

enum MusicSource { bilibili, netease, qq }

extension MusicSourceKey on MusicSource {
  String get key => name;

  static MusicSource? tryParse(Object? value) {
    if (value is! String) return null;
    for (final source in MusicSource.values) {
      if (source.name == value) return source;
    }
    return null;
  }
}

class MusicSourceException implements Exception {
  const MusicSourceException(this.code, this.message);

  final String code, message;

  @override
  String toString() => message;
}

class BiliSearchResult {
  const BiliSearchResult({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.duration,
    required this.playCount,
    this.description = '',
  });

  final String bvid, title, author, description;
  final int aid, playCount;
  final Uri coverUrl;
  final Duration duration;
}

class BiliSearchPage {
  const BiliSearchPage({required this.items, required this.hasMore});

  final List<BiliSearchResult> items;
  final bool hasMore;
}

class BiliPart {
  const BiliPart({
    required this.cid,
    required this.page,
    required this.title,
    required this.duration,
  });

  final int cid, page;
  final String title;
  final Duration duration;
}

class BiliVideo {
  const BiliVideo({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.description,
    required this.author,
    required this.coverUrl,
    required this.duration,
    required this.parts,
    required this.viewCount,
    required this.likeCount,
    required this.coinCount,
    required this.favoriteCount,
  });

  final String bvid, title, description, author;
  final int aid, viewCount, likeCount, coinCount, favoriteCount;
  final Uri coverUrl;
  final Duration duration;
  final List<BiliPart> parts;
}

class ExternalAudio {
  const ExternalAudio({required this.uri, this.headers = const {}});

  final Uri uri;
  final Map<String, String> headers;
}
