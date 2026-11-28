import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/app_settings.dart';
import 'package:shutianxia/domain/services/chinese_script_converter.dart';

void main() {
  group('ChineseScriptConverter', () {
    test(
      'disambiguates high-frequency one-to-many Simplified phrases accurately',
      () {
        expect(
          ChineseScriptConverter.toTraditional('她的长发和头发在风中飘动，后来我发现了秘密。'),
          '她的長髮和頭髮在風中飄動，後來我發現了秘密。',
        );
        expect(
          ChineseScriptConverter.toTraditional('皇后在皇宫里面吃面条，面对千里之外的山谷。'),
          '皇后在皇宮裡面吃麵條，面對千里之外的山谷。',
        );
        expect(
          ChineseScriptConverter.toTraditional('他干脆去干活了，不干涉别人的关系，戴着手表看日历。'),
          '他乾脆去幹活了，不干涉別人的關係，戴著手錶看日曆。',
        );
        expect(
          ChineseScriptConverter.toTraditional('这个问题很复杂，请尽快回复，放松心情看台风和松树。'),
          '這個問題很複雜，請盡快回覆，放鬆心情看颱風和松樹。',
        );
        expect(
          ChineseScriptConverter.toTraditional('一只小鸟只是路过，稻谷丰收后在山谷里冲泡清茶。'),
          '一隻小鳥只是路過，稻穀豐收後在山谷裡沖泡清茶。',
        );
        expect(
          ChineseScriptConverter.toTraditional('狂风席卷而来，书卷与折扇被折叠收进柜台。'),
          '狂風席捲而來，書卷與摺扇被摺疊收進櫃檯。',
        );
      },
    );

    test('preserves strict 1-to-1 UTF-16 code unit length invariance for bookmark & highlight offsets', () {
      const samples = [
        '滚滚长江东逝水，浪花淘尽英雄。是非成败转头空，青山依旧在，几度夕阳红。',
        '她的头发很长，后来在山谷里面发现了一只白鹤，仿佛从画卷里飞出来。',
        '滾滾長江東逝水，浪花淘盡英雄。是非成敗轉頭空，青山依舊在，幾度夕陽紅。',
        'English 12345 標點符號「」《》\n第二段：這座古老的宅院經歷了數百年風霜。',
      ];
      for (final sample in samples) {
        final trad = ChineseScriptConverter.toTraditional(sample);
        final simp = ChineseScriptConverter.toSimplified(sample);
        expect(trad.length, sample.length);
        expect(simp.length, sample.length);
      }
    });

    test(
      'ReaderScriptMode.original returns input unchanged without copying',
      () {
        const text = '第一回 桃園結義';
        final result = ChineseScriptConverter.convert(
          text,
          ReaderScriptMode.original,
        );
        expect(identical(result, text), isTrue);
      },
    );

    test('round-trips Traditional -> Simplified -> Traditional cleanly on classic novel prose', () {
      const traditional =
          '滾滾長江東逝水，浪花淘盡英雄。是非成敗轉頭空，青山依舊在，幾度夕陽紅。\n'
          '他緩緩睜開雙眼，望著窗外連綿不絕的陰雨，心中湧起一陣難以言喻的感傷。\n'
          '此時天空驟然響起一聲驚雷，狂風席捲而來，吹得眾人衣袍獵獵作響。';
      final simplified = ChineseScriptConverter.toSimplified(traditional);
      expect(simplified, contains('滚滚长江东逝水'));
      expect(simplified, contains('缓缓睁开双眼'));
      expect(simplified, contains('狂风席卷而来'));

      final backToTrad = ChineseScriptConverter.toTraditional(simplified);
      expect(backToTrad, traditional);
    });
  });
}
