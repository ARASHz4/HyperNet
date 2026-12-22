import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_vless/flutter_vless.dart';
import 'package:hyper_net/models/subscription.dart';

class ParseSubscription {
  Subscription? subscription({required String subscriptionUrl, required dynamic data, required Map<String, List<String>> headers}) {
    if (data is String) {
      final configs = _parseConfigs(data);
      if (configs.isEmpty) {
        return null;
      }

      String? title;
      String? user;
      String? announce;
      String? announceUrl;
      String? supportUrl;

      String? titleHeader = headers["profile-title"]?.firstOrNull;
      if (titleHeader != null) {
        title = _decodeHeaderValue(titleHeader);
      }

      String? contentDispositionHeader = headers["content-disposition"]?.firstOrNull;
      if (contentDispositionHeader != null) {
        contentDispositionHeader = contentDispositionHeader.replaceFirst('attachment; filename=', '');
        contentDispositionHeader = contentDispositionHeader.replaceAll("\"", '');
        if (contentDispositionHeader.isNotEmpty) {
          user = contentDispositionHeader;
        }
      }

      String? announceHeader = headers["announce"]?.firstOrNull;
      if (announceHeader != null) {
        announce = _decodeHeaderValue(announceHeader);
      }

      announceUrl = headers["announce-url"]?.firstOrNull;

      supportUrl = headers["support-url"]?.firstOrNull;

      int? usedBytes;
      int? totalBytes;
      DateTime? expireAt;

      final userInfo = headers["subscription-userinfo"]?.firstOrNull;
      if (userInfo != null) {
        final parts = <String, String>{};
        for (final part in userInfo.split(';')) {
          final index = part.indexOf('=');
          if (index > 0) {
            parts[part.substring(0, index).trim()] =
                part.substring(index + 1).trim();
          }
        }

        final upload = int.tryParse(parts['upload'] ?? '') ?? 0;
        final download = int.tryParse(parts['download'] ?? '') ?? 0;
        usedBytes = upload + download;
        totalBytes = int.tryParse(parts['total'] ?? '');
        final expire = int.tryParse(parts['expire'] ?? '');
        if (expire != null) {
          expireAt = DateTime.fromMillisecondsSinceEpoch(expire * 1000);
        }
      }

      return Subscription(
        url: subscriptionUrl,
        configs: configs,
        title: title,
        user: user,
        announce: announce,
        announceUrl: announceUrl,
        supportUrl: supportUrl,
        usedBytes: usedBytes,
        totalBytes: totalBytes,
        expireAt: expireAt,
      );
    }

    return null;
  }

  /// Parses a subscription payload.
  ///
  /// The payload may be plain share-link lines, base64/base64url text (with
  /// or without padding and surrounding whitespace), raw Xray JSON, sing-box
  /// JSON or Clash YAML. [FlutterVless.parseMany] already handles all of
  /// those, so the payload is handed to it as-is instead of being decoded
  /// manually first. If it rejects the payload (e.g. one malformed line
  /// among valid ones), fall back to parsing line by line and keep every
  /// valid config.
  List<FlutterVlessURL> _parseConfigs(String data) {
    final trimmed = data.trim();
    if (trimmed.isEmpty) {
      return const [];
    }

    try {
      return FlutterVless.parseMany(trimmed);
    } catch (ex, stackTrace) {
      if (kDebugMode) {
        print("parseMany failed: $ex\n$stackTrace\n"
            "falling back to per-line parsing");
      }
    }

    final candidates = <String>[trimmed];
    final decoded = _tryDecodeBase64(trimmed);
    if (decoded != null && decoded.trim() != trimmed) {
      candidates.add(decoded);
    }

    final configs = <FlutterVlessURL>[];
    for (final candidate in candidates) {
      for (final rawLine in candidate.split(RegExp(r'[\r\n]+'))) {
        final line = rawLine.trim();
        if (line.isEmpty || line.startsWith('#')) {
          continue;
        }
        try {
          configs.add(FlutterVless.parse(line));
        } catch (_) {
          // Skip the malformed entry, keep the rest of the subscription.
        }
      }
      if (configs.isNotEmpty) {
        break;
      }
    }

    return configs;
  }

  /// Lenient base64/base64url decode: tolerates missing padding and the
  /// URL-safe alphabet. Returns null when the input is not base64/UTF-8.
  String? _tryDecodeBase64(String input) {
    var normalized = input.replaceAll(RegExp(r'\s+'), '');
    normalized = normalized.replaceAll('-', '+').replaceAll('_', '/');
    if (normalized.length % 4 > 0) {
      normalized += '=' * (4 - normalized.length % 4);
    }

    try {
      return utf8.decode(base64Decode(normalized));
    } catch (_) {
      return null;
    }
  }

  /// Decodes a `base64:`-prefixed header value. Providers that send plain
  /// text instead of base64 keep their original value.
  String? _decodeHeaderValue(String value) {
    final stripped = value.replaceFirst('base64:', '');
    return _tryDecodeBase64(stripped) ?? stripped;
  }
}
