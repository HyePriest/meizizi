import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tieba/data/auth_store.dart';
import 'package:tieba/data/image_bytes.dart';
import 'package:tieba/data/local_store.dart';
import 'package:tieba/data/tieba_api.dart';
import 'package:tieba/widgets/forum_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStore.instance.restore();
    FlutterSecureStorage.setMockInitialValues({
      'baidu_accounts': jsonEncode({
        'active': 'test-user',
        'accounts': [
          {
            'id': 'test-user',
            'user': {'id': 'test-user'},
            'cookies': {'BDUSS': 'fake-cookie'},
          },
        ],
      }),
    });
    await AuthStore.instance.restore();
  });

  test('Tieba wording for a repeated sign counts as already signed', () {
    expect(alreadySignedMessage('亲，你之前已经签过了'), isTrue);
    expect(alreadySignedMessage('今天已签到'), isTrue);
    expect(alreadySignedMessage('签到失败，请稍后再试'), isFalse);
  });

  testWidgets('tapping a forum already signed elsewhere shows 已签到', (
    tester,
  ) async {
    final api = TiebaApi(
      client: MockClient((request) async {
        if (request.url.path == '/c/s/login') {
          return http.Response(
            '{"error_code":0,"user":{"id":1},"anti":{"tbs":"fake-token"}}',
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'error_code': 0,
              'error': {'errno': 160002, 'usermsg': '亲，你之前已经签过了'},
            }),
          ),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SignButton(name: '数学', api: api),
        ),
      ),
    );
    await tester.tap(find.text('签到'));
    for (var i = 0; i < 10 && find.text('已签到').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.text('已签到'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  test('a full-size copy from any host can serve the same image', () {
    const file = '0123456789abcdef0123456789abcdef.jpg';
    const thumbnail = 'https://tiebapic.baidu.com/forum/w%3D720/sign=x/$file';
    const held = 'https://imgsa.baidu.com/forum/pic/item/$file';
    const opened = 'https://tiebapic.baidu.com/forum/pic/item/$file';
    expect(ImageBytes.originalsFor(opened), isNot(contains(opened)));
    ImageBytes.remember(thumbnail, Uint8List.fromList([1]));
    ImageBytes.remember(held, Uint8List.fromList([1, 2, 3]));
    expect(ImageBytes.originalsFor(opened).first, held);
    // The preview prefers the full copy over the later-cached thumbnail.
    ImageBytes.remember(thumbnail, Uint8List.fromList([4]));
    expect(ImageBytes.preview([opened]), [1, 2, 3]);
    expect(ImageBytes.originalsFor('https://example.com/a.jpg'), isEmpty);
  });
}
