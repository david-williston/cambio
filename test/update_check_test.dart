import 'package:cambio/data/update_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<bool> check(String current, http.Response answer) => UpdateCheck(
    client: MockClient((request) async {
      expect(request.url, UpdateCheck.endpoint);
      return answer;
    }),
  ).isNewerThan(current);

  test('only a higher version on the website is an update', () async {
    final site = http.Response('{"version":"1.10.0"}', 200);
    expect(await check('1.9.3', site), isTrue);
    expect(await check('1.10.0', site), isFalse);
    expect(await check('2.0.0', site), isFalse);
  });

  test('no answer, or an odd one, is not an update', () async {
    expect(await check('1.0.0', http.Response('', 404)), isFalse);
    expect(await check('1.0.0', http.Response('<html>', 200)), isFalse);
    expect(
      await check('1.0.0', http.Response('{"version":"x"}', 200)),
      isFalse,
    );
    final offline = UpdateCheck(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    expect(await offline.isNewerThan('1.0.0'), isFalse);
  });
}
