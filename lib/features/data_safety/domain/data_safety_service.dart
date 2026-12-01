import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

import '../../../core/database/app_database.dart';
import '../../../core/database/database_migrations.dart';
import '../../../core/product_identity.dart';
import '../../attachments/domain/attachment_io.dart';
import '../data/app_meta_repository.dart';
import 'backup_manifest.dart';
import 'backup_manifest_v2.dart';

class DataSafetyException implements Exception {
  const DataSafetyException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum DataSafetyFileSaveStatus { saved, cancelled }

class DataSafetyFileSaveResult {
  const DataSafetyFileSaveResult(this.status, {this.displayName});

  final DataSafetyFileSaveStatus status;
  final String? displayName;

  bool get saved => status == DataSafetyFileSaveStatus.saved;
}

class PickedBackupFile {
  const PickedBackupFile({
    required this.sourcePath,
    required this.fileName,
    this.mimeType,
    this.fileSize,
  });

  final String sourcePath;
  final String fileName;
  final String? mimeType;
  final int? fileSize;
}

abstract class DataSafetyFileBridge {
  Future<DataSafetyFileSaveResult> saveFile({
    required String sourcePath,
    required String suggestedName,
    required String mimeType,
  });

  Future<PickedBackupFile?> pickBackupFile();
}

class PlatformDataSafetyFileBridge implements DataSafetyFileBridge {
  const PlatformDataSafetyFileBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  final MethodChannel _channel;

  static const _channelName = 'drivetracker/data_safety';

  @override
  Future<PickedBackupFile?> pickBackupFile() async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'pickBackupFile',
      );
      if (result == null) {
        return null;
      }
      final path = result['path'] as String?;
      final fileName = result['fileName'] as String?;
      if (path == null || fileName == null) {
        return null;
      }
      return PickedBackupFile(
        sourcePath: path,
        fileName: fileName,
        mimeType: result['mimeType'] as String?,
        fileSize: result['fileSize'] as int?,
      );
    } on MissingPluginException {
      throw const DataSafetyException('Backup file picking is unavailable.');
    } on PlatformException catch (error) {
      throw DataSafetyException(
        error.message ?? 'Could not open the selected backup.',
      );
    }
  }

  @override
  Future<DataSafetyFileSaveResult> saveFile({
    required String sourcePath,
    required String suggestedName,
    required String mimeType,
  }) async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'saveFile',
        {
          'sourcePath': sourcePath,
          'suggestedName': suggestedName,
          'mimeType': mimeType,
        },
      );
      if (result == null) {
        return const DataSafetyFileSaveResult(
          DataSafetyFileSaveStatus.cancelled,
        );
      }
      return DataSafetyFileSaveResult(
        DataSafetyFileSaveStatus.saved,
        displayName: result['displayName'] as String? ?? suggestedName,
      );
    } on MissingPluginException {
      throw const DataSafetyException('File saving is unavailable.');
    } on PlatformException catch (error) {
      throw DataSafetyException(error.message ?? 'Could not save the file.');
    }
  }
}

class BackupCreationResult {
  const BackupCreationResult({
    required this.file,
    required this.manifest,
    required this.suggestedName,
    this.manifestV2,
  });

  final File file;

  /// Format-independent summary (also used by the restore confirmation).
  final BackupManifest manifest;
  final BackupManifestV2? manifestV2;
  final String suggestedName;
}

class CsvExportCreationResult {
  const CsvExportCreationResult({
    required this.file,
    required this.suggestedName,
  });

  final File file;
  final String suggestedName;
}

class BackupInspection {
  const BackupInspection({
    required this.path,
    required this.fileName,
    required this.manifest,
    required this.attachmentPaths,
    this.databaseEntryName = DataSafetyService.databaseArchivePath,
  });

  final String path;
  final String fileName;

  /// Format-independent summary. `manifest.backupFormatVersion` is 1 or 2.
  final BackupManifest manifest;
  final List<String> attachmentPaths;

  /// Archive entry holding the database (`database.sqlite` in V1,
  /// `db/vehnora.sqlite` in V2).
  final String databaseEntryName;

  int get formatVersion => manifest.backupFormatVersion;
}

/// The state saved just before the last restore, for "Undo restore".
class PreRestoreSnapshot {
  const PreRestoreSnapshot({
    required this.directory,
    required this.createdAtUtc,
    required this.availableUntilUtc,
  });

  final Directory directory;
  final DateTime createdAtUtc;
  final DateTime availableUntilUtc;
}

class DataSafetyRestoreResult {
  const DataSafetyRestoreResult({
    required this.inspection,
    required this.safetyBackupPath,
  });

  final BackupInspection inspection;

  /// Directory of the `pre_restore_<timestamp>` snapshot.
  final String safetyBackupPath;
}

class DataStorageSummary {
  const DataStorageSummary({
    required this.databaseBytes,
    required this.attachmentCount,
    required this.attachmentBytes,
    required this.schemaVersion,
    required this.backupFormatVersion,
  });

  final int databaseBytes;
  final int attachmentCount;
  final int attachmentBytes;
  final int schemaVersion;
  final int backupFormatVersion;

  int get totalBytes => databaseBytes + attachmentBytes;
}

typedef BackupFileWriter = Future<void> Function(File file, List<int> bytes);

Future<void> _defaultFileWriter(File file, List<int> bytes) =>
    file.writeAsBytes(bytes, flush: true);

class DataSafetyService {
  DataSafetyService({
    required this.database,
    required this.attachmentStorage,
    DataSafetyFileBridge? fileBridge,
    DateTime Function()? clock,
    this.beforeSafetyBackup,
    this.afterDatabaseInstall,
    BackupFileWriter? fileWriter,
  }) : _fileBridge = fileBridge ?? const PlatformDataSafetyFileBridge(),
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _writeFile = fileWriter ?? _defaultFileWriter;

  /// Format written by this version. V1 files are still restored.
  static const backupFormatVersion = 2;
  static const legacyBackupFormatVersion = 1;
  static const backupMimeType = 'application/vnd.drivetracker.backup';
  static const csvExportMimeType = 'application/zip';
  static const manifestPath = 'manifest.json';

  /// V1 database entry.
  static const databaseArchivePath = 'database.sqlite';

  /// V2 database entry.
  static const v2DatabaseArchivePath = 'db/vehnora.sqlite';
  static const attachmentsRoot = 'attachments';
  static const undoRestoreWindow = Duration(days: 7);

  static const notABackupMessage =
      "This isn't a ${ProductIdentity.name} backup.";
  static const newerVersionMessage =
      'Made with a newer version of ${ProductIdentity.name} — update the app first.';
  static const restoreFailedMessage =
      'Restore failed. Your existing data was kept.';

  final AppDatabase database;
  final AttachmentStorage attachmentStorage;
  final DataSafetyFileBridge _fileBridge;
  final DateTime Function() _clock;
  final BackupFileWriter _writeFile;
  final Future<void> Function()? beforeSafetyBackup;
  final Future<void> Function()? afterDatabaseInstall;

  late final AppMetaRepository _appMeta = AppMetaRepository(
    database,
    clock: _clock,
  );

  // ---------------------------------------------------------------------------
  // Writing a backup (format V2)
  // ---------------------------------------------------------------------------

  Future<BackupCreationResult> createBackup({
    Directory? outputDirectory,
  }) async {
    final now = _clock().toUtc();
    final suggestedName = _timestampedName(
      'drivetracker-backup',
      'dtbackup',
      now,
    );
    final directory =
        outputDirectory ??
        await Directory.systemTemp.createTemp('drivetracker_backup_');
    await directory.create(recursive: true);
    final backupFile = File(p.join(directory.path, suggestedName));
    final (manifest, manifestV2) = await _writeBackupPackage(backupFile, now);
    return BackupCreationResult(
      file: backupFile,
      manifest: manifest,
      manifestV2: manifestV2,
      suggestedName: suggestedName,
    );
  }

  /// Creates, verifies and hands the backup to the save/share flow. The
  /// "last backup" state is updated only after the user actually saved it.
  Future<DataSafetyFileSaveResult> createAndSaveBackup() async {
    final backup = await createBackup();
    try {
      final result = await _fileBridge.saveFile(
        sourcePath: backup.file.path,
        suggestedName: backup.suggestedName,
        mimeType: backupMimeType,
      );
      if (result.saved) {
        await _appMeta.recordSuccessfulBackup(backup.manifest.createdAtUtc);
      }
      return result;
    } finally {
      await _deleteFileBestEffort(backup.file);
    }
  }

  Future<BackupStatus> backupStatus() => _appMeta.backupStatus();

  Future<(BackupManifest, BackupManifestV2)> _writeBackupPackage(
    File backupFile,
    DateTime now,
  ) async {
    if (database.isInMemory) {
      throw const DataSafetyException('Backups need a file-backed database.');
    }
    final workDirectory = await Directory.systemTemp.createTemp(
      'drivetracker_snapshot_',
    );
    final snapshotFile = File(p.join(workDirectory.path, 'snapshot.sqlite'));
    final partial = File('${backupFile.path}.partial');
    sqflite.Database? snapshotDb;
    try {
      // 1–2. Checkpoint + VACUUM INTO: a consistent copy, never a raw copy.
      await database.vacuumInto(snapshotFile.path);
      snapshotDb = await _openDetachedDatabase(snapshotFile.path);
      final schemaVersion = await _validateOpenDatabase(snapshotDb);
      final counts = await _tableCounts(
        snapshotDb,
        schemaVersion: schemaVersion,
      );
      final rows = await _attachmentRows(
        snapshotDb,
        schemaVersion: schemaVersion,
      );
      await snapshotDb.close();
      snapshotDb = null;

      // 3. Hash every file.
      final databaseBytes = await snapshotFile.readAsBytes();
      final payload = <String, List<int>>{v2DatabaseArchivePath: databaseBytes};
      final attachments = <BackupAttachmentEntry>[];
      for (final row in rows) {
        final entry = await _attachmentEntryFor(row);
        attachments.add(entry);
        payload[entry.archivePath] = await File(
          await attachmentStorage.resolveAbsolutePath(entry.storedPath),
        ).readAsBytes();
      }
      final manifestV2 = BackupManifestV2(
        formatVersion: backupFormatVersion,
        appVersion: ProductIdentity.appVersion,
        schemaVersion: schemaVersion,
        createdAtUtc: now,
        vehicleCount: counts['vehicles'] ?? 0,
        recordCounts: counts,
        files: [
          for (final entry in payload.entries)
            BackupFileEntry(
              path: entry.key,
              bytes: entry.value.length,
              sha256: _sha256(entry.value),
            ),
        ],
      );

      // 4. Write to a temp file, re-open it and verify every hash.
      final archive = Archive()
        ..add(
          ArchiveFile.string(manifestPath, _prettyJson(manifestV2.toJson())),
        );
      for (final entry in payload.entries) {
        archive.add(ArchiveFile.bytes(entry.key, entry.value));
      }
      await _writeFile(
        partial,
        ZipEncoder().encodeBytes(archive, modified: now),
      );
      await _verifyWrittenBackup(partial, manifestV2);

      // 5. Only now is the file handed over.
      if (await backupFile.exists()) await backupFile.delete();
      await partial.rename(backupFile.path);
      return (
        BackupManifest(
          backupFormatVersion: backupFormatVersion,
          schemaVersion: schemaVersion,
          createdAtUtc: now,
          databasePath: v2DatabaseArchivePath,
          databaseBytes: databaseBytes.length,
          tableCounts: counts,
          attachments: attachments,
        ),
        manifestV2,
      );
    } finally {
      await snapshotDb?.close();
      await _deleteFileBestEffort(partial);
      if (await workDirectory.exists()) {
        await workDirectory.delete(recursive: true);
      }
    }
  }

  Future<void> _verifyWrittenBackup(
    File file,
    BackupManifestV2 expected,
  ) async {
    final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    for (final entry in expected.files) {
      final found = archive.find(entry.path);
      final bytes = found?.readBytes();
      if (bytes == null ||
          bytes.length != entry.bytes ||
          _sha256(bytes) != entry.sha256) {
        throw const DataSafetyException(
          'The backup file could not be verified after writing. '
          'Nothing was saved.',
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // CSV export (unchanged apart from the VACUUM INTO snapshot)
  // ---------------------------------------------------------------------------

  Future<CsvExportCreationResult> createCsvExport({
    Directory? outputDirectory,
  }) async {
    final now = _clock().toUtc();
    final suggestedName = _timestampedName(
      'drivetracker-csv-export',
      'zip',
      now,
    );
    final directory =
        outputDirectory ??
        await Directory.systemTemp.createTemp('drivetracker_export_');
    await directory.create(recursive: true);
    final exportFile = File(p.join(directory.path, suggestedName));
    await _writeCsvExportPackage(exportFile, now);
    return CsvExportCreationResult(
      file: exportFile,
      suggestedName: suggestedName,
    );
  }

  Future<DataSafetyFileSaveResult> createAndSaveCsvExport() async {
    final export = await createCsvExport();
    try {
      return await _fileBridge.saveFile(
        sourcePath: export.file.path,
        suggestedName: export.suggestedName,
        mimeType: csvExportMimeType,
      );
    } finally {
      await _deleteFileBestEffort(export.file);
    }
  }

  Future<void> _writeCsvExportPackage(File exportFile, DateTime now) async {
    if (database.isInMemory) {
      throw const DataSafetyException(
        'CSV export needs a file-backed database.',
      );
    }
    final workDirectory = await Directory.systemTemp.createTemp(
      'drivetracker_csv_snapshot_',
    );
    final snapshotDatabase = File(p.join(workDirectory.path, 'csv.sqlite'));
    sqflite.Database? snapshotDb;
    try {
      await database.vacuumInto(snapshotDatabase.path);
      snapshotDb = await _openDetachedDatabase(snapshotDatabase.path);
      final schemaVersion = await _validateOpenDatabase(snapshotDb);
      final archive = Archive()
        ..add(
          ArchiveFile.string(
            'README.txt',
            '${ProductIdentity.csvExportTitle}\n'
                'Created: ${now.toIso8601String()}\n'
                'Schema version: $schemaVersion\n',
          ),
        );
      for (final table in _requiredTablesFor(schemaVersion)) {
        final columns = await _columnsFor(snapshotDb, table);
        final rows = await snapshotDb.query(table, orderBy: _orderByFor(table));
        archive.add(
          ArchiveFile.string(
            'csv/$table.csv',
            _csvFor(rows: rows, columns: columns),
          ),
        );
      }
      await exportFile.writeAsBytes(
        ZipEncoder().encodeBytes(archive, modified: now),
        flush: true,
      );
    } finally {
      await snapshotDb?.close();
      if (await workDirectory.exists()) {
        await workDirectory.delete(recursive: true);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Restore pipeline (V1 and V2)
  // ---------------------------------------------------------------------------

  Future<BackupInspection?> pickAndInspectBackup() async {
    final picked = await _fileBridge.pickBackupFile();
    if (picked == null) {
      return null;
    }
    return inspectBackupFile(picked.sourcePath, fileName: picked.fileName);
  }

  /// Steps 1–3: identify, validate, reject newer files. Changes nothing.
  Future<BackupInspection> inspectBackupFile(
    String path, {
    String? fileName,
  }) async {
    final decoded = await _identify(File(path));
    return _validate(decoded, path: path, fileName: fileName);
  }

  Future<DataSafetyRestoreResult> restoreBackupFromFile(
    String path, {
    String? fileName,
  }) async {
    final decoded = await _identify(File(path));
    final inspection = await _validate(decoded, path: path, fileName: fileName);
    final dbPath = await database.resolvedPath;
    final stageDirectory = Directory(
      p.join(
        p.dirname(dbPath),
        'vehnora_restore_staging_${_clock().microsecondsSinceEpoch}',
      ),
    );
    final stagedDatabase = File(p.join(stageDirectory.path, 'restore.db'));
    final stagedAttachmentRoot = Directory(
      p.join(stageDirectory.path, 'files'),
    );

    try {
      // 4. Stage: extract and check the extracted database.
      try {
        await _materializeRestoreStage(
          decoded.archive,
          databaseEntryName: inspection.databaseEntryName,
          stagedDatabase: stagedDatabase,
          stagedAttachmentRoot: stagedAttachmentRoot,
          attachmentPaths: inspection.attachmentPaths,
        );
      } on DataSafetyException {
        rethrow;
      } on FileSystemException {
        throw const DataSafetyException(
          'Not enough free storage to restore this backup. '
          'Nothing was changed.',
        );
      }
      // 5. Migrate the copy only.
      await _migrateStagedCopy(stagedDatabase);

      // 6. Safety snapshot of the current data.
      await beforeSafetyBackup?.call();
      final snapshot = await _createPreRestoreSnapshot();

      // 7. Swap.
      await _swapIn(
        stagedDatabase: stagedDatabase,
        stagedAttachmentRoot: stagedAttachmentRoot,
        rollback: snapshot.directory,
      );
      return DataSafetyRestoreResult(
        inspection: inspection,
        safetyBackupPath: snapshot.directory.path,
      );
    } finally {
      await _deleteDirectoryBestEffort(stageDirectory);
    }
  }

  /// 8. The snapshot from the most recent restore, if still within
  /// [undoRestoreWindow]. Expired snapshots are removed.
  Future<PreRestoreSnapshot?> latestPreRestoreSnapshot() async {
    final root = await _preRestoreRoot();
    if (!await root.exists()) return null;
    PreRestoreSnapshot? latest;
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final snapshot = await _readSnapshot(entity);
      if (snapshot == null ||
          !_clock().toUtc().isBefore(snapshot.availableUntilUtc)) {
        await _deleteDirectoryBestEffort(entity);
        continue;
      }
      if (latest == null ||
          snapshot.createdAtUtc.isAfter(latest.createdAtUtc)) {
        latest = snapshot;
      }
    }
    return latest;
  }

  /// Puts back exactly the data from before the last restore.
  Future<void> undoLastRestore() async {
    final snapshot = await latestPreRestoreSnapshot();
    if (snapshot == null) {
      throw const DataSafetyException('There is no restore to undo.');
    }
    final snapshotDb = File(p.join(snapshot.directory.path, _snapshotDbName));
    final check = await _openDetachedDatabase(snapshotDb.path);
    try {
      await _validateOpenDatabase(check);
    } finally {
      await check.close();
    }
    final dbPath = await database.resolvedPath;
    final work = Directory(
      p.join(
        p.dirname(dbPath),
        'vehnora_undo_${_clock().microsecondsSinceEpoch}',
      ),
    );
    try {
      final stagedDb = File(p.join(work.path, 'undo.db'));
      final stagedFiles = Directory(p.join(work.path, 'files'));
      await stagedDb.parent.create(recursive: true);
      await snapshotDb.copy(stagedDb.path);
      await _copyDirectory(
        Directory(p.join(snapshot.directory.path, 'files')),
        stagedFiles,
      );
      // Keep the restored state until the swap has succeeded.
      final rollback = Directory(p.join(work.path, 'rollback'));
      await rollback.create(recursive: true);
      await database.vacuumInto(p.join(rollback.path, _snapshotDbName));
      final root = await attachmentStorage.managedRootDirectory();
      await _copyDirectory(root, Directory(p.join(rollback.path, 'files')));
      await _swapIn(
        stagedDatabase: stagedDb,
        stagedAttachmentRoot: stagedFiles,
        rollback: rollback,
      );
      await _deleteDirectoryBestEffort(snapshot.directory);
    } finally {
      await _deleteDirectoryBestEffort(work);
    }
  }

  static const _snapshotDbName = 'drive_tracker.db';
  static const _snapshotMetaName = 'snapshot.json';

  Future<Directory> _preRestoreRoot() async {
    final dbPath = await database.resolvedPath;
    return Directory(p.join(p.dirname(dbPath), 'vehnora_pre_restore'));
  }

  Future<PreRestoreSnapshot?> _readSnapshot(Directory directory) async {
    try {
      final meta = File(p.join(directory.path, _snapshotMetaName));
      final json =
          jsonDecode(await meta.readAsString()) as Map<String, Object?>;
      final created = DateTime.parse(json['created_at'] as String).toUtc();
      if (!await File(p.join(directory.path, _snapshotDbName)).exists()) {
        return null;
      }
      return PreRestoreSnapshot(
        directory: directory,
        createdAtUtc: created,
        availableUntilUtc: created.add(undoRestoreWindow),
      );
    } catch (_) {
      return null;
    }
  }

  Future<PreRestoreSnapshot> _createPreRestoreSnapshot() async {
    final root = await _preRestoreRoot();
    final now = _clock().toUtc();
    final directory = Directory(
      p.join(
        root.path,
        'pre_restore_${_timestamp(now)}_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    try {
      await directory.create(recursive: true);
      await database.vacuumInto(p.join(directory.path, _snapshotDbName));
      final attachmentRoot = await attachmentStorage.managedRootDirectory();
      await _copyDirectory(
        attachmentRoot,
        Directory(p.join(directory.path, 'files')),
      );
      await File(p.join(directory.path, _snapshotMetaName)).writeAsString(
        jsonEncode({'created_at': now.toIso8601String()}),
        flush: true,
      );
    } catch (_) {
      await _deleteDirectoryBestEffort(directory);
      throw const DataSafetyException(
        'Could not save a copy of your current data, so nothing was restored.',
      );
    }
    // Keep only the most recent snapshot.
    await for (final entity in root.list(followLinks: false)) {
      if (entity is Directory && entity.path != directory.path) {
        await _deleteDirectoryBestEffort(entity);
      }
    }
    return PreRestoreSnapshot(
      directory: directory,
      createdAtUtc: now,
      availableUntilUtc: now.add(undoRestoreWindow),
    );
  }

  Future<void> _migrateStagedCopy(File stagedDatabase) async {
    final staged = AppDatabase(
      databaseFactory: database.databaseFactory,
      databasePath: stagedDatabase.path,
    );
    try {
      final db = await staged.database; // runs migrations up to current
      await _validateOpenDatabase(db);
    } on DataSafetyException {
      rethrow;
    } catch (_) {
      throw const DataSafetyException(
        'The backup could not be upgraded to this version. '
        'Nothing was changed.',
      );
    } finally {
      await staged.close();
    }
    for (final suffix in ['-wal', '-shm', '-journal']) {
      await _deleteFileBestEffort(File('${stagedDatabase.path}$suffix'));
    }
  }

  /// Replaces the live database and attachments with the staged copies.
  /// [rollback] holds `drive_tracker.db` and `files/` of the state to return
  /// to if anything fails.
  Future<void> _swapIn({
    required File stagedDatabase,
    required Directory stagedAttachmentRoot,
    required Directory rollback,
  }) async {
    final dbPath = await database.resolvedPath;
    final attachmentRoot = await attachmentStorage.managedRootDirectory();
    await database.close();
    try {
      await _deleteDatabaseFiles(dbPath);
      await File(dbPath).parent.create(recursive: true);
      await _moveFile(stagedDatabase, dbPath);
      await _replaceDirectory(stagedAttachmentRoot, attachmentRoot);
      await afterDatabaseInstall?.call();
      final db = await database.database;
      await _validateOpenDatabase(db);
    } catch (_) {
      await database.close();
      await _deleteDatabaseFiles(dbPath);
      await File(p.join(rollback.path, _snapshotDbName)).copy(dbPath);
      if (await attachmentRoot.exists()) {
        await attachmentRoot.delete(recursive: true);
      }
      await _copyDirectory(
        Directory(p.join(rollback.path, 'files')),
        attachmentRoot,
      );
      await database.database;
      throw const DataSafetyException(restoreFailedMessage);
    }
  }

  Future<void> _moveFile(File source, String targetPath) async {
    try {
      await source.rename(targetPath);
    } on FileSystemException {
      await source.copy(targetPath);
      await _deleteFileBestEffort(source);
    }
  }

  Future<void> _replaceDirectory(Directory source, Directory target) async {
    final old = Directory(
      '${target.path}.old_${DateTime.now().microsecondsSinceEpoch}',
    );
    if (await target.exists()) {
      await target.rename(old.path);
    }
    try {
      if (await source.exists()) {
        try {
          await source.rename(target.path);
        } on FileSystemException {
          await _copyDirectory(source, target);
        }
      } else {
        await target.create(recursive: true);
      }
    } catch (_) {
      if (await old.exists() && !await target.exists()) {
        await old.rename(target.path);
      }
      rethrow;
    }
    await _deleteDirectoryBestEffort(old);
  }

  // --- Step 1: identify -------------------------------------------------------

  Future<_DecodedBackup> _identify(File file) async {
    if (!await file.exists()) {
      throw const DataSafetyException('Backup file could not be found.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const DataSafetyException(notABackupMessage);
    }
    final Archive archive;
    final seen = <String>{};
    final duplicates = <String>[];
    try {
      archive = ZipDecoder().decodeBytes(
        bytes,
        callback: (entry) {
          if (!seen.add(entry.name)) duplicates.add(entry.name);
        },
      );
    } catch (_) {
      throw const DataSafetyException(notABackupMessage);
    }
    if (archive.isEmpty) {
      throw const DataSafetyException(notABackupMessage);
    }
    if (duplicates.isNotEmpty) {
      throw DataSafetyException(
        'Backup contains duplicate entry "${duplicates.first}".',
      );
    }
    final manifestEntry = archive.find(manifestPath);
    if (manifestEntry == null || !manifestEntry.isFile) {
      throw const DataSafetyException(notABackupMessage);
    }
    Map<String, Object?> json;
    try {
      final decoded = jsonDecode(utf8.decode(_entryBytes(manifestEntry)));
      if (decoded is! Map) throw const FormatException();
      json = decoded.cast<String, Object?>();
    } catch (_) {
      throw const DataSafetyException(notABackupMessage);
    }
    if (BackupManifestV2.looksLikeV2(json)) {
      return _DecodedBackup(archive, json, formatVersion: 2);
    }
    if (json.containsKey('backupFormatVersion')) {
      return _DecodedBackup(archive, json, formatVersion: 1);
    }
    throw const DataSafetyException(notABackupMessage);
  }

  // --- Steps 2–3: validate and reject newer files ----------------------------

  Future<BackupInspection> _validate(
    _DecodedBackup decoded, {
    required String path,
    String? fileName,
  }) {
    final name = fileName ?? p.basename(path);
    return decoded.formatVersion == 2
        ? _validateV2(decoded, path: path, fileName: name)
        : _validateV1(decoded, path: path, fileName: name);
  }

  Future<BackupInspection> _validateV2(
    _DecodedBackup decoded, {
    required String path,
    required String fileName,
  }) async {
    final rawVersion = decoded.manifestJson['format_version'];
    final rawSchema = decoded.manifestJson['schema_version'];
    if ((rawVersion is int && rawVersion > backupFormatVersion) ||
        (rawSchema is int && rawSchema > DatabaseMigrations.schemaVersion)) {
      throw const DataSafetyException(newerVersionMessage);
    }
    final BackupManifestV2 manifest;
    try {
      manifest = BackupManifestV2.fromJson(decoded.manifestJson);
    } catch (_) {
      throw const DataSafetyException('Backup manifest is missing or invalid.');
    }
    if (manifest.formatVersion != backupFormatVersion) {
      throw DataSafetyException(
        'Backup format ${manifest.formatVersion} is not supported.',
      );
    }

    // Every listed path is safe, unique, present and matches its hash; every
    // archive file is listed.
    final listed = <String, BackupFileEntry>{};
    for (final file in manifest.files) {
      final safe = _normalizeArchivePath(file.path);
      if (safe != v2DatabaseArchivePath &&
          !safe.startsWith('$attachmentsRoot/')) {
        throw DataSafetyException('Backup contains unexpected entry "$safe".');
      }
      if (listed.containsKey(safe)) {
        throw const DataSafetyException('Backup manifest lists a file twice.');
      }
      listed[safe] = file;
    }
    for (final entry in decoded.archive) {
      if (!entry.isFile) continue;
      final name = _normalizeArchivePath(entry.name);
      if (name == manifestPath) continue;
      if (!listed.containsKey(name)) {
        throw DataSafetyException('Backup contains unexpected entry "$name".');
      }
    }
    if (!listed.containsKey(v2DatabaseArchivePath)) {
      throw const DataSafetyException('Backup is missing its database.');
    }
    for (final file in listed.values) {
      final entry = decoded.archive.find(file.path);
      if (entry == null || !entry.isFile) {
        throw DataSafetyException('Backup is missing "${file.path}".');
      }
      final bytes = _entryBytes(entry);
      if (bytes.length != file.bytes || _sha256(bytes) != file.sha256) {
        throw DataSafetyException(
          file.path == v2DatabaseArchivePath
              ? 'Backup database is damaged (checksum mismatch).'
              : 'Backup attachment "${file.path}" is damaged '
                    '(checksum mismatch).',
        );
      }
    }

    final dbBytes = _entryBytes(decoded.archive.find(v2DatabaseArchivePath)!);
    final checked = await _checkDatabaseBytes(
      dbBytes,
      expectedSchemaVersion: manifest.schemaVersion,
      expectedCounts: manifest.recordCounts,
    );
    final attachmentPaths = checked.attachmentPaths;
    final listedAttachments = listed.keys
        .where((path) => path.startsWith('$attachmentsRoot/'))
        .toSet();
    if (!_sameStringSet(attachmentPaths.toSet(), listedAttachments)) {
      throw const DataSafetyException(
        'Backup attachment files do not match the database.',
      );
    }
    return BackupInspection(
      path: path,
      fileName: fileName,
      databaseEntryName: v2DatabaseArchivePath,
      attachmentPaths: attachmentPaths,
      manifest: BackupManifest(
        backupFormatVersion: manifest.formatVersion,
        schemaVersion: manifest.schemaVersion,
        createdAtUtc: manifest.createdAtUtc,
        databasePath: v2DatabaseArchivePath,
        databaseBytes: dbBytes.length,
        tableCounts: manifest.recordCounts,
        attachments: [
          for (final row in checked.attachmentRows)
            _attachmentFromRow(
              row,
              listed[_safeAttachmentPath(row['stored_path'] as String)]!.bytes,
            ),
        ],
      ),
    );
  }

  BackupAttachmentEntry _attachmentFromRow(
    Map<String, Object?> row,
    int fileSize,
  ) {
    final storedPath = _safeAttachmentPath(row['stored_path'] as String);
    return BackupAttachmentEntry(
      id: row['id'] as String,
      storedPath: storedPath,
      archivePath: storedPath,
      fileName: row['file_name'] as String,
      fileSize: fileSize,
      parentType: row['parent_type'] as String,
      parentId: row['parent_id'] as String,
      mimeType: row['mime_type'] as String?,
    );
  }

  /// V1: the existing V1.1/V1.2 checks, unchanged in substance.
  Future<BackupInspection> _validateV1(
    _DecodedBackup decoded, {
    required String path,
    required String fileName,
  }) async {
    final archive = decoded.archive;
    for (final entry in archive) {
      final name = _normalizeArchivePath(entry.name);
      final allowed =
          name == manifestPath ||
          name == databaseArchivePath ||
          name.startsWith('$attachmentsRoot/');
      if (!allowed) {
        throw DataSafetyException('Backup contains unexpected entry "$name".');
      }
    }
    final rawSchema = decoded.manifestJson['schemaVersion'];
    if (rawSchema is int && rawSchema > DatabaseMigrations.schemaVersion) {
      throw const DataSafetyException(newerVersionMessage);
    }
    final databaseEntry = _requiredArchiveFile(archive, databaseArchivePath);
    if (databaseEntry.size <= 0) {
      throw const DataSafetyException('Backup database is empty.');
    }
    final BackupManifest manifest;
    try {
      manifest = BackupManifest.fromJson(decoded.manifestJson);
    } catch (_) {
      throw const DataSafetyException('Backup manifest is missing or invalid.');
    }
    if (manifest.backupFormatVersion != legacyBackupFormatVersion) {
      throw DataSafetyException(
        'Backup format ${manifest.backupFormatVersion} is not supported.',
      );
    }
    if (manifest.databasePath != databaseArchivePath) {
      throw const DataSafetyException(
        'Backup manifest database path is invalid.',
      );
    }
    if (manifest.databaseBytes != databaseEntry.size) {
      throw const DataSafetyException(
        'Backup database size does not match manifest.',
      );
    }
    final checked = await _checkDatabaseBytes(
      _entryBytes(databaseEntry),
      expectedSchemaVersion: manifest.schemaVersion,
      expectedCounts: manifest.tableCounts,
    );
    _validateAttachmentEntries(
      archive: archive,
      rows: checked.attachmentRows,
      manifest: manifest,
      attachmentPaths: checked.attachmentPaths,
    );
    return BackupInspection(
      path: path,
      fileName: fileName,
      manifest: manifest,
      attachmentPaths: checked.attachmentPaths,
    );
  }

  Future<_CheckedDatabase> _checkDatabaseBytes(
    List<int> bytes, {
    required int expectedSchemaVersion,
    required Map<String, int> expectedCounts,
  }) async {
    final tempDirectory = await Directory.systemTemp.createTemp(
      'drivetracker_validate_',
    );
    final tempDatabase = File(p.join(tempDirectory.path, 'validate.sqlite'));
    sqflite.Database? db;
    try {
      try {
        await _writeFile(tempDatabase, bytes);
      } on FileSystemException {
        throw const DataSafetyException(
          'Not enough free storage to check this backup. Nothing was changed.',
        );
      }
      db = await _openDetachedDatabase(tempDatabase.path);
      final schemaVersion = await _validateOpenDatabase(db);
      if (schemaVersion != expectedSchemaVersion) {
        throw const DataSafetyException(
          'Backup database schema does not match manifest.',
        );
      }
      final counts = await _tableCounts(db, schemaVersion: schemaVersion);
      if (!_sameCounts(counts, expectedCounts)) {
        throw const DataSafetyException(
          'Backup table counts do not match manifest.',
        );
      }
      final rows = await _attachmentRows(db, schemaVersion: schemaVersion);
      return _CheckedDatabase(rows, [
        for (final row in rows)
          _safeAttachmentPath(row['stored_path'] as String),
      ]);
    } on DataSafetyException {
      rethrow;
    } catch (_) {
      throw const DataSafetyException(
        'Backup database could not be validated.',
      );
    } finally {
      await db?.close();
      await _deleteDirectoryBestEffort(tempDirectory);
    }
  }

  Future<void> _materializeRestoreStage(
    Archive archive, {
    required String databaseEntryName,
    required File stagedDatabase,
    required Directory stagedAttachmentRoot,
    required List<String> attachmentPaths,
  }) async {
    final databaseEntry = _requiredArchiveFile(archive, databaseEntryName);
    await stagedDatabase.parent.create(recursive: true);
    await _writeFile(stagedDatabase, _entryBytes(databaseEntry));
    await stagedAttachmentRoot.create(recursive: true);
    final rootPath = p.normalize(stagedAttachmentRoot.path);
    for (final attachmentPath in attachmentPaths) {
      final entry = _requiredArchiveFile(archive, attachmentPath);
      final target = File(p.join(stagedAttachmentRoot.path, attachmentPath));
      final targetPath = p.normalize(target.path);
      if (targetPath == rootPath || !p.isWithin(rootPath, targetPath)) {
        throw const DataSafetyException('Backup attachment path is invalid.');
      }
      await target.parent.create(recursive: true);
      await _writeFile(target, _entryBytes(entry));
    }
    // Step 4 checks (integrity_check, foreign_key_check) on the extracted copy.
    final db = await _openDetachedDatabase(stagedDatabase.path);
    try {
      await _validateOpenDatabase(db);
    } finally {
      await db.close();
    }
  }

  // ---------------------------------------------------------------------------
  // Storage summary
  // ---------------------------------------------------------------------------

  Future<DataStorageSummary> storageSummary() async {
    final dbPath = await database.resolvedPath;
    final databaseBytes = await _databaseFilesSize(dbPath);
    final db = await database.database;
    final schemaVersion = await _schemaVersion(db);
    final rows = await _attachmentRows(db, schemaVersion: schemaVersion);
    var attachmentBytes = 0;
    for (final row in rows) {
      final storedPath = _safeAttachmentPath(row['stored_path'] as String);
      try {
        final file = File(
          await attachmentStorage.resolveAbsolutePath(storedPath),
        );
        if (await file.exists()) {
          attachmentBytes += await file.length();
        }
      } catch (_) {
        // Storage summary should still load if a file has gone missing.
      }
    }
    return DataStorageSummary(
      databaseBytes: databaseBytes,
      attachmentCount: rows.length,
      attachmentBytes: attachmentBytes,
      schemaVersion: schemaVersion,
      backupFormatVersion: backupFormatVersion,
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _sha256(List<int> bytes) => crypto.sha256.convert(bytes).toString();

  Future<BackupAttachmentEntry> _attachmentEntryFor(
    Map<String, Object?> row,
  ) async {
    final storedPath = _safeAttachmentPath(row['stored_path'] as String);
    final file = File(await attachmentStorage.resolveAbsolutePath(storedPath));
    if (!await file.exists()) {
      throw DataSafetyException(
        'Attachment "${row['file_name']}" is missing and cannot be backed up.',
      );
    }
    final actualSize = await file.length();
    if (actualSize <= 0) {
      throw DataSafetyException(
        'Attachment "${row['file_name']}" is empty and cannot be backed up.',
      );
    }
    final recordedSize = row['file_size'] as int?;
    if (recordedSize != null && recordedSize != actualSize) {
      throw DataSafetyException(
        'Attachment "${row['file_name']}" no longer matches its metadata.',
      );
    }
    return _attachmentFromRow(row, actualSize);
  }

  void _validateAttachmentEntries({
    required Archive archive,
    required List<Map<String, Object?>> rows,
    required BackupManifest manifest,
    required List<String> attachmentPaths,
  }) {
    if (manifest.attachments.length != rows.length) {
      throw const DataSafetyException(
        'Backup attachment count does not match the database.',
      );
    }
    final manifestByPath = {
      for (final attachment in manifest.attachments)
        _safeAttachmentPath(attachment.storedPath): attachment,
    };
    if (manifestByPath.length != manifest.attachments.length) {
      throw const DataSafetyException(
        'Backup manifest has duplicate attachments.',
      );
    }
    final databasePaths = attachmentPaths.toSet();
    final archiveAttachmentPaths = archive
        .where((entry) => entry.isFile)
        .map((entry) => _normalizeArchivePath(entry.name))
        .where((name) => name.startsWith('$attachmentsRoot/'))
        .toSet();
    if (!_sameStringSet(databasePaths, archiveAttachmentPaths)) {
      throw const DataSafetyException(
        'Backup attachment files do not match the database.',
      );
    }

    for (final row in rows) {
      final storedPath = _safeAttachmentPath(row['stored_path'] as String);
      final entry = _requiredArchiveFile(archive, storedPath);
      final manifestEntry = manifestByPath[storedPath];
      if (manifestEntry == null) {
        throw const DataSafetyException(
          'Backup manifest is missing an attachment entry.',
        );
      }
      if (manifestEntry.archivePath != storedPath ||
          manifestEntry.id != row['id'] ||
          manifestEntry.parentType != row['parent_type'] ||
          manifestEntry.parentId != row['parent_id'] ||
          manifestEntry.fileName != row['file_name']) {
        throw const DataSafetyException(
          'Backup attachment metadata does not match the database.',
        );
      }
      final recordedSize = row['file_size'] as int?;
      if (manifestEntry.fileSize != entry.size ||
          (recordedSize != null && recordedSize != entry.size) ||
          entry.size <= 0) {
        throw const DataSafetyException(
          'Backup attachment size does not match metadata.',
        );
      }
    }
  }

  ArchiveFile _requiredArchiveFile(Archive archive, String name) {
    final entry = archive.find(name);
    if (entry == null || !entry.isFile) {
      throw DataSafetyException('Backup is missing "$name".');
    }
    return entry;
  }

  Future<sqflite.Database> _openDetachedDatabase(String path) async {
    final db = await database.databaseFactory.openDatabase(path);
    await db.execute('PRAGMA foreign_keys = ON');
    return db;
  }

  Future<int> _schemaVersion(sqflite.DatabaseExecutor db) async {
    final rows = await db.rawQuery('PRAGMA user_version');
    if (rows.isEmpty) {
      throw const DataSafetyException(
        'Database schema version is unavailable.',
      );
    }
    final value = rows.first.values.first;
    if (value is! int) {
      throw const DataSafetyException('Database schema version is invalid.');
    }
    return value;
  }

  Future<Map<String, int>> _tableCounts(
    sqflite.DatabaseExecutor db, {
    required int schemaVersion,
  }) async {
    final counts = <String, int>{};
    for (final table in _requiredTablesFor(schemaVersion)) {
      final rows = await db.rawQuery('SELECT COUNT(*) AS count FROM $table');
      counts[table] = rows.first['count'] as int;
    }
    return counts;
  }

  Future<List<Map<String, Object?>>> _attachmentRows(
    sqflite.DatabaseExecutor db, {
    required int schemaVersion,
  }) async {
    if (schemaVersion < 4) {
      return const [];
    }
    return db.query('attachments', orderBy: 'created_at ASC, id ASC');
  }

  List<String> _requiredTablesFor(int schemaVersion) {
    return DatabaseMigrations.requiredTablesFor(schemaVersion);
  }

  Future<List<String>> _columnsFor(
    sqflite.DatabaseExecutor db,
    String table,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    return [for (final row in info) row['name'] as String];
  }

  String? _orderByFor(String table) {
    return switch (table) {
      'app_settings' || 'app_meta' => 'key ASC',
      'income_activity_expenses' =>
        'income_id ASC, created_at ASC, expense_id ASC',
      'service_items' => 'service_id ASC, created_at ASC, id ASC',
      _ => 'created_at ASC, id ASC',
    };
  }

  String _csvFor({
    required List<Map<String, Object?>> rows,
    required List<String> columns,
  }) {
    final buffer = StringBuffer();
    buffer.writeln(columns.map(_csvCell).join(','));
    for (final row in rows) {
      buffer.writeln(columns.map((column) => _csvCell(row[column])).join(','));
    }
    return buffer.toString();
  }

  String _csvCell(Object? value) {
    if (value == null) {
      return '';
    }
    final text = value.toString();
    final escaped = text.replaceAll('"', '""');
    if (escaped.contains(',') ||
        escaped.contains('"') ||
        escaped.contains('\n') ||
        escaped.contains('\r')) {
      return '"$escaped"';
    }
    return escaped;
  }

  Future<int> _databaseFilesSize(String dbPath) async {
    var total = 0;
    for (final path in [dbPath, '$dbPath-wal', '$dbPath-shm']) {
      final file = File(path);
      if (await file.exists()) {
        total += await file.length();
      }
    }
    return total;
  }

  Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    if (!await source.exists()) {
      return;
    }
    await for (final entity in source.list(
      recursive: true,
      followLinks: false,
    )) {
      final relative = p.relative(entity.path, from: source.path);
      final targetPath = p.join(target.path, relative);
      if (entity is Directory) {
        await Directory(targetPath).create(recursive: true);
      } else if (entity is File) {
        await File(targetPath).parent.create(recursive: true);
        await entity.copy(targetPath);
      }
    }
  }

  Future<void> _deleteFileBestEffort(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Temporary generated files are safe to leave for OS cleanup.
    }
  }

  bool _sameCounts(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) {
      return false;
    }
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  bool _sameStringSet(Set<String> a, Set<String> b) {
    return a.length == b.length && a.every(b.contains);
  }

  String _safeAttachmentPath(String path) {
    final normalized = _normalizeArchivePath(path);
    if (!normalized.startsWith('$attachmentsRoot/')) {
      throw const DataSafetyException('Backup attachment path is invalid.');
    }
    return normalized;
  }

  String _normalizeArchivePath(String path) {
    final value = path.trim();
    if (value.isEmpty ||
        value.contains('\\') ||
        value.contains('\u0000') ||
        value.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(value)) {
      throw const DataSafetyException('Backup contains an unsafe file path.');
    }
    final parts = value.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw const DataSafetyException('Backup contains an unsafe file path.');
    }
    final normalized = p.posix.normalize(value);
    if (normalized != value) {
      throw const DataSafetyException('Backup contains an unsafe file path.');
    }
    return normalized;
  }

  String _prettyJson(Map<String, Object?> json) {
    return const JsonEncoder.withIndent('  ').convert(json);
  }

  List<int> _entryBytes(ArchiveFile entry) {
    final List<int>? bytes;
    try {
      bytes = entry.readBytes();
    } catch (_) {
      throw DataSafetyException(
        'Backup entry "${entry.name}" could not be read.',
      );
    }
    if (bytes == null) {
      throw DataSafetyException(
        'Backup entry "${entry.name}" could not be read.',
      );
    }
    return bytes;
  }

  Future<int> _validateOpenDatabase(sqflite.DatabaseExecutor db) async {
    final schemaVersion = await _schemaVersion(db);
    if (schemaVersion > DatabaseMigrations.schemaVersion) {
      throw const DataSafetyException(newerVersionMessage);
    }
    if (schemaVersion < 1) {
      throw DataSafetyException(
        'Backup schema version $schemaVersion is not supported.',
      );
    }
    try {
      await DatabaseMigrations.validateSchema(
        db,
        expectedVersion: schemaVersion,
      );
    } on StateError {
      throw const DataSafetyException('Backup database schema is incomplete.');
    }
    final integrityRows = await db.rawQuery('PRAGMA integrity_check');
    final integrity = integrityRows.isEmpty
        ? null
        : integrityRows.first.values.first?.toString().toLowerCase();
    if (integrity != 'ok') {
      throw const DataSafetyException(
        'Backup database integrity check failed.',
      );
    }
    final foreignKeyRows = await db.rawQuery('PRAGMA foreign_key_check');
    if (foreignKeyRows.isNotEmpty) {
      throw const DataSafetyException(
        'Backup database relationship check failed.',
      );
    }
    return schemaVersion;
  }

  Future<void> _deleteDatabaseFiles(String dbPath) async {
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      await _deleteFileBestEffort(File('$dbPath$suffix'));
    }
  }

  Future<void> _deleteDirectoryBestEffort(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Leftover temp folders are harmless.
    }
  }

  String _timestamp(DateTime now) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }

  String _timestampedName(String prefix, String extension, DateTime now) {
    return '$prefix-${_timestamp(now)}.$extension';
  }
}

class _DecodedBackup {
  const _DecodedBackup(
    this.archive,
    this.manifestJson, {
    required this.formatVersion,
  });

  final Archive archive;
  final Map<String, Object?> manifestJson;
  final int formatVersion;
}

class _CheckedDatabase {
  const _CheckedDatabase(this.attachmentRows, this.attachmentPaths);

  final List<Map<String, Object?>> attachmentRows;
  final List<String> attachmentPaths;
}
