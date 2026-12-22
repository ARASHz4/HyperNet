import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hyper_net/http/http_subscription.dart';
import 'package:hyper_net/http/models/http_response.dart';

void main() {
  late HttpServer server;
  late String baseUrl;

  const goodLine1 = 'vless://11111111-1111-1111-1111-111111111111@example.com:443'
      '?security=tls&type=tcp#good1';
  const goodLine2 = 'vless://22222222-2222-2222-2222-222222222222@example.com:443'
      '?security=tls&type=tcp#good2';

  // A VMess config whose `sni` is a list instead of a string. The parser in
  // flutter_vless casts it with `as String?`, which throws a TypeError and
  // used to reject the whole subscription.
  final badVmessLine = 'vmess://${base64Encode(utf8.encode(jsonEncode({
        'v': '2',
        'ps': 'bad',
        'add': 'example.com',
        'port': '443',
        'id': '11111111-1111-1111-1111-111111111111',
        'aid': '0',
        'net': 'ws',
        'host': 'cdn.example.com',
        'path': '/ws',
        'tls': 'tls',
        'sni': ['cdn.example.com'],
      })))}';

  HttpSubscription client() => HttpSubscription();

  setUpAll(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.host}:${server.port}';

    final goodPayload =
        base64Url.encode(utf8.encode('$goodLine1\n$goodLine2')).replaceAll('=', '');
    final mixedPayload = base64Encode(
        utf8.encode('$goodLine1\n$badVmessLine\n$goodLine2'));

    server.listen((request) async {
      switch (request.uri.path) {
        case '/sub/good':
          request.response.headers.set(
              'profile-title',
              'base64:${base64Url.encode(utf8.encode('My Sub'))}');
          request.response.headers.set('subscription-userinfo',
              'upload=100; download=200; total=1000; expire=1893456000');
          request.response.write(goodPayload);
        case '/sub/mixed':
          request.response.write(mixedPayload);
        case '/sub/garbage':
          request.response.write('hello world, not a subscription');
        case '/sub/error':
          request.response.statusCode = HttpStatus.internalServerError;
          request.response.write('boom');
        default:
          request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
  });

  tearDownAll(() async {
    await server.close(force: true);
  });

  group('HttpSubscription.getSubscription', () {
    test('fetches and parses a base64url subscription with headers',
        () async {
      final response =
          await client().getSubscription(subscriptionUrl: '$baseUrl/sub/good');

      expect(response, isA<HttpSuccess>());
      final subscription = response.data!;
      expect(subscription.configs, hasLength(2));
      expect(subscription.title, 'My Sub');
      expect(subscription.usedBytes, 300);
      expect(subscription.totalBytes, 1000);
      expect(subscription.expireAt,
          DateTime.fromMillisecondsSinceEpoch(1893456000 * 1000));
    });

    test('keeps valid configs when one line throws a TypeError', () async {
      final response =
          await client().getSubscription(subscriptionUrl: '$baseUrl/sub/mixed');

      expect(response, isA<HttpSuccess>());
      expect(response.data!.configs, hasLength(2));
      expect(response.data!.configs.map((c) => c.remark),
          containsAll(['good1', 'good2']));
    });

    test('returns an empty subscription for a garbage payload', () async {
      final response = await client()
          .getSubscription(subscriptionUrl: '$baseUrl/sub/garbage');

      expect(response, isA<HttpSuccess>());
      expect(response.data!.configs, isEmpty);
    });

    test('returns failure on HTTP 500', () async {
      final response =
          await client().getSubscription(subscriptionUrl: '$baseUrl/sub/error');

      expect(response, isA<HttpFailure>());
      expect(response.error!.statusCode, 500);
    });
  });
}
