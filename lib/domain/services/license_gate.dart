import 'package:meta/meta.dart';

import '../models/book.dart';
import '../models/catalog_book.dart';

/// Deterministic A/B/C/D/X authorization decision code.
enum LicenseGateCode {
  aPublicDomain,
  bUserOwned,
  cOfficialSample,
  dMetadataOnly,
  xBlocked,
}

/// Deterministic decision returned by [LicenseGate].
///
/// AI models MUST NEVER construct or override this decision.
@immutable
class LicenseDecision {
  const LicenseDecision({
    required this.code,
    required this.licenseClass,
    required this.canImportFullText,
    required this.canDisplayMetadata,
    required this.reason,
    this.requiresRegionDisclaimer = false,
  });

  final LicenseGateCode code;
  final LicenseClass licenseClass;
  final bool canImportFullText;
  final bool canDisplayMetadata;
  final String reason;

  /// True for public-domain catalogs (e.g. Project Gutenberg) whose public
  /// domain status is determined under a specific jurisdiction (e.g. US law)
  /// and therefore requires a regional copyright disclaimer in UI.
  final bool requiresRegionDisclaimer;
}

/// Thrown whenever full-text import is attempted without an approving
/// [LicenseDecision].
class LicenseException implements Exception {
  const LicenseException(this.message, {this.decision});

  final String message;
  final LicenseDecision? decision;

  @override
  String toString() => 'LicenseException: $message';
}

/// Deterministic authorization gate governing whether a source may import
/// full-text content into ShuTianXia.
class LicenseGate {
  const LicenseGate({
    this.allowedPublicDomainCatalogs = defaultPublicDomainCatalogs,
  });

  /// Deterministic catalog allowlist. New legal Chinese public-domain catalogs
  /// must pass the compliance checklist before being added here.
  static const Set<String> defaultPublicDomainCatalogs = {
    'gutenberg',
    'wikisource',
    'internet_archive',
  };

  final Set<String> allowedPublicDomainCatalogs;

  /// Evaluates a [CatalogBook] before any full-text download begins.
  ///
  /// Strictly requires BOTH an allowlisted catalog AND explicit
  /// `copyright == false`. Unknown (`null`) or `true` copyright flags are
  /// downgraded to D (metadata-only).
  LicenseDecision evaluateCatalogBook(CatalogBook book) {
    if (!allowedPublicDomainCatalogs.contains(book.catalogId)) {
      return LicenseDecision(
        code: LicenseGateCode.dMetadataOnly,
        licenseClass: LicenseClass.metadataOnly,
        canImportFullText: false,
        canDisplayMetadata: true,
        reason: '未在合法公版白名單內的目錄來源：${book.catalogId}',
      );
    }
    if (book.copyright != false) {
      return const LicenseDecision(
        code: LicenseGateCode.dMetadataOnly,
        licenseClass: LicenseClass.metadataOnly,
        canImportFullText: false,
        canDisplayMetadata: true,
        reason: '目錄未明確標示為公版（copyright != false），禁止下載全文。',
      );
    }
    return const LicenseDecision(
      code: LicenseGateCode.aPublicDomain,
      licenseClass: LicenseClass.publicDomain,
      canImportFullText: true,
      canDisplayMetadata: true,
      reason: '白名單公版書目錄且明確標記無版權限制（copyright == false）。',
      requiresRegionDisclaimer: true,
    );
  }

  /// Evaluates a user-provided local EPUB/TXT file.
  ///
  /// DRM-protected files are always blocked (X). Non-DRM files require explicit
  /// user attestation before parsing full text.
  LicenseDecision evaluateLocalFile({
    required bool attested,
    bool hasDrm = false,
  }) {
    if (hasDrm) {
      return const LicenseDecision(
        code: LicenseGateCode.xBlocked,
        licenseClass: LicenseClass.blocked,
        canImportFullText: false,
        canDisplayMetadata: false,
        reason: '偵測到 DRM 數位版權加密保護，本應用不支援也不會破解 DRM。',
      );
    }
    if (!attested) {
      return const LicenseDecision(
        code: LicenseGateCode.dMetadataOnly,
        licenseClass: LicenseClass.metadataOnly,
        canImportFullText: false,
        canDisplayMetadata: true,
        reason: '使用者尚未確認擁有此檔案的合法閱讀權利，禁止解析全文。',
      );
    }
    return const LicenseDecision(
      code: LicenseGateCode.bUserOwned,
      licenseClass: LicenseClass.userOwned,
      canImportFullText: true,
      canDisplayMetadata: true,
      reason: '使用者自帶無 DRM 檔案並已完成合法權利聲明。',
    );
  }

  /// Evaluates a BookPack (`.wbook.zip`) import.
  ///
  /// Security invariant: BookPack manifests are untrusted external input and
  /// MUST NEVER bypass the gate by self-declaring `publicDomain`. Every
  /// BookPack import requires explicit user attestation and enters as Class B.
  LicenseDecision evaluateBookPack({required bool attested}) {
    if (!attested) {
      return const LicenseDecision(
        code: LicenseGateCode.dMetadataOnly,
        licenseClass: LicenseClass.metadataOnly,
        canImportFullText: false,
        canDisplayMetadata: true,
        reason: '匯入 BookPack 須先由使用者確認合法使用權利，不得跳過授權閘門。',
      );
    }
    return const LicenseDecision(
      code: LicenseGateCode.bUserOwned,
      licenseClass: LicenseClass.userOwned,
      canImportFullText: true,
      canDisplayMetadata: true,
      reason: '使用者已完成 BookPack 匯入權利聲明。',
    );
  }

  /// Evaluates a user-selected or AI-discovered public web URL import.
  ///
  /// Deterministic invariant: AI recommendations NEVER grant copyright
  /// clearance. Importing arbitrary public web pages always requires explicit
  /// user attestation (Class B) before fetching full text.
  LicenseDecision evaluatePublicWebUrl({required bool attested}) {
    if (!attested) {
      return const LicenseDecision(
        code: LicenseGateCode.dMetadataOnly,
        licenseClass: LicenseClass.metadataOnly,
        canImportFullText: false,
        canDisplayMetadata: true,
        reason: '匯入公開網頁來源前，必須先由您確認該內容的合法個人閱讀權利。',
      );
    }
    return const LicenseDecision(
      code: LicenseGateCode.bUserOwned,
      licenseClass: LicenseClass.userOwned,
      canImportFullText: true,
      canDisplayMetadata: true,
      reason: '使用者已確認公開網頁內容之個人閱讀權利。',
    );
  }

  LicenseDecision officialSample() {
    return const LicenseDecision(
      code: LicenseGateCode.cOfficialSample,
      licenseClass: LicenseClass.officialSample,
      canImportFullText: false,
      canDisplayMetadata: true,
      reason: '官方試讀僅能顯示試讀片段與基本資訊，不可作為全書匯入。',
    );
  }

  LicenseDecision unknownUrl() {
    return const LicenseDecision(
      code: LicenseGateCode.dMetadataOnly,
      licenseClass: LicenseClass.metadataOnly,
      canImportFullText: false,
      canDisplayMetadata: true,
      reason: '未知來源網址不允許抓取全文。',
    );
  }

  LicenseDecision blocked(String reason) {
    return LicenseDecision(
      code: LicenseGateCode.xBlocked,
      licenseClass: LicenseClass.blocked,
      canImportFullText: false,
      canDisplayMetadata: false,
      reason: reason,
    );
  }
}
