import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:drivetracker/core/database/database_migrations.dart';
import 'package:drivetracker/features/attachments/domain/attachment.dart';
import 'package:drivetracker/features/attachments/domain/attachment_io.dart';
import 'package:drivetracker/features/daily_records/domain/refuel.dart';
import 'package:drivetracker/features/data_safety/data/app_meta_repository.dart';
import 'package:drivetracker/features/data_safety/domain/data_safety_service.dart';
import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures/v1_2_release/legacy_data_safety_service.dart' as v12;
import 'helpers/test_services.dart';

void main() {
  group('Backup V2 write', () {
    test('manifest lists every file with a matching SHA-256', () async {
      final s = await createFileBackedTestServices();
      await _seed(s, 'Source car');
      final dir = await _tempDir('dt_v2_write_');
      final backup = await _safety(s).createBackup(outputDirectory: dir);
      final archive = ZipDecoder().decodeBytes(await backup.file.readAsBytes());
      final manifest = backup.manifestV2!;
      expect(manifest.formatVersion, 2);
      expect(manifest.schemaVersion, DatabaseMigrations.schemaVersion);
      expect(manifest.vehicleCount, 1);
      expect(manifest.files, hasLength(3), reason: 'db + 2 attachments');
      final names = archive.where((e) => e.isFile).map((e) => e.name).toSet();
      expect(names, {
        DataSafetyService.manifestPath,
        for (final f in manifest.files) f.path,
      });
      for (final file in manifest.files) {
        final bytes = archive.find(file.path)!.readBytes()!;
        expect(crypto.sha256.convert(bytes).toString(), file.sha256);
      }
      expect(
        Directory(dir.path)
            .listSync()
            .whereType<File>()
            .map((f) => p.extension(f.path)),
        ['.dtbackup'],
        reason: 'no .partial file is left behind',
      );
    });

    test('last backup is recorded only after the user saves it', () async {
      final s = await createFileBackedTestServices();
      await _seed(s, 'Car');
      final meta = AppMetaRepository(s.database);
      final bridge = _Bridge()..cancel = true;
      await _safety(s, bridge: bridge).createAndSaveBackup();
      expect((await meta.backupStatus()).lastBackupAt, isNull);

      bridge.cancel = false;
      await _safety(s, bridge: bridge).createAndSaveBackup();
      final status = await meta.backupStatus();
      expect(status.lastBackupAt, DateTime.utc(2026, 9, 10, 12));
      expect(status.lastBackupRecordCount, greaterThan(0));
    });

    test(
      'V1.2 rejects a V2 file with its normal invalid-backup error',
      () async {
        final s = await createFileBackedTestServices();
        await _seed(s, 'Car');
        final dir = await _tempDir('dt_v2_downgrade_');
        final backup = await _safety(s).createBackup(outputDirectory: dir);
        final legacy = v12.DataSafetyService(
          database: s.database,
          attachmentStorage: _storage(s),
        );
        await expectLater(
          legacy.inspectBackupFile(backup.file.path),
          throwsA(isA<v12.DataSafetyException>()),
        );
        await expectLater(
          legacy.restoreBackupFromFile(backup.file.path),
          throwsA(isA<v12.DataSafetyException>()),
        );
        expect((await s.vehicles.listActive()).single.name, 'Car');
      },
    );
  });

  group('Backup V2 restore', () {
    test(
      'round trip: back up, wipe, restore — tables and files equal',
      () async {
        final source = await createFileBackedTestServices();
        await _seed(source, 'Round trip');
        final before = await _state(source);
        final dir = await _tempDir('dt_v2_round_');
        final backup = await _safety(source).createBackup(outputDirectory: dir);

        final target = await createFileBackedTestServices();
        await _safety(target).restoreBackupFromFile(backup.file.path);
        final after = await _state(target);
        expect(after.tables, before.tables);
        expect(after.files, before.files);
        expect(after.files, hasLength(2));
      },
    );

    test('V1 file from the V1.2 writer still restores', () async {
      final source = await createFileBackedTestServices();
      await _seed(source, 'Legacy writer');
      final before = await _state(source);
      final dir = await _tempDir('dt_v1_from_v12_');
      final backup = await v12.DataSafetyService(
        database: source.database,
        attachmentStorage: _storage(source),
      ).createBackup(outputDirectory: dir);
      final target = await createFileBackedTestServices();
      final inspection = await _safety(target)
          .inspectBackupFile(backup.file.path);
      expect(inspection.formatVersion, 1);
      await _safety(target).restoreBackupFromFile(backup.file.path);
      final after = await _state(target);
      expect(after.tables, before.tables);
      expect(after.files, before.files);
    });

    group('corrupt or unsuitable files fail cleanly and change nothing', () {
      late TestServices target;
      late _State original;
      late File valid;
      late Directory dir;

      setUp(() async {
        final source = await createFileBackedTestServices();
        await _seed(source, 'From backup');
        dir = await _tempDir('dt_v2_corrupt_');
        valid = (await _safety(source).createBackup(outputDirectory: dir)).file;
        target = await createFileBackedTestServices();
        await _seed(target, 'Current data');
        original = await _state(target);
      });

      Future<void> expectRejected(
        File file, {
        String? message,
        BackupFileWriter? writer,
      }) async {
        final matcher = isA<DataSafetyException>();
        await expectLater(
          _safety(target, writer: writer).restoreBackupFromFile(file.path),
          throwsA(
            message == null
                ? matcher
                : matcher.having((e) => e.message, 'message', message),
          ),
        );
        final now = await _state(target);
        expect(now.tables, original.tables, reason: 'database untouched');
        expect(now.files, original.files, reason: 'attachments untouched');
        expect(
          await _safety(target).latestPreRestoreSnapshot(),
          isNull,
          reason: 'no snapshot means nothing was swapped',
        );
      }

      Future<File> rewrite(
        String name,
        void Function(Map<String, List<int>> files, Map<String, Object?> json)
        change, {
        bool rehash = false,
      }) async {
        final archive = ZipDecoder().decodeBytes(await valid.readAsBytes());
        final files = <String, List<int>>{
          for (final e in archive.where((e) => e.isFile))
            if (e.name != DataSafetyService.manifestPath)
              e.name: e.readBytes()!,
        };
        final json = jsonDecode(
          utf8.decode(
            archive.find(DataSafetyService.manifestPath)!.readBytes()!,
          ),
        ) as Map<String, Object?>;
        change(files, json);
        if (rehash) {
          json['files'] = [
            for (final e in files.entries)
              {
                'path': e.key,
                'bytes': e.value.length,
                'sha256': crypto.sha256.convert(e.value).toString(),
              },
          ];
        }
        final out = Archive()
          ..add(ArchiveFile.string('manifest.json', jsonEncode(json)));
        for (final e in files.entries) {
          out.add(ArchiveFile.bytes(e.key, e.value));
        }
        return File(p.join(dir.path, '$name.dtbackup'))
            .writeAsBytes(ZipEncoder().encodeBytes(out));
      }

      test('zero-byte file', () async {
        final file = await File(p.join(dir.path, 'empty.dtbackup')).create();
        await expectRejected(
          file,
          message: DataSafetyService.notABackupMessage,
        );
      });

      test('truncated zip', () async {
        final bytes = await valid.readAsBytes();
        final file = await File(p.join(dir.path, 'truncated.dtbackup'))
            .writeAsBytes(bytes.sublist(0, bytes.length ~/ 2));
        await expectRejected(file);
      });

      test('not a zip', () async {
        final file = await File(p.join(dir.path, 'text.dtbackup'))
            .writeAsString('hello');
        await expectRejected(
          file,
          message: DataSafetyService.notABackupMessage,
        );
      });

      test('zip without a database', () async {
        final file = await rewrite('nodb', (files, _) {
          files.remove(DataSafetyService.v2DatabaseArchivePath);
        });
        await expectRejected(file);
        final relisted = await rewrite('nodb_relisted', (files, _) {
          files.remove(DataSafetyService.v2DatabaseArchivePath);
        }, rehash: true);
        await expectRejected(
          relisted,
          message: 'Backup is missing its database.',
        );
      });

      test('hash mismatch in the database', () async {
        final file = await rewrite('dbhash', (files, _) {
          final db = [...files[DataSafetyService.v2DatabaseArchivePath]!];
          db[db.length ~/ 2] ^= 0xff;
          files[DataSafetyService.v2DatabaseArchivePath] = db;
        });
        await expectRejected(
          file,
          message: 'Backup database is damaged (checksum mismatch).',
        );
      });

      test('hash mismatch in one attachment', () async {
        final file = await rewrite('atthash', (files, _) {
          final key = files.keys.firstWhere((k) => k.startsWith('attach'));
          files[key] = [...files[key]!, 1];
        });
        await expectRejected(file);
      });

      test('missing attachment listed in the manifest', () async {
        final file = await rewrite('attmissing', (files, _) {
          files.remove(files.keys.firstWhere((k) => k.startsWith('attach')));
        });
        await expectRejected(file);
      });

      test('database that fails integrity_check', () async {
        final file = await rewrite('integrity', (files, _) {
          final db = [...files[DataSafetyService.v2DatabaseArchivePath]!];
          // Scramble the middle pages but keep the header readable.
          for (var i = 4096; i < db.length - 4096; i += 7) {
            db[i] ^= 0x5a;
          }
          files[DataSafetyService.v2DatabaseArchivePath] = db;
        }, rehash: true);
        await expectRejected(file);
      });

      test('schema_version newer than supported', () async {
        final file = await rewrite('newer', (_, json) {
          json['schema_version'] = DatabaseMigrations.schemaVersion + 1;
        });
        await expectRejected(
          file,
          message: DataSafetyService.newerVersionMessage,
        );
        final newerFormat = await rewrite('newer_format', (_, json) {
          json['format_version'] = 3;
        });
        await expectRejected(
          newerFormat,
          message: DataSafetyService.newerVersionMessage,
        );
      });

      test('manifest with a path-traversal entry', () async {
        final file = await rewrite('traversal', (files, _) {
          files['attachments/../../evil.txt'] = utf8.encode('x');
        }, rehash: true);
        await expectRejected(
          file,
          message: 'Backup contains an unsafe file path.',
        );
      });

      test('low storage while staging (temp write throws)', () async {
        var writes = 0;
        await expectRejected(
          valid,
          writer: (file, bytes) async {
            // Let validation pass, then fail while extracting.
            if (++writes > 1) {
              throw const FileSystemException('No space left on device');
            }
            await file.writeAsBytes(bytes, flush: true);
          },
        );
      });
    });

    test('undo restore brings back the exact previous state', () async {
      final source = await createFileBackedTestServices();
      await _seed(source, 'From backup');
      final dir = await _tempDir('dt_v2_undo_');
      final backup = await _safety(source).createBackup(outputDirectory: dir);
      final target = await createFileBackedTestServices();
      await _seed(target, 'Before restore');
      final before = await _state(target);

      var now = DateTime.utc(2026, 9, 10, 12);
      DataSafetyService service() => _safety(target, clock: () => now);
      await service().restoreBackupFromFile(backup.file.path);
      expect((await target.vehicles.listActive()).single.name, 'From backup');
      final snapshot = await service().latestPreRestoreSnapshot();
      expect(snapshot, isNotNull);
      expect(
        snapshot!.availableUntilUtc,
        DateTime.utc(2026, 9, 17, 12),
        reason: '7 days',
      );

      now = now.add(const Duration(days: 6));
      await service().undoLastRestore();
      final after = await _state(target);
      expect(after.tables, before.tables);
      expect(after.files, before.files);
      expect(await service().latestPreRestoreSnapshot(), isNull);
    });

    test(
      'undo expires after 7 days and only the latest restore is kept',
      () async {
        final source = await createFileBackedTestServices();
        await _seed(source, 'From backup');
        final dir = await _tempDir('dt_v2_undo_expiry_');
        final backup = await _safety(source).createBackup(outputDirectory: dir);
        final target = await createFileBackedTestServices();
        await _seed(target, 'Before restore');
        var now = DateTime.utc(2026, 9, 10, 12);
        DataSafetyService service() => _safety(target, clock: () => now);

        await service().restoreBackupFromFile(backup.file.path);
        now = now.add(const Duration(hours: 1));
        await service().restoreBackupFromFile(backup.file.path);
        final root = Directory(
          p.join(
            p.dirname(await target.database.resolvedPath),
            'vehnora_pre_restore',
          ),
        );
        expect(root.listSync().whereType<Directory>(), hasLength(1));

        now = now.add(const Duration(days: 7));
        expect(await service().latestPreRestoreSnapshot(), isNull);
        await expectLater(
          service().undoLastRestore(),
          throwsA(isA<DataSafetyException>()),
        );
      },
    );
  });
}

class _State {
  const _State(this.tables, this.files);
  final Map<String, List<Map<String, Object?>>> tables;
  final Map<String, String> files;
}

Future<_State> _state(TestServices s) async {
  final db = await s.database.database;
  final tables = <String, List<Map<String, Object?>>>{};
  for (final table in DatabaseMigrations.requiredTablesFor(
    DatabaseMigrations.schemaVersion,
  )) {
    final order = switch (table) {
      'app_settings' || 'app_meta' => 'key',
      'income_activity_expenses' => 'expense_id',
      _ => 'id',
    };
    tables[table] = await db.query(table, orderBy: order);
  }
  final files = <String, String>{};
  final root = s.attachmentRoot;
  if (await root.exists()) {
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      files[p.relative(f.path, from: root.path).replaceAll(r'\', '/')] = crypto
          .sha256
          .convert(await f.readAsBytes())
          .toString();
    }
  }
  return _State(tables, files);
}

Future<void> _seed(TestServices s, String name) async {
  final vehicle = await s.vehicleService.addVehicle(
    VehicleDraft(
      name: name,
      make: 'Ford',
      model: 'Focus',
      currentOdometer: 10000,
      fuelType: FuelType.petrol,
      distanceUnit: DistanceUnit.miles,
    ),
  );
  await s.refuelService.createRefuel(
    RefuelDraft(
      vehicleId: vehicle.id,
      eventDateTime: DateTime.utc(2026, 2, 1, 9),
      odometer: 10100,
      fuelType: FuelType.petrol,
      totalCostMinor: 5000,
      volumeMillilitres: 40000,
      unitPriceMicrosPerLitre: 1250000,
      isFullTank: true,
      missedPreviousRefuel: false,
      entryMode: RefuelEntryMode.litresPrice,
    ),
    confirmLargeIncrease: true,
  );
  final document = await s.documentService.createDocument(
    VehicleDocumentDraft(
      vehicleId: vehicle.id,
      category: 'MOT',
      title: 'MOT certificate',
      expiryDate: DateTime(2027, 1, 21),
    ),
  );
  final dir = await _tempDir('dt_v2_src_');
  for (final (index, bytes) in [
    [37, 80, 68, 70, 45, 49, 10, 1, 2, 3],
    [137, 80, 78, 71, 13, 10, 26, 10, 9],
  ].indexed) {
    final file = await File(p.join(dir.path, 'scan$index.bin'))
        .writeAsBytes(bytes);
    await s.attachmentService.addAttachment(
      parentType: AttachmentParentType.document,
      parentId: document.id,
      source: AttachmentSource(
        sourcePath: file.path,
        fileName: 'scan$index.pdf',
        mimeType: 'application/pdf',
        fileSize: bytes.length,
      ),
    );
  }
}

DataSafetyService _safety(
  TestServices s, {
  DataSafetyFileBridge? bridge,
  BackupFileWriter? writer,
  DateTime Function()? clock,
}) {
  return DataSafetyService(
    database: s.database,
    attachmentStorage: _storage(s),
    fileBridge: bridge ?? _Bridge(),
    clock: clock ?? () => DateTime.utc(2026, 9, 10, 12),
    fileWriter: writer,
  );
}

ManagedAttachmentStorage _storage(TestServices s) =>
    ManagedAttachmentStorage(rootDirectory: () async => s.attachmentRoot);

Future<Directory> _tempDir(String prefix) async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp(prefix);
  addTearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });
  return dir;
}

class _Bridge implements DataSafetyFileBridge {
  bool cancel = false;

  @override
  Future<PickedBackupFile?> pickBackupFile() async => null;

  @override
  Future<DataSafetyFileSaveResult> saveFile({
    required String sourcePath,
    required String suggestedName,
    required String mimeType,
  }) async {
    return DataSafetyFileSaveResult(
      cancel
          ? DataSafetyFileSaveStatus.cancelled
          : DataSafetyFileSaveStatus.saved,
    );
  }
}
