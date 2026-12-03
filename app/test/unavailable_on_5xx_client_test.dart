import 'package:bible_reminder/community/unavailable_on_5xx_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final url = Uri.parse('https://example.test/rest/v1/rpc/feed');

  test('a 500 throws ClientException so the api reports unavailable', () async {
    final client = UnavailableOn5xxClient(
      MockClient(
        (request) async => http.Response(
          '{"code":"XX000","message":"x","details":"y"}',
          500,
        ),
      ),
    );

    await expectLater(
      client.get(url),
      throwsA(
        isA<http.ClientException>().having(
          (error) => error.message,
          'message',
          'server_unavailable',
        ),
      ),
    );
    client.close();
  });

  test('a 200 passes through untouched', () async {
    final client = UnavailableOn5xxClient(
      MockClient((request) async => http.Response('[]', 200)),
    );

    final response = await client.get(url);

    expect(response.statusCode, 200);
    expect(response.body, '[]');
    client.close();
  });

  test('a 400 passes through so PostgREST can parse the app error', () async {
    final client = UnavailableOn5xxClient(
      MockClient(
        (request) async => http.Response(
          '{"code":"P0001","message":"name_length","details":null,"hint":null}',
          400,
        ),
      ),
    );

    final response = await client.get(url);

    expect(response.statusCode, 400);
    expect(response.body, contains('name_length'));
    client.close();
  });
}
