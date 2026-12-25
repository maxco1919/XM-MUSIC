import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../models/music_models.dart';
import '../models/xmly_models.dart';
import 'app_log.dart';

/// Fetches public music metadata and resolves temporary playback URLs.
///
/// The provider logic is a Dart port of the public endpoints used by
/// [bili-fm](https://github.com/vst93/bili-fm) and
/// [Listen1](https://github.com/listen1/listen1). No provider SDK or cookie is
/// required for the free/anonymous paths. Paywalled tracks fail with a clear
/// message instead of bypassing access controls.
class MusicSourceService {
  MusicSourceService({HttpClient? client})
    : _client =
          client ??
          (HttpClient()..connectionTimeout = const Duration(seconds: 12));

  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const _requestTimeout = Duration(seconds: 16);
  static const _maxBodyBytes = 6 * 1024 * 1024;

  final HttpClient _client;
  String? _biliTicket;
  DateTime? _biliTicketAt;

  void close() {
    AppLog.instance.trace('lib/services/music_source_service.dart::close');
    _client.close(force: true);
  }

  Map<String, String> get _biliHeaders => {
    'User-Agent': _userAgent,
    'Referer': 'https://www.bilibili.com/',
    'Origin': 'https://www.bilibili.com',
    'Accept-Language': 'zh-CN,zh;q=0.9',
  };

  Future<BiliSearchPage> searchBilibili(
    String keyword, {
    int page = 1,
    int pageSize = 20,
  }) async {
    final query = keyword.trim();
    if (query.isEmpty) return const BiliSearchPage(items: [], hasMore: false);
    final safePage = page < 1 ? 1 : page;
    final safeSize = pageSize.clamp(1, 50);
    final ticket = await _getBiliTicket();
    final uri = Uri.https(
      'api.bilibili.com',
      '/x/web-interface/wbi/search/type',
      {
        'search_type': 'video',
        'page': '$safePage',
        'page_size': '$safeSize',
        'order': 'totalrank',
        'keyword': query,
      },
    );
    Map<String, dynamic> response;
    try {
      response = await _getJson(
        uri,
        headers: {
          ..._biliHeaders,
          'Referer': 'https://search.bilibili.com/video',
          'Origin': 'https://search.bilibili.com',
          if (ticket != null) 'Cookie': 'bili_ticket=$ticket',
        },
      );
    } on MusicSourceException {
      if (ticket == null) rethrow;
      _biliTicket = null;
      _biliTicketAt = null;
      response = await _getJson(
        uri,
        headers: {
          ..._biliHeaders,
          'Referer': 'https://search.bilibili.com/video',
          'Origin': 'https://search.bilibili.com',
        },
      );
    }
    _checkBili(response);
    final data = _map(response['data']);
    final rawItems = data['result'];
    final items = <BiliSearchResult>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        final item = _map(raw);
        final bvid = _string(item['bvid']);
        if (!RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(bvid)) continue;
        items.add(
          BiliSearchResult(
            bvid: bvid,
            aid: _int(item['aid']),
            title: _cleanTitle(_string(item['title'])),
            author: _string(item['author']),
            description: _cleanTitle(_string(item['description'])),
            coverUrl:
                _normalizeCover(_string(item['pic'])) ??
                Uri.parse('https://i0.hdslb.com/bfs/archive/placeholder.png'),
            duration: _parseClock(
              _string(item['duration']).isNotEmpty
                  ? _string(item['duration'])
                  : _string(item['length']),
            ),
            playCount: _int(item['play']),
          ),
        );
      }
    }
    final totalPages = _int(data['numPages']);
    return BiliSearchPage(
      items: items,
      hasMore: totalPages > 0 ? safePage < totalPages : items.isNotEmpty,
    );
  }

  Future<List<BiliSearchResult>> popularBilibili({int page = 1}) async {
    final response = await _getJson(
      Uri.https('api.bilibili.com', '/x/web-interface/popular', {
        'pn': '${page < 1 ? 1 : page}',
        'ps': '20',
      }),
      headers: _biliHeaders,
    );
    _checkBili(response);
    final data = _map(response['data']);
    final list = data['list'];
    final items = <BiliSearchResult>[];
    if (list is List) {
      for (final raw in list) {
        final item = _map(raw);
        final bvid = _string(item['bvid']);
        if (!RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(bvid)) continue;
        final owner = _map(item['owner']);
        final stat = _map(item['stat']);
        items.add(
          BiliSearchResult(
            bvid: bvid,
            aid: _int(item['aid']),
            title: _cleanTitle(_string(item['title'])),
            author: _string(owner['name']),
            description: _cleanTitle(_string(item['desc'])),
            coverUrl:
                _normalizeCover(_string(item['pic'])) ??
                Uri.parse('https://i0.hdslb.com/bfs/archive/placeholder.png'),
            duration: Duration(seconds: _int(item['duration'])),
            playCount: _int(stat['view']),
          ),
        );
      }
    }
    return items;
  }

  Future<BiliVideo> loadBiliVideo(String bvid) async {
    final id = bvid.trim();
    if (!RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(id)) {
      throw const MusicSourceException('invalid_bvid', '没有找到这个 B 站视频');
    }
    final response = await _getJson(
      Uri.https('api.bilibili.com', '/x/web-interface/view', {'bvid': id}),
      headers: _biliHeaders,
    );
    _checkBili(response);
    final data = _map(response['data']);
    final owner = _map(data['owner']);
    final stat = _map(data['stat']);
    final rawPages = data['pages'];
    final parts = <BiliPart>[];
    if (rawPages is List) {
      for (final raw in rawPages) {
        final item = _map(raw);
        final cid = _int(item['cid']);
        if (cid <= 0) continue;
        parts.add(
          BiliPart(
            cid: cid,
            page: _int(item['page']) > 0
                ? _int(item['page'])
                : parts.length + 1,
            title: _cleanTitle(_string(item['part'])),
            duration: Duration(seconds: _int(item['duration'])),
          ),
        );
      }
    }
    if (parts.isEmpty) {
      final cid = _int(data['cid']);
      if (cid > 0) {
        parts.add(
          BiliPart(
            cid: cid,
            page: 1,
            title: _cleanTitle(_string(data['title'])),
            duration: Duration(seconds: _int(data['duration'])),
          ),
        );
      }
    }
    if (parts.isEmpty) {
      throw const MusicSourceException('no_parts', '这个视频暂时无法播放');
    }
    return BiliVideo(
      bvid: id,
      aid: _int(data['aid']),
      title: _cleanTitle(_string(data['title'])),
      description: _cleanTitle(_string(data['desc'])),
      author: _string(owner['name']),
      coverUrl:
          _normalizeCover(_string(data['pic'])) ??
          Uri.parse('https://i0.hdslb.com/bfs/archive/placeholder.png'),
      duration: Duration(seconds: _int(data['duration'])),
      parts: List.unmodifiable(parts),
      viewCount: _int(stat['view']),
      likeCount: _int(stat['like']),
      coinCount: _int(stat['coin']),
      favoriteCount: _int(stat['favorite']),
    );
  }

  List<Track> tracksFromBiliVideo(BiliVideo video) {
    final multiPart = video.parts.length > 1;
    return [
      for (final part in video.parts)
        Track.external(
          source: 'bilibili',
          id: '${video.bvid}:${part.cid}',
          title: multiPart && part.title.isNotEmpty ? part.title : video.title,
          artist: video.author,
          album: video.title,
          duration: part.duration.inMilliseconds / 1000,
          coverUrl: video.coverUrl,
          intro: video.description,
          raw: {
            'bvid': video.bvid,
            'aid': video.aid,
            'cid': part.cid,
            'page': part.page,
            'page_title': part.title,
            'video_title': video.title,
            'view': video.viewCount,
            'like': video.likeCount,
          },
        ),
    ];
  }

  Future<List<Track>> searchNetease(String keyword, {int page = 1}) async {
    final query = keyword.trim();
    if (query.isEmpty) return const [];
    final uri = Uri.https('music.163.com', '/api/search/get/web', {
      's': query,
      'type': '1',
      'offset': '${((page < 1 ? 1 : page) - 1) * 20}',
      'limit': '20',
    });
    final response = await _getJson(
      uri,
      headers: {
        'User-Agent': _userAgent,
        'Referer': 'https://music.163.com/',
        'Accept-Language': 'zh-CN,zh;q=0.9',
      },
    );
    final code = _int(response['code']);
    if (code != 200 && code != 0) {
      throw const MusicSourceException(
        'netease_unavailable',
        '网易云音乐暂时无法搜索，请稍后重试',
      );
    }
    final result = _map(response['result']);
    final rawSongs = result['songs'];
    final tracks = <Track>[];
    if (rawSongs is List) {
      for (final raw in rawSongs) {
        final song = _map(raw);
        final id = _string(song['id']);
        if (id.isEmpty) continue;
        final album = _map(song['album']);
        final artists = song['artists'] ?? song['ar'];
        final names = <String>[];
        if (artists is List) {
          for (final artist in artists) {
            final name = _string(_map(artist)['name']);
            if (name.isNotEmpty) names.add(name);
          }
        }
        final durationMs = _int(song['duration'] ?? song['dt']);
        tracks.add(
          Track.external(
            source: 'netease',
            id: id,
            title: _cleanTitle(_string(song['name'])),
            artist: names.join(' / '),
            album: _cleanTitle(_string(album['name'])),
            duration: durationMs / 1000,
            coverUrl: _normalizeUrl(
              _string(album['picUrl'] ?? album['picUrl_str']),
            ),
            raw: {
              'song_id': id,
              'fee': _int(song['fee']),
              'alias': _string(song['alias']),
            },
          ),
        );
      }
    }
    return tracks;
  }

  Future<List<Track>> searchQQ(String keyword, {int page = 1}) async {
    final query = keyword.trim();
    if (query.isEmpty) return const [];
    final uri = Uri.https('c.y.qq.com', '/soso/fcgi-bin/client_search_cp', {
      'p': '${page < 1 ? 1 : page}',
      'n': '20',
      'w': query,
      'format': 'json',
    });
    final response = await _getJson(
      uri,
      headers: {
        'User-Agent': _userAgent,
        'Referer': 'https://y.qq.com/',
        'Accept-Language': 'zh-CN,zh;q=0.9',
      },
    );
    if (_int(response['code']) != 0) {
      throw const MusicSourceException('qq_unavailable', 'QQ 音乐暂时无法搜索，请稍后重试');
    }
    final data = _map(response['data']);
    final song = _map(data['song']);
    final rawSongs = song['list'];
    final tracks = <Track>[];
    if (rawSongs is List) {
      for (final raw in rawSongs) {
        final item = _map(raw);
        final mid = _string(item['songmid']);
        if (mid.isEmpty) continue;
        final singers = item['singer'];
        final names = <String>[];
        if (singers is List) {
          for (final singer in singers) {
            final name = _string(_map(singer)['name']);
            if (name.isNotEmpty) names.add(name);
          }
        }
        final albumMid = _string(item['albummid']);
        final pay = _map(item['pay']);
        tracks.add(
          Track.external(
            source: 'qq',
            id: mid,
            title: _cleanTitle(_string(item['songname'])),
            artist: names.join(' / '),
            album: _cleanTitle(_string(item['albumname'])),
            duration: _int(item['interval']).toDouble(),
            coverUrl: albumMid.isEmpty
                ? null
                : Uri.parse(
                    'https://y.gtimg.cn/music/photo_new/T002R300x300M000$albumMid.jpg',
                  ),
            raw: {
              'song_mid': mid,
              'song_id': _int(item['songid']),
              'payplay': _int(pay['payplay']),
            },
          ),
        );
      }
    }
    return tracks;
  }

  Future<ExternalAudio> resolve(Track track) async {
    if (!track.isExternal) {
      throw const MusicSourceException('not_external', '这不是外部音乐');
    }
    switch (track.source) {
      case 'bilibili':
        return _resolveBilibili(track);
      case 'netease':
        return _resolveNetease(track);
      case 'qq':
        return _resolveQQ(track);
      default:
        throw MusicSourceException('unsupported_source', '暂不支持这个音乐来源');
    }
  }

  Future<ExternalAudio> _resolveBilibili(Track track) async {
    var aid = _int(track.raw['aid']);
    var cid = _int(track.raw['cid']);
    if (aid <= 0 || cid <= 0) {
      // Older locally saved progress entries may only carry the namespaced
      // id. Refresh the small video metadata instead of failing playback.
      final idParts = track.externalId.split(':');
      final bvid = _string(track.raw['bvid']).isNotEmpty
          ? _string(track.raw['bvid'])
          : idParts.first;
      final video = await loadBiliVideo(bvid);
      aid = video.aid;
      if (cid <= 0) {
        final wanted = idParts.length > 1 ? int.tryParse(idParts[1]) : null;
        var matched = 0;
        for (final part in video.parts) {
          if (part.cid == wanted) {
            matched = part.cid;
            break;
          }
        }
        cid = matched > 0 ? matched : video.parts.first.cid;
      }
    }
    if (aid <= 0 || cid <= 0) {
      throw const MusicSourceException(
        'invalid_bilibili_track',
        '这个 B 站视频暂时无法播放',
      );
    }
    final mediaHeaders = {
      'User-Agent': _userAgent,
      'Referer': 'https://www.bilibili.com/',
    };
    final uri = Uri.https('api.bilibili.com', '/x/player/playurl', {
      'avid': '$aid',
      'cid': '$cid',
      'qn': '0',
      'fnval': '16',
      'fourk': '1',
      'type': 'json',
    });
    // Prefer the highest-bitrate AAC-LC DASH audio track. Any failure here
    // falls through to the lower-quality html5 durl, which some videos require.
    try {
      final response = await _getJson(uri, headers: _biliHeaders);
      if (_int(response['code']) == 0) {
        final data = _map(response['data']);
        final dash = _map(data['dash']);
        final audios = dash['audio'];
        String? best;
        var bestBandwidth = -1;
        if (audios is List) {
          for (final raw in audios) {
            final audio = _map(raw);
            final codecs = _string(audio['codecs']);
            final baseUrl = _string(audio['baseUrl'] ?? audio['base_url']);
            final bandwidth = _int(audio['bandwidth']);
            if (codecs.startsWith('mp4a.40.2') &&
                baseUrl.isNotEmpty &&
                bandwidth > bestBandwidth) {
              best = baseUrl;
              bestBandwidth = bandwidth;
            }
          }
        }
        final selected = _normalizeCover(best ?? '');
        if (selected != null) {
          return ExternalAudio(uri: selected, headers: mediaHeaders);
        }
      }
    } on MusicSourceException {
      // Fall through to the html5 endpoint below.
    }
    try {
      final fallback = await _getJson(
        Uri.https('api.bilibili.com', '/x/player/playurl', {
          'avid': '$aid',
          'cid': '$cid',
          'qn': '0',
          'type': 'json',
          'platform': 'html5',
        }),
        headers: _biliHeaders,
      );
      if (_int(fallback['code']) == 0) {
        final data = _map(fallback['data']);
        final durl = data['durl'];
        if (durl is List && durl.isNotEmpty) {
          final selected = _normalizeCover(_string(_map(durl.first)['url']));
          if (selected != null) {
            return ExternalAudio(uri: selected, headers: mediaHeaders);
          }
        }
      }
    } on MusicSourceException {
      // Report one clear playback error below.
    }
    throw const MusicSourceException('bilibili_unavailable', '这个视频暂时无法播放');
  }

  Future<ExternalAudio> _resolveNetease(Track track) async {
    final id = _string(track.raw['song_id']).isNotEmpty
        ? _string(track.raw['song_id'])
        : track.externalId;
    final headers = {
      'User-Agent': _userAgent,
      'Referer': 'https://music.163.com/',
    };
    // The public v1 endpoint reports a playable URL and an explicit null URL
    // for restricted songs. Use it first, then fall back to the legacy outer
    // redirect for networks where v1 is unavailable.
    try {
      final api = await _getJson(
        Uri.https('music.163.com', '/api/song/enhance/player/url/v1', {
          'ids': '[$id]',
          'level': 'standard',
          'encodeType': 'mp3',
        }),
        headers: headers,
      );
      final data = api['data'];
      if (_int(api['code']) == 200 && data is List && data.isNotEmpty) {
        final selected = _normalizeCover(_string(_map(data.first)['url']));
        if (selected != null) {
          return ExternalAudio(uri: selected, headers: headers);
        }
      }
    } on MusicSourceException {
      // Try the redirect endpoint below.
    }
    final outer = Uri.https('music.163.com', '/song/media/outer/url', {
      'id': '$id.mp3',
    });
    try {
      final request = await _client.getUrl(outer);
      request.followRedirects = true;
      request.maxRedirects = 5;
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-1');
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(_requestTimeout);
      final rawFinalUri = response.redirects.isNotEmpty
          ? response.redirects.last.location
          : outer;
      final finalUri =
          _normalizeCover(rawFinalUri.toString()) ?? rawFinalUri;
      final mime = response.headers.contentType?.mimeType ?? '';
      final status = response.statusCode;
      try {
        await response.drain<void>().timeout(const Duration(seconds: 4));
      } catch (_) {
        // A tiny range probe may be aborted by the CDN; headers are enough.
      }
      if (status < 400 &&
          (mime.startsWith('audio/') ||
              mime.startsWith('video/') ||
              mime == 'application/octet-stream')) {
        return ExternalAudio(uri: finalUri, headers: headers);
      }
    } on MusicSourceException {
      rethrow;
    } catch (_) {
      // Report the friendly restriction message below.
    }
    throw const MusicSourceException(
      'netease_unavailable',
      '这首歌暂无免费播放地址，可能需要登录或会员',
    );
  }

  Future<ExternalAudio> _resolveQQ(Track track) async {
    final mid = _string(track.raw['song_mid']).isNotEmpty
        ? _string(track.raw['song_mid'])
        : track.externalId;
    const guid = '780782017';
    final payload = {
      'req_0': {
        'module': 'vkey.GetVkeyServer',
        'method': 'CgiGetVkey',
        'param': {
          'guid': guid,
          'songmid': [mid],
          'songtype': [0],
          'uin': '0',
          'loginflag': 1,
          'platform': '20',
        },
      },
      'comm': {'uin': 0, 'format': 'json', 'ct': 24, 'cv': 0},
    };
    final headers = {
      'User-Agent': _userAgent,
      'Referer': 'https://y.qq.com/',
      'Accept-Language': 'zh-CN,zh;q=0.9',
    };
    final response = await _getJson(
      Uri.https('u.y.qq.com', '/cgi-bin/musicu.fcg'),
      method: 'POST',
      body: jsonEncode(payload),
      headers: {...headers, 'Content-Type': 'application/json'},
    );
    if (_int(response['code']) != 0) {
      throw const MusicSourceException('qq_unavailable', 'QQ 音乐暂时无法获取播放地址');
    }
    final req = _map(response['req_0']);
    final data = _map(req['data']);
    final infos = data['midurlinfo'];
    if (_int(req['code']) == 0 && infos is List && infos.isNotEmpty) {
      final purl = _string(_map(infos.first)['purl']);
      if (purl.isNotEmpty) {
        final sipList = data['sip'];
        final sip = sipList is List && sipList.isNotEmpty
            ? _string(sipList.first)
            : 'https://aqqmusic.tc.qq.com/';
      final base = sip.endsWith('/') ? sip : '$sip/';
      final secureBase = base.startsWith('http://')
          ? 'https://${base.substring(7)}'
          : base;
      final resolved = _normalizeUrl('$secureBase$purl');
        if (resolved != null)
          return ExternalAudio(uri: resolved, headers: headers);
      }
    }
    throw const MusicSourceException('qq_unavailable', '这首歌暂无免费播放地址，可能需要登录或会员');
  }

  Future<String?> _getBiliTicket() async {
    final now = DateTime.now();
    if (_biliTicket != null &&
        _biliTicketAt != null &&
        now.difference(_biliTicketAt!) < const Duration(hours: 6)) {
      return _biliTicket;
    }
    try {
      final ts = '${now.millisecondsSinceEpoch ~/ 1000}';
      final sign = Hmac(
        sha256,
        utf8.encode('XgwSnGZ1p'),
      ).convert(utf8.encode('ts$ts')).toString();
      final uri = Uri.https(
        'api.bilibili.com',
        '/bapis/bilibili.api.ticket.v1.Ticket/GenWebTicket',
        {'key_id': 'ec02', 'hexsign': sign, 'context[ts]': ts, 'csrf': ''},
      );
      final response = await _getJson(
        uri,
        method: 'POST',
        headers: {'User-Agent': _userAgent},
      );
      final data = _map(response['data']);
      final ticket = _string(data['ticket']);
      if (_int(response['code']) == 0 && ticket.isNotEmpty) {
        _biliTicket = ticket;
        _biliTicketAt = now;
        return ticket;
      }
    } catch (_) {
      // Search can still work with a plain request on some networks.
    }
    return null;
  }

  void _checkBili(Map<String, dynamic> response) {
    final code = _int(response['code']);
    if (code == 0) return;
    final message = code == -412
        ? '访问过于频繁，请稍后再试'
        : code == -101
        ? '需要登录后才能查看'
        : 'B 站内容加载失败，请稍后重试';
    throw MusicSourceException('bilibili_$code', message);
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    Map<String, String> headers = const {},
    String method = 'GET',
    String? body,
  }) async {
    try {
      final request = await _client.openUrl(method, uri);
      request.followRedirects = true;
      request.maxRedirects = 5;
      headers.forEach(request.headers.set);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/json,text/plain,*/*',
      );
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(body);
      }
      final response = await request.close().timeout(_requestTimeout);
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(_requestTimeout)) {
        builder.add(chunk);
        if (builder.length > _maxBodyBytes) {
          throw const MusicSourceException(
            'response_too_large',
            '返回内容过大，请稍后重试',
          );
        }
      }
      final bytes = builder.takeBytes();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw MusicSourceException(
          'http_${response.statusCode}',
          response.statusCode == 429 ? '访问过于频繁，请稍后再试' : '服务暂时不可用，请稍后重试',
        );
      }
      final decoded = utf8.decode(bytes, allowMalformed: true).trim();
      final parsed = jsonDecode(decoded);
      if (parsed is! Map) {
        throw const MusicSourceException('invalid_response', '返回内容格式无效');
      }
      return Map<String, dynamic>.from(parsed);
    } on MusicSourceException {
      rethrow;
    } on TimeoutException {
      throw const MusicSourceException('timeout', '网络超时，请稍后重试');
    } on SocketException {
      throw const MusicSourceException('offline', '网络不可用，请检查连接');
    } on HandshakeException {
      throw const MusicSourceException('offline', '网络连接失败，请稍后重试');
    } on FormatException {
      throw const MusicSourceException('invalid_response', '内容解析失败，请稍后重试');
    } catch (error, stack) {
      AppLog.instance.write(
        AppLogLevel.warning,
        'music',
        'Music source request failed',
        error: error,
        stackTrace: stack,
      );
      throw const MusicSourceException('network', '加载失败，请稍后重试');
    }
  }

  static Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  static String _string(Object? value) => value == null ? '' : value.toString();

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static Uri? _normalizeUrl(String value) {
    if (value.isEmpty) return null;
    final normalized = value.startsWith('//') ? 'https:$value' : value;
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  static Uri? _normalizeCover(String value) {
    final uri = _normalizeUrl(value);
    return uri != null && uri.scheme == 'http'
        ? uri.replace(scheme: 'https')
        : uri;
  }

  static String _cleanTitle(String value) {
    var text = value
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static Duration _parseClock(String value) {
    final parts = value
        .split(':')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
    if (parts.isEmpty) return Duration.zero;
    if (parts.length == 1) return Duration(seconds: parts.first);
    if (parts.length == 2) {
      return Duration(minutes: parts[0], seconds: parts[1]);
    }
    return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
  }
}
