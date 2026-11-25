import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/domain/models/schema_version.dart';

void main() {
  group('validateSchemaVersion', () {
    test('treats missing version as legacy v0', () {
      expect(validateSchemaVersion(null), 0);
    });

    test('accepts current and lower non-negative versions', () {
      expect(validateSchemaVersion(0), 0);
      expect(validateSchemaVersion(currentSchemaVersion), currentSchemaVersion);
    });

    test(
      'rejects future schema versions with SchemaVersionTooNewException',
      () {
        expect(
          () => validateSchemaVersion(currentSchemaVersion + 1),
          throwsA(isA<SchemaVersionTooNewException>()),
        );
      },
    );

    test('rejects invalid types or negative values with FormatException', () {
      expect(() => validateSchemaVersion(-1), throwsFormatException);
      expect(() => validateSchemaVersion('1'), throwsFormatException);
    });
  });
}
