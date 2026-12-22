import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hyper_net/http/parse/parse_subscription.dart';

void main() {
  final parser = ParseSubscription();

  const plain = 'vless://11111111-1111-1111-1111-111111111111@example.com:443'
      '?security=tls&type=tcp#test1\n'
      'vless://22222222-2222-2222-2222-222222222222@example.com:443'
      '?security=tls&type=tcp#test2';

  group('ParseSubscription.subscription', () {
    test('parses base64url payload without padding', () {
      final data =
          base64Url.encode(utf8.encode(plain)).replaceAll('=', '');
      final sub = parser.subscription(
          subscriptionUrl: 'https://example.com/sub', data: data, headers: {});
      expect(sub, isNotNull);
      expect(sub!.configs, hasLength(2));
    });

    test('parses plain-text share lines', () {
      final sub = parser.subscription(
          subscriptionUrl: 'https://example.com/sub',
          data: plain,
          headers: {});
      expect(sub, isNotNull);
      expect(sub!.configs, hasLength(2));
    });

    test('parses standard base64 with trailing newline', () {
      final data = '${base64Encode(utf8.encode(plain))}\n';
      final sub = parser.subscription(
          subscriptionUrl: 'https://example.com/sub', data: data, headers: {});
      expect(sub, isNotNull);
      expect(sub!.configs, hasLength(2));
    });

    test('keeps valid configs when one line is malformed', () {
      final data = '$plain\nvmess://not-valid-base64!!!';
      final sub = parser.subscription(
          subscriptionUrl: 'https://example.com/sub', data: data, headers: {});
      expect(sub, isNotNull);
      expect(sub!.configs, hasLength(2));
    });

    test('returns a subscription with no configs for garbage instead of throwing', () {
      final sub = parser.subscription(
          subscriptionUrl: 'https://example.com/sub',
          data: 'hello world, not a subscription',
          headers: {});
      expect(sub, isNotNull);
      expect(sub!.configs, isEmpty);
    });
  });
}
