import 'package:flutter_test/flutter_test.dart';
import 'package:oshi_notifier/core/keyword_filter.dart';
import 'package:oshi_notifier/core/models.dart';

FilterResult check(
  String title, {
  String body = '',
  List<String> inc = const [],
  List<String> exc = const [],
  IncludeMode mode = IncludeMode.any,
  MatchTarget target = MatchTarget.titleAndBody,
}) => KeywordFilter.evaluate(
  title: title,
  body: body,
  includes: inc,
  excludes: exc,
  mode: mode,
  target: target,
);

void main() {
  group('normalize', () {
    test('全角英数・全角スペース・大文字', () {
      expect(KeywordFilter.normalize('ＬＩＶＥ　配信 ＃１'), 'live 配信 #1');
    });

    test('半角カナを全角に (濁点・半濁点の合成)', () {
      expect(KeywordFilter.normalize('ﾗｲﾌﾞ'), 'ライブ');
      expect(KeywordFilter.normalize('ﾊﾟﾝ ｳﾞｧ ｶﾞｯﾂ'), 'パン ヴァ ガッツ');
      expect(KeywordFilter.normalize('ｱﾞ'), 'ア゛');
    });
  });

  group('含むキーワード', () {
    test('フィルタが無ければ通す', () {
      expect(check('なんでも').passed, isTrue);
    });

    test('どれかを含めば通す', () {
      expect(check('今夜ライブ配信します', inc: ['歌枠', 'ライブ']).passed, isTrue);
      expect(check('雑談します', inc: ['歌枠', 'ライブ']).passed, isFalse);
    });

    test('すべて含む', () {
      final inc = ['ライブ', '告知'];
      expect(check('ライブの告知', inc: inc, mode: IncludeMode.all).passed, isTrue);
      final r = check('ライブします', inc: inc, mode: IncludeMode.all);
      expect(r.passed, isFalse);
      expect(r.reason, contains('告知'));
    });

    test('全角半角・大文字小文字を区別しない', () {
      expect(check('ＬＩＶＥ start', inc: ['live']).passed, isTrue);
      expect(check('ﾗｲﾌﾞ開始', inc: ['ライブ']).passed, isTrue);
      expect(check('Live START', inc: ['ｓｔａｒｔ']).passed, isTrue);
    });

    test('本文も照合する / タイトルのみ', () {
      expect(check('お知らせ', body: '明日ライブ', inc: ['ライブ']).passed, isTrue);
      expect(
        check(
          'お知らせ',
          body: '明日ライブ',
          inc: ['ライブ'],
          target: MatchTarget.titleOnly,
        ).passed,
        isFalse,
      );
    });
  });

  group('含まないキーワード', () {
    test('除外が優先される', () {
      final r = check('ライブ切り抜き', inc: ['ライブ'], exc: ['切り抜き']);
      expect(r.passed, isFalse);
      expect(r.reason, contains('切り抜き'));
    });

    test('除外だけでも使える', () {
      expect(check('#PR 新商品', exc: ['#pr']).passed, isFalse);
      expect(check('新曲公開', exc: ['#pr']).passed, isTrue);
    });
  });

  group('正規表現', () {
    test('/.../ で正規表現', () {
      expect(check('第12回 歌枠', inc: [r'/第\d+回/']).passed, isTrue);
      expect(check('歌枠', inc: [r'/第\d+回/']).passed, isFalse);
      expect(check('LIVE', inc: ['/^live\$/']).passed, isTrue);
    });

    test('不正な正規表現はエラーになる', () {
      expect(KeywordFilter.validate('/(abc/'), isNotNull);
      expect(KeywordFilter.validate('/abc/'), isNull);
      expect(KeywordFilter.validate('  '), isNotNull);
    });
  });
}
