import 'dart:convert';
import 'dart:io';

import '../models/ostree_models.dart';

class GhcrService {
  GhcrService({HttpClient? httpClient})
      : _client = httpClient ?? HttpClient() {
    _client.connectionTimeout = const Duration(seconds: 12);
  }

  final HttpClient _client;

  Future<List<GhcrTag>> fetchTags(
    String repository, {
    String registry = 'ghcr.io',
    int maxPages = 10,
  }) async {
    final token = await _fetchAnonymousToken(repository, registry: registry);
    final rawTags = <String>[];
    Uri? nextUri = Uri.https(
      registry,
      '/v2/$repository/tags/list',
      {'n': '1000'},
    );

    var page = 0;
    while (nextUri != null && page < maxPages) {
      final req = await _client.getUrl(nextUri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();

      if (resp.statusCode != 200) {
        throw HttpException(
          'Registry tag list failed (${resp.statusCode}): $body',
          uri: nextUri,
        );
      }

      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final pageTags = (decoded['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString());
      rawTags.addAll(pageTags);

      final linkHeader = resp.headers.value('link');
      nextUri = _parseNextLink(linkHeader, registry);
      page++;
    }

    final clean = rawTags
        .where((t) =>
            !t.startsWith('sha256-') &&
            !t.endsWith('.sig') &&
            !t.endsWith('.att') &&
            !t.endsWith('.sbom'))
        .map(GhcrTag.parse)
        .toList()
      ..sort(GhcrTag.compareNewestFirst);

    return clean;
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
    final req = await _client.getUrl(uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) {
      throw HttpException(
        'Failed to acquire anonymous token (${resp.statusCode})',
        uri: uri,
      );
    }
    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final token = decoded['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const FormatException('Empty token in GHCR response');
    }
    return token;
  }

  Uri? _parseNextLink(String? linkHeader, String registry) {
    if (linkHeader == null || !linkHeader.contains('rel="next"')) return null;
    final match = RegExp(r'<([^>]+)>').firstMatch(linkHeader);
    if (match == null) return null;
    final target = match.group(1)!;
    if (target.startsWith('http://') || target.startsWith('https://')) {
      return Uri.parse(target);
    }
    return Uri.parse('https://$registry$target');
  }
}
