import 'dart:convert';

import 'package:enough_convert/gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shutianxia/data/remote/web_book_extractor.dart';

void main() {
  group('WebBookExtractor', () {
    test(
      'extracts clean GBK HTML prose while stripping ads and nav chrome',
      () async {
        const html = '''
<!doctype html>
<html>
<head>
  <meta charset="gbk">
  <meta name="author" content="罗贯中">
  <title>三国演义 - 示例文学网</title>
</head>
<body>
  <header class="navbar"><a href="/">首页</a><a href="/rank">榜单</a></header>
  <div class="ad-banner">广告推广：下载某软件</div>
  <article id="content">
    <h1>第一回 宴桃园豪杰三结义</h1>
    <p>话说天下大势，分久必合，合久必分。周末七国分争，并入于秦。</p>
    <p>请记住本站域名：example.com，最新章节无弹窗免费阅读！</p>
    <p>及秦灭之后，楚、汉分争，又并入于汉。汉朝自高祖斩白蛇而起义，一统天下。</p>
  </article>
  <footer>版权声明</footer>
</body>
</html>
''';
        final gbkBytes = const GbkCodec().encode(html);

        final mockHttp = MockClient((request) async {
          return http.Response.bytes(
            gbkBytes,
            200,
            headers: {'content-type': 'text/html; charset=gbk'},
          );
        });

        final extractor = WebBookExtractor(client: mockHttp);
        final parsed = await extractor.extractFromUrl(
          'https://books.example.org/sanguo/ch1.html',
          preferTraditional: false,
        );

        expect(parsed.title, '第一回 宴桃园豪杰三结义');
        expect(parsed.author, '罗贯中');
        expect(parsed.chapters, isNotEmpty);
        final text = parsed.chapters.map((c) => c.content).join('\n');
        expect(text, contains('话说天下大势，分久必合，合久必分。'));
        expect(text, contains('汉朝自高祖斩白蛇而起义'));
        expect(text, isNot(contains('广告推广')));
        expect(text, isNot(contains('请记住本站域名')));
      },
    );

    test(
      'honestly reports Cloudflare/CAPTCHA challenge pages without bypassing',
      () async {
        final cloudflareClient = MockClient((request) async {
          return http.Response(
            '<html><title>Just a moment...</title><body>'
            '<div class="cf-turnstile">Please verify you are human</div>'
            '<script src="/cdn-cgi/challenge-platform/scripts/jsd/main.js"></script>'
            '</body></html>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        });

        final extractor = WebBookExtractor(client: cloudflareClient);
        await expectLater(
          extractor.extractFromUrl('https://protected.example.org/book'),
          throwsA(isA<WebAccessRestrictedException>()),
        );

        final forbiddenClient = MockClient(
          (_) async => http.Response('Forbidden', 403),
        );
        final extractor403 = WebBookExtractor(client: forbiddenClient);
        await expectLater(
          extractor403.extractFromUrl('https://protected.example.org/book'),
          throwsA(isA<WebAccessRestrictedException>()),
        );
      },
    );

    test(
      'blocks redirects to private LAN or HTTP addresses (SSRF protection)',
      () async {
        final redirectClient = MockClient((request) async {
          return http.Response(
            '',
            302,
            headers: {'location': 'http://127.0.0.1:8080/internal'},
          );
        });

        final extractor = WebBookExtractor(client: redirectClient);
        await expectLater(
          extractor.extractFromUrl('https://public.example.org/book'),
          throwsA(isA<WebBookExtractionException>()),
        );
      },
    );

    test(
      'extracts same-origin multi-chapter TOC books cleanly with progress',
      () async {
        final progressStages = <String>[];
        final tocClient = MockClient((request) async {
          final path = request.url.path;
          if (path == '/book/toc') {
            return http.Response.bytes(
              utf8.encode('''
<html>
<head><title>古典詩集</title><meta name="author" content="佚名"></head>
<body>
  <main>
    <h1>古典詩集</h1>
    <ul>
      <li><a href="/book/toc/ch1">第一章 春曉</a></li>
      <li><a href="/book/toc/ch2">第二章 靜夜思</a></li>
      <li><a href="/book/toc/ch3">第三章 登鸛雀樓</a></li>
    </ul>
  </main>
</body>
</html>
'''),
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }
          return http.Response.bytes(
            utf8.encode('''
<html>
<body>
  <article>
    <p>這是「$path」的典雅詩文正文，字字珠璣，讀來朗朗上口，回味無窮。</p>
  </article>
</body>
</html>
'''),
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        });

        final extractor = WebBookExtractor(client: tocClient);
        final parsed = await extractor.extractFromUrl(
          'https://library.example.org/book/toc',
          politeDelay: Duration.zero,
          onProgress: (done, total, stage) =>
              progressStages.add('$stage:$done/$total'),
        );

        expect(parsed.title, '古典詩集');
        expect(parsed.chapters.length, 3);
        expect(parsed.chapters[0].title, '第一章 春曉');
        expect(parsed.chapters[2].title, '第三章 登鸛雀樓');
        expect(progressStages, contains('chapter:3/3'));
      },
    );
  });
}
