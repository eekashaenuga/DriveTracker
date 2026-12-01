import 'dart:io';

import 'package:drivetracker/core/product_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'V1.3 release identity preserves installed V1.0, V1.1 and V1.2 upgrades',
    () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();

      expect(
        pubspec,
        matches(RegExp(r'^version:\s+1\.3\.0\+4$', multiLine: true)),
      );
      final version = RegExp(
        r'^version:\s+([^+\s]+)\+(\d+)$',
        multiLine: true,
      ).firstMatch(pubspec)!;
      expect(version.group(1), '1.3.0');
      // Must exceed V1.2.0+3 so Android upgrades over the installed release.
      expect(int.parse(version.group(2)!), greaterThan(3));
      expect(
        ProductIdentity.appVersion,
        '${version.group(1)}+${version.group(2)}',
      );
      expect(
        gradle,
        contains(
          'val publishedApplicationId = "com.eekashaenuga.drivetracker"',
        ),
      );
      expect(gradle, contains('applicationId = publishedApplicationId'));
      expect(gradle, contains('namespace = "com.eekashaenuga.drivetracker"'));
      expect(manifest, contains('android:label="@string/app_name"'));
      expect(
        File('android/app/src/main/res/values/strings.xml').readAsStringSync(),
        contains('<string name="app_name">Vehnora</string>'),
      );
      expect(gradle, contains('val v1_0_0VersionCode = 1'));
      expect(gradle, contains('versionCode = flutter.versionCode'));
      expect(gradle, contains('versionName = flutter.versionName'));
      expect(gradle, contains('flutter.versionCode <= v1_0_0VersionCode'));
      expect(
        manifest,
        contains(r'android:authorities="${applicationId}.attachments"'),
      );
    },
  );

  test('release signing fails closed and has no debug-key fallback', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(
      gradle,
      contains(
        'listOf("storePassword", "keyPassword", "keyAlias", "storeFile")',
      ),
    );
    expect(gradle, contains('requiredSigningKeys.all'));
    expect(
      gradle,
      contains('keystoreProperties.getProperty(it)?.isNotBlank()'),
    );
    expect(
      gradle,
      matches(
        RegExp(
          r'if\s*\(!hasReleaseSigningConfig && requestedReleaseBuild\)\s*\{\s*throw GradleException\(',
        ),
      ),
    );
    expect(
      gradle,
      contains('signingConfig = signingConfigs.getByName("release")'),
    );
    expect(
      gradle,
      isNot(matches(RegExp(r'signingConfigs[^\n]*["\x27]debug["\x27]'))),
    );
    expect(gradle, isNot(contains('debuggable = true')));
    expect(gradle, isNot(contains('isDebuggable = true')));
  });

  test('Android automatic backup and device transfer exclude all app data', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final application = _tag(manifest, 'application');
    expect(_attribute(application, 'android:allowBackup'), 'false');
    expect(
      _attribute(application, 'android:dataExtractionRules'),
      '@xml/data_extraction_rules',
    );
    expect(_attribute(application, 'android:backupAgent'), isNull);
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    const domains = {
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_root',
      'device_file',
      'device_database',
      'device_sharedpref',
    };
    expect(rules, contains('<data-extraction-rules>'));
    expect(rules, isNot(contains('<include')));
    for (final mode in ['cloud-backup', 'device-transfer']) {
      final section = RegExp('<$mode>([\\s\\S]*?)</$mode>')
          .firstMatch(rules)!
          .group(1)!;
      final exclusions = RegExp(r'<exclude\b[^>]*>')
          .allMatches(section)
          .map((m) => m.group(0)!)
          .toList();
      expect(exclusions, hasLength(domains.length), reason: mode);
      expect(
        exclusions.map((e) => _attribute(e, 'domain')).toSet(),
        domains,
        reason: mode,
      );
      for (final exclusion in exclusions) {
        expect(_attribute(exclusion, 'path'), '.', reason: mode);
      }
    }
  });

  test(
    'main release manifest retains only intentional permissions and URI access',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      final permissions = RegExp(r'<uses-permission\b[^>]*>')
          .allMatches(manifest)
          .map((m) => _attribute(m.group(0)!, 'android:name'))
          .toSet();
      expect(permissions, {
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.RECEIVE_BOOT_COMPLETED',
      });
      expect(
        _attribute(_tag(manifest, 'application'), 'android:debuggable'),
        isNot('true'),
      );
      final provider = _tag(manifest, 'provider');
      expect(
        _attribute(provider, 'android:name'),
        'androidx.core.content.FileProvider',
      );
      expect(
        _attribute(provider, 'android:authorities'),
        r'${applicationId}.attachments',
      );
      expect(_attribute(provider, 'android:exported'), 'false');
      expect(_attribute(provider, 'android:grantUriPermissions'), 'true');
      expect(
        manifest,
        contains('android:resource="@xml/attachment_file_paths"'),
      );
      final paths = File(
        'android/app/src/main/res/xml/attachment_file_paths.xml',
      ).readAsStringSync();
      expect(_attribute(_tag(paths, 'files-path'), 'path'), 'drive_tracker/');
      expect(_attribute(_tag(paths, 'cache-path'), 'path'), 'reports/');
      expect(paths, isNot(contains('<root-path')));
      expect(paths, isNot(contains('<external-path')));
      expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
      expect(manifest, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    },
  );
}

String _tag(String xml, String tag) =>
    RegExp('<$tag\\b[^>]*>').firstMatch(xml)!.group(0)!;

String? _attribute(String tag, String name) =>
    RegExp('$name="([^"]*)"').firstMatch(tag)?.group(1);
