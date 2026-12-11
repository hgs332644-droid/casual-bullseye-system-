import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// 通信エラー (ユーザーにそのまま表示できる日本語メッセージ付き)。
class FetchException implements Exception {
  const FetchException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class HttpResult {
  const HttpResult({
    required this.statusCode,
    required this.body,
    required this.headers,
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;

  bool get notModified => statusCode == 304;
  String? get etag => headers['etag'];
  String? get lastModified => headers['last-modified'];
}

/// フィード取得用の HTTP クライアント。
class FeedHttp {
  FeedHttp({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Duration timeout = Duration(seconds: 25);
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0 Safari/537.36 OshiNotifier/1.0';

  /// [url] を GET する。2xx と 304 以外は [FetchException]。
  Future<HttpResult> get(
    String url, {
    String? etag,
    String? lastModified,
    bool html = false,
  }) async {
    final Uri uri;
    try {
      uri = Uri.parse(url);
    } on FormatException {
      throw FetchException('URL が正しくありません: $url');
    }
    final headers = <String, String>{
      'User-Agent': userAgent,
      'Accept': html
          ? 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
          : 'application/rss+xml, application/atom+xml, application/feed+json, '
                'application/xml;q=0.9, text/xml;q=0.9, */*;q=0.5',
      'Accept-Language': 'ja,en;q=0.8',
      'If-None-Match': ?etag,
      'If-Modified-Since': ?lastModified,
    };
    // YouTube の同意画面 (EU) を回避
    if (uri.host.endsWith('youtube.com')) {
      headers['Cookie'] = 'SOCS=CAI; CONSENT=YES+1';
    }

    final http.Response res;
    try {
      res = await _client.get(uri, headers: headers).timeout(timeout);
    } on TimeoutException {
      throw const FetchException('タイムアウトしました');
    } on SocketException catch (e) {
      throw FetchException('接続できませんでした (${e.message})');
    } on HandshakeException {
      throw const FetchException('SSL 接続に失敗しました');
    } on http.ClientException catch (e) {
      throw FetchException('通信エラー (${e.message})');
    }

    if (res.statusCode == 304) {
      return HttpResult(statusCode: 304, body: '', headers: res.headers);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw FetchException(
        _statusMessage(res.statusCode),
        statusCode: res.statusCode,
      );
    }
    return HttpResult(
      statusCode: res.statusCode,
      body: utf8.decode(res.bodyBytes, allowMalformed: true),
      headers: res.headers,
    );
  }

  static String _statusMessage(int code) {
    switch (code) {
      case 401:
      case 403:
        return 'アクセスが拒否されました (HTTP $code)';
      case 404:
        return 'ページが見つかりません (HTTP 404)';
      case 429:
        return 'アクセスが多すぎるため制限されています (HTTP 429)';
      case 503:
        return 'サービスが一時的に利用できません (HTTP 503)';
      default:
        return code >= 500
            ? 'サーバーエラー (HTTP $code)'
            : '取得に失敗しました (HTTP $code)';
    }
  }

  void close() => _client.close();
}
