import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// A capability-token loopback URL for one short-lived external audio stream.
class RemoteAudioMount {
  const RemoteAudioMount({required this.key, required this.uri});

  final String key;
  final Uri uri;
}

class _RemoteSource {
  const _RemoteSource(this.uri, this.headers);

  final Uri uri;
  final Map<String, String> headers;
}

/// Loopback-only Range proxy for temporary music-source URLs.
///
/// The media driver only accepts local/loopback sources. This proxy keeps that
/// boundary intact while forwarding provider headers and byte ranges upstream.
/// Mounts are held in memory and never persisted.
class RemoteAudioProxy {
  RemoteAudioProxy._(this._server, this._token)
    : _client = HttpClient()..autoUncompress = false;

  final HttpServer _server;
  final String _token;
  final HttpClient _client;
  final _mounts = <String, _RemoteSource>{};
  final _random = Random.secure();
  bool _closed = false;

  static Future<RemoteAudioProxy> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final random = Random.secure();
    final token = base64UrlEncode(
      List<int>.generate(32, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
    final proxy = RemoteAudioProxy._(server, token);
    server.listen((request) {
      unawaited(proxy._serve(request));
    });
    return proxy;
  }

  RemoteAudioMount mount(Uri uri, {Map<String, String> headers = const {}}) {
    if (_closed) throw StateError('音频代理已关闭');
    if (!const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw ArgumentError('无效的音频地址');
    }
    final key = base64UrlEncode(
      List<int>.generate(24, (_) => _random.nextInt(256)),
    ).replaceAll('=', '');
    _mounts[key] = _RemoteSource(uri, Map.unmodifiable(headers));
    return RemoteAudioMount(
      key: key,
      uri: Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: _server.port,
        path: '/$_token/$key',
      ),
    );
  }

  void unmount(String key) {
    _mounts.remove(key);
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    var headersSent = false;
    try {
      final segments = request.uri.pathSegments;
      final source =
          segments.length == 2 && segments[0] == _token && !request.uri.hasQuery
          ? _mounts[segments[1]]
          : null;
      if (source == null || request.headers.value('origin') != null) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        response.headers.set(HttpHeaders.allowHeader, 'HEAD, GET');
        await response.close();
        return;
      }
      final upstreamRequest = await _client.openUrl(request.method, source.uri);
      upstreamRequest.followRedirects = true;
      upstreamRequest.maxRedirects = 5;
      source.headers.forEach(upstreamRequest.headers.set);
      upstreamRequest.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) {
        upstreamRequest.headers.set(HttpHeaders.rangeHeader, range);
      }
      final upstream = await upstreamRequest.close();
      response.statusCode = upstream.statusCode;
      for (final name in const [
        HttpHeaders.contentTypeHeader,
        HttpHeaders.contentLengthHeader,
        HttpHeaders.contentRangeHeader,
        HttpHeaders.lastModifiedHeader,
        HttpHeaders.etagHeader,
        HttpHeaders.cacheControlHeader,
        'accept-ranges',
      ]) {
        final value = upstream.headers.value(name);
        if (value != null) response.headers.set(name, value);
      }
      headersSent = true;
      if (request.method == 'HEAD') {
        await response.close();
        await upstream.drain<void>();
        return;
      }
      await response.addStream(upstream);
      await response.close();
    } catch (_) {
      if (!headersSent) {
        try {
          response.statusCode = HttpStatus.badGateway;
        } catch (_) {
          // Headers were already sent by another path.
        }
      }
      try {
        await response.close();
      } catch (_) {
        // The listener disconnected or the response was already closed.
      }
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _mounts.clear();
    _client.close(force: true);
    await _server.close(force: true);
  }
}
