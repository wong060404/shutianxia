/// Current local persistence JSON schema version for ShuTianXia.
const int currentSchemaVersion = 1;

/// Thrown when a persisted JSON file was created by a newer app version whose
/// schema cannot be safely interpreted without risking data loss.
class SchemaVersionTooNewException implements Exception {
  const SchemaVersionTooNewException({
    required this.foundVersion,
    this.supportedVersion = currentSchemaVersion,
  });

  final int foundVersion;
  final int supportedVersion;

  @override
  String toString() =>
      'SchemaVersionTooNewException(found: $foundVersion, supported: $supportedVersion)';
}

/// Validates a persisted schema version.
///
/// Missing/null values are treated as legacy v0 so older files can migrate
/// cleanly. Values newer than [currentSchemaVersion] throw
/// [SchemaVersionTooNewException] rather than silently overwriting user data.
int validateSchemaVersion(Object? rawVersion) {
  if (rawVersion == null) {
    return 0;
  }
  if (rawVersion is! int || rawVersion < 0) {
    throw FormatException('Invalid schemaVersion: $rawVersion');
  }
  if (rawVersion > currentSchemaVersion) {
    throw SchemaVersionTooNewException(foundVersion: rawVersion);
  }
  return rawVersion;
}
