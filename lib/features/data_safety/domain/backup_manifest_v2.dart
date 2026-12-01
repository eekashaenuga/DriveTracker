/// Backup format V2 manifest (`manifest.json`), Stage 0 §4.
///
/// ```json
/// {
///   "format": "vehnora-backup",
///   "format_version": 2,
///   "app_version": "1.3.0+4",
///   "schema_version": 7,
///   "created_at": "2026-12-01T10:15:00.000Z",
///   "vehicle_count": 2,
///   "record_counts": { "refuels": 120 },
///   "files": [ { "path": "db/vehnora.sqlite", "bytes": 1048576, "sha256": "…" } ]
/// }
/// ```
class BackupManifestV2 {
  const BackupManifestV2({
    required this.formatVersion,
    required this.appVersion,
    required this.schemaVersion,
    required this.createdAtUtc,
    required this.vehicleCount,
    required this.recordCounts,
    required this.files,
  });

  static const format = 'vehnora-backup';

  final int formatVersion;
  final String appVersion;
  final int schemaVersion;
  final DateTime createdAtUtc;
  final int vehicleCount;
  final Map<String, int> recordCounts;
  final List<BackupFileEntry> files;

  /// True when [json] declares itself a V2-style Vehnora manifest, whatever
  /// its version. Used to tell V2 (and newer) from V1 manifests.
  static bool looksLikeV2(Map<String, Object?> json) =>
      json['format'] == format;

  Map<String, Object?> toJson() => {
    'format': format,
    'format_version': formatVersion,
    'app_version': appVersion,
    'schema_version': schemaVersion,
    'created_at': createdAtUtc.toUtc().toIso8601String(),
    'vehicle_count': vehicleCount,
    'record_counts': recordCounts,
    'files': [for (final file in files) file.toJson()],
  };

  factory BackupManifestV2.fromJson(Map<String, Object?> json) {
    if (json['format'] != format) {
      throw const FormatException('Not a Vehnora backup manifest.');
    }
    final counts = _map(json['record_counts'], 'record_counts');
    final files = json['files'];
    if (files is! List) {
      throw const FormatException('Manifest "files" is invalid.');
    }
    return BackupManifestV2(
      formatVersion: _int(json['format_version'], 'format_version'),
      appVersion: _string(json['app_version'], 'app_version'),
      schemaVersion: _int(json['schema_version'], 'schema_version'),
      createdAtUtc: DateTime.parse(_string(json['created_at'], 'created_at'))
          .toUtc(),
      vehicleCount: _int(json['vehicle_count'], 'vehicle_count'),
      recordCounts: {
        for (final entry in counts.entries)
          entry.key: _int(entry.value, 'record_counts.${entry.key}'),
      },
      files: [
        for (final file in files)
          BackupFileEntry.fromJson(_map(file, 'files[]')),
      ],
    );
  }
}

class BackupFileEntry {
  const BackupFileEntry({
    required this.path,
    required this.bytes,
    required this.sha256,
  });

  final String path;
  final int bytes;
  final String sha256;

  Map<String, Object?> toJson() => {
    'path': path,
    'bytes': bytes,
    'sha256': sha256,
  };

  factory BackupFileEntry.fromJson(Map<String, Object?> json) {
    final hash = _string(json['sha256'], 'sha256');
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw const FormatException('Manifest file hash is invalid.');
    }
    return BackupFileEntry(
      path: _string(json['path'], 'path'),
      bytes: _int(json['bytes'], 'bytes'),
      sha256: hash,
    );
  }
}

Map<String, Object?> _map(Object? value, String field) {
  if (value is Map) {
    return {
      for (final entry in value.entries)
        entry.key.toString(): entry.value as Object?,
    };
  }
  throw FormatException('Manifest field "$field" is invalid.');
}

String _string(Object? value, String field) {
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('Manifest field "$field" is invalid.');
}

int _int(Object? value, String field) {
  if (value is int && value >= 0) return value;
  throw FormatException('Manifest field "$field" is invalid.');
}
