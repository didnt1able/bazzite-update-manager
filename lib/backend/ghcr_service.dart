import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/ostree_models.dart';
import 'input_validator.dart';

class GhcrService {
  GhcrService({HttpClient? httpClient})
      : _client = httpClient ?? HttpClient() {
    _client.connectionTimeout = const Duration(seconds: 12);
  }

  static const Duration requestTimeout = Duration(seconds: 20);
  static const int maxTokenResponseBytes = 64 * 1024; // 64 KiB
  static const int maxTagListResponseBytes = 2 * 1024 * 1024; // 2 MiB

  final HttpClient _client;

  void close({bool force = false}) {
    _client.close(force: force);
  }

  Future<List<GhcrTag>> fetchTags(
    String repository, {
    String registry = 'ghcr.io',
    int maxPages = 10,
  }) async {
    final validRegistry = InputValidator.validateRegistry(registry);
    final validRepo = InputValidator.validateRepository(repository);
    final token = await _fetchAnonymousToken(validRepo, registry: validRegistry);
    final rawTags = <String>[];
    Uri? nextUri = Uri.https(
      validRegistry,
      '/v2/$validRepo/tags/list',
      {'n': '1000'},
    );

    var page = 0;
    while (nextUri != null && page < maxPages) {
      final req = await _client.getUrl(nextUri).timeout(requestTimeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(requestTimeout);
      final body = await _readBoundedUtf8(resp, maxTagListResponseBytes);

      if (resp.statusCode != 200) {
        throw HttpException(
          'Registry tag list failed (HTTP ${resp.statusCode})',
          uri: nextUri,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected JSON type in registry tag list');
      }
      final tagsField = decoded['tags'];
      if (tagsField != null && tagsField is! List<dynamic>) {
        throw const FormatException('Unexpected "tags" field in registry response');
      }
      final pageTags = (tagsField as List<dynamic>? ?? const [])
          .whereType<String>();
      rawTags.addAll(pageTags);

      final linkHeader = resp.headers.value('link');
      nextUri = parseNextLink(linkHeader, validRegistry);
      page++;
    }

    final clean = rawTags
        .where((t) =>
            !t.startsWith('sha256-') &&
            !t.endsWith('.sig') &&
            !t.endsWith('.att') &&
            !t.endsWith('.sbom') &&
            _isSafeTag(t))
        .map(GhcrTag.parse)
        .toList()
      ..sort(GhcrTag.compareNewestFirst);

    return clean;
  }

  static bool _isSafeTag(String tag) {
    try {
      InputValidator.validateTag(tag);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String> _fetchAnonymousToken(
    String repository, {
    required String registry,
  }) async {
    final uri = Uri.https(
      registry,
      '/token',
      {'scope': 'repository:$repository:pull'},
    );
    final req = await _client.getUrl(uri).timeout(requestTimeout);
    req.followRedirects = false;
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final resp = await req.close().timeout(requestTimeout);
    final body = await _readBoundedUtf8(resp, maxTokenResponseBytes);
    if (resp.statusCode != 200) {
      throw HttpException(
        'Failed to acquire anonymous registry token (HTTP ${resp.statusCode})',
        uri: uri,
      );
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected JSON type in registry token response');
    }
    final token = decoded['token'];
    if (token is! String || token.isEmpty) {
      throw const FormatException('Empty token in registry response');
    }
    return token;
  }

  /// Reads an HTTP response body as UTF-8 while enforcing [maxBytes] and
  /// [requestTimeout] to prevent unbounded memory consumption or hung reads.
  static Future<String> _readBoundedUtf8(
    HttpClientResponse resp,
    int maxBytes,
  ) async {
    final bytes = <int>[];
    await for (final chunk in resp.timeout(requestTimeout)) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const HttpException('Registry response exceeded maximum allowed size');
      }
      bytes.addAll(chunk);
    }
    return const Utf8Decoder(allowMalformed: true).convert(bytes);
  }

  /// Parses an RFC 5988 `Link` header with `rel="next"`, enforcing HTTPS-only
  /// and same-authority (host + port) as [registry] so Bearer tokens can never
  /// be leaked to an attacker-controlled host or downgraded to HTTP.
  static Uri? parseNextLink(String? linkHeader, String registry) {
    if (linkHeader == null || !linkHeader.contains('rel="next"')) return null;
    final match = RegExp(r'<([^>]+)>').firstMatch(linkHeader);
    if (match == null) return null;
    final target = match.group(1)!.trim();
    if (target.isEmpty) return null;

    final expected = Uri.https(registry, '/');
    final Uri parsed;
    if (target.startsWith('/')) {
      parsed = expected.resolve(target);
    } else {
      parsed = Uri.parse(target);
    }

    if (parsed.scheme != 'https') return null;
    if (parsed.host.toLowerCase() != expected.host.toLowerCase()) return null;
    if (parsed.port != expected.port) return null;
    if (parsed.userInfo.isNotEmpty) return null;
    return parsed;
  }
}
