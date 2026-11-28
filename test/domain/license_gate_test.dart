import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/book.dart';
import 'package:shutianxia/domain/models/catalog_book.dart';
import 'package:shutianxia/domain/services/license_gate.dart';

void main() {
  const gate = LicenseGate();

  CatalogBook sampleCatalogBook({
    String catalogId = 'gutenberg',
    bool? copyright = false,
  }) {
    return CatalogBook(
      catalogId: catalogId,
      externalId: '23950',
      title: '三國演義',
      authors: const ['羅貫中'],
      languages: const ['zh'],
      copyright: copyright,
      epubUrl: 'https://www.gutenberg.org/ebooks/23950.epub.noimages',
      sourceUrl: 'https://www.gutenberg.org/ebooks/23950',
      sourceName: 'Project Gutenberg',
    );
  }

  group('LicenseGate', () {
    test('admits allowlisted catalog ONLY when copyright == false', () {
      final allowed = gate.evaluateCatalogBook(
        sampleCatalogBook(copyright: false),
      );
      expect(allowed.code, LicenseGateCode.aPublicDomain);
      expect(allowed.licenseClass, LicenseClass.publicDomain);
      expect(allowed.canImportFullText, isTrue);
      expect(allowed.requiresRegionDisclaimer, isTrue);

      final copyrighted = gate.evaluateCatalogBook(
        sampleCatalogBook(copyright: true),
      );
      expect(copyrighted.code, LicenseGateCode.dMetadataOnly);
      expect(copyrighted.canImportFullText, isFalse);

      final unknownCopyright = gate.evaluateCatalogBook(
        sampleCatalogBook(copyright: null),
      );
      expect(unknownCopyright.code, LicenseGateCode.dMetadataOnly);
      expect(unknownCopyright.canImportFullText, isFalse);

      final unapprovedCatalog = gate.evaluateCatalogBook(
        sampleCatalogBook(catalogId: 'random-scraper', copyright: false),
      );
      expect(unapprovedCatalog.code, LicenseGateCode.dMetadataOnly);
      expect(unapprovedCatalog.canImportFullText, isFalse);
    });

    test('gates local files on DRM detection and user attestation', () {
      final drmBlocked = gate.evaluateLocalFile(attested: true, hasDrm: true);
      expect(drmBlocked.code, LicenseGateCode.xBlocked);
      expect(drmBlocked.canImportFullText, isFalse);
      expect(drmBlocked.canDisplayMetadata, isFalse);

      final unattested = gate.evaluateLocalFile(attested: false);
      expect(unattested.code, LicenseGateCode.dMetadataOnly);
      expect(unattested.canImportFullText, isFalse);

      final attested = gate.evaluateLocalFile(attested: true);
      expect(attested.code, LicenseGateCode.bUserOwned);
      expect(attested.licenseClass, LicenseClass.userOwned);
      expect(attested.canImportFullText, isTrue);
    });

    test('never allows BookPack imports to bypass attestation gate', () {
      final rejected = gate.evaluateBookPack(attested: false);
      expect(rejected.code, LicenseGateCode.dMetadataOnly);
      expect(rejected.canImportFullText, isFalse);

      final admitted = gate.evaluateBookPack(attested: true);
      expect(admitted.code, LicenseGateCode.bUserOwned);
      expect(admitted.licenseClass, LicenseClass.userOwned);
      expect(admitted.canImportFullText, isTrue);
    });

    test('enforces C, D, and X decisions deterministically', () {
      final sample = gate.officialSample();
      expect(sample.code, LicenseGateCode.cOfficialSample);
      expect(sample.canImportFullText, isFalse);
      expect(sample.canDisplayMetadata, isTrue);

      final unknown = gate.unknownUrl();
      expect(unknown.code, LicenseGateCode.dMetadataOnly);
      expect(unknown.canImportFullText, isFalse);

      final blocked = gate.blocked('policy');
      expect(blocked.code, LicenseGateCode.xBlocked);
      expect(blocked.canImportFullText, isFalse);
      expect(blocked.canDisplayMetadata, isFalse);
    });

    test(
      'admits wikisource and internet_archive ONLY when copyright == false',
      () {
        for (final catalogId in const ['wikisource', 'internet_archive']) {
          final allowed = gate.evaluateCatalogBook(
            sampleCatalogBook(catalogId: catalogId, copyright: false),
          );
          expect(allowed.code, LicenseGateCode.aPublicDomain);
          expect(allowed.canImportFullText, isTrue);

          final uncertain = gate.evaluateCatalogBook(
            sampleCatalogBook(catalogId: catalogId, copyright: null),
          );
          expect(uncertain.code, LicenseGateCode.dMetadataOnly);
          expect(uncertain.canImportFullText, isFalse);
        }
      },
    );

    test(
      'gates public web URL extraction on explicit user rights attestation',
      () {
        final unattested = gate.evaluatePublicWebUrl(attested: false);
        expect(unattested.code, LicenseGateCode.dMetadataOnly);
        expect(unattested.canImportFullText, isFalse);

        final attested = gate.evaluatePublicWebUrl(attested: true);
        expect(attested.code, LicenseGateCode.bUserOwned);
        expect(attested.licenseClass, LicenseClass.userOwned);
        expect(attested.canImportFullText, isTrue);
      },
    );
  });
}
