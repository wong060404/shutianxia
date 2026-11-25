import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/models/parsed_book.dart';
import 'package:shutianxia/domain/services/book_factory.dart';
import 'package:shutianxia/domain/services/license_gate.dart';

void main() {
  const gate = LicenseGate();
  final fixedNow = DateTime.utc(2026, 11, 25, 14, 0);
  final factory = BookFactory(
    idGenerator: () => 'fixed-uuid-1',
    now: () => fixedNow,
  );

  ParsedBook sampleParsed() {
    return ParsedBook(
      title: '水滸傳',
      author: '施耐庵',
      language: 'zh-Hant',
      chapters: const [
        Chapter(id: 'ch-1', title: '第一回', content: '張天師祈禳瘟疫，洪太尉誤走妖魔。'),
      ],
      licenseNotice: 'Project Gutenberg License...',
    );
  }

  group('BookFactory', () {
    test('creates public-domain Book with deterministic contentHash', () {
      final decision = gate.evaluateCatalogBook(
        const CatalogBook(
          catalogId: 'gutenberg',
          externalId: '23863',
          title: '水滸傳',
          authors: ['施耐庵'],
          languages: ['zh'],
          copyright: false,
          sourceUrl: 'https://www.gutenberg.org/ebooks/23863',
          sourceName: 'Project Gutenberg',
        ),
      );

      final book = factory.create(
        parsed: sampleParsed(),
        decision: decision,
        source: BookSource.gutenberg,
        sourceName: 'Project Gutenberg',
        sourceUrl: 'https://www.gutenberg.org/ebooks/23863',
        sourceKey: 'gutenberg:23863',
      );

      expect(book.id, 'fixed-uuid-1');
      expect(book.license, LicenseClass.publicDomain);
      expect(book.licenseNotice, 'Project Gutenberg License...');
      expect(book.contentHash, isNotEmpty);
      expect(book.importedAt, fixedNow);
    });

    test('refuses to build Book when LicenseDecision forbids full text', () {
      final denied = gate.evaluateLocalFile(attested: false);
      expect(
        () => factory.create(
          parsed: sampleParsed(),
          decision: denied,
          source: BookSource.localTxt,
          sourceName: '本地檔案',
        ),
        throwsA(isA<LicenseException>()),
      );
    });

    test('requires attestedAt timestamp for Class B user-owned books', () {
      final allowedB = gate.evaluateLocalFile(attested: true);

      expect(
        () => factory.create(
          parsed: sampleParsed(),
          decision: allowedB,
          source: BookSource.localTxt,
          sourceName: '本地檔案',
        ),
        throwsA(isA<LicenseException>()),
      );

      final book = factory.create(
        parsed: sampleParsed(),
        decision: allowedB,
        source: BookSource.localTxt,
        sourceName: '本地檔案',
        attestedAt: fixedNow,
      );
      expect(book.attestedAt, fixedNow);
      expect(book.license, LicenseClass.userOwned);
    });

    test('rejects empty chapters or blank chapter content', () {
      final allowedB = gate.evaluateLocalFile(attested: true);

      expect(
        () => factory.create(
          parsed: ParsedBook(title: '空書', author: '佚名', chapters: const []),
          decision: allowedB,
          source: BookSource.localTxt,
          sourceName: '本地檔案',
          attestedAt: fixedNow,
        ),
        throwsFormatException,
      );

      expect(
        () => factory.create(
          parsed: ParsedBook(
            title: '空章',
            author: '佚名',
            chapters: const [Chapter(id: 'ch-1', title: '第一章', content: '   ')],
          ),
          decision: allowedB,
          source: BookSource.localTxt,
          sourceName: '本地檔案',
          attestedAt: fixedNow,
        ),
        throwsFormatException,
      );
    });
  });
}
