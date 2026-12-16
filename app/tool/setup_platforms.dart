// Run once after `flutter create`:  dart run tool/setup_platforms.dart
// Adds microphone/internet permissions for Android and iOS.
import 'dart:io';

void main() {
  _android();
  _gradle();
  _icons();
  _ios();
  stdout.writeln('Platform setup mukammal.');
}

void _android() {
  final f = File('android/app/src/main/AndroidManifest.xml');
  if (!f.existsSync()) {
    stderr.writeln('AndroidManifest nahi mila. Pehle `flutter create --platforms android,ios .` chalayein.');
    return;
  }
  var s = f.readAsStringSync();
  const perms = [
    'android.permission.INTERNET',
    'android.permission.RECORD_AUDIO',
    'android.permission.MODIFY_AUDIO_SETTINGS',
    'android.permission.ACCESS_NETWORK_STATE',
    'android.permission.BLUETOOTH_CONNECT',
    'android.permission.WAKE_LOCK',
  ];
  final missing = perms.where((p) => !s.contains(p)).map((p) => '    <uses-permission android:name="$p"/>').join('\n');
  if (missing.isNotEmpty) {
    s = s.replaceFirstMapped(RegExp(r'<manifest[^>]*>'), (m) => '${m.group(0)}\n$missing');
  }
  // app name under the icon
  s = s.replaceAll(RegExp(r'android:label="[^"]*"'), 'android:label="Pizzu Voice Chat"');
  if (!s.contains('usesCleartextTraffic')) {
    s = s.replaceFirst('<application', '<application\n        android:usesCleartextTraffic="true"');
  }
  f.writeAsStringSync(s);
  stdout.writeln('Android manifest update ho gaya.');
}

// Some plugins (agora_rtc_engine) still compile against an old Android SDK,
// while their androidx dependencies (activity 1.13 via image_picker) need SDK 36.
// Raise it for every plugin and for the app module.
void _gradle() {
  const marker = '// gupshup: plugin compileSdk';
  final kts = File('android/build.gradle.kts');
  final groovy = File('android/build.gradle');
  if (kts.existsSync()) {
    final s = kts.readAsStringSync();
    if (s.contains(marker)) return;
    const block = '''
$marker
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
    afterEvaluate {
        if (plugins.hasPlugin("com.android.library")) {
            extensions.configure<com.android.build.gradle.LibraryExtension>("android") {
                compileSdk = 36
            }
        }
    }
}

''';
    kts.writeAsStringSync(block + s);
    stdout.writeln('build.gradle.kts update ho gaya.');
    _appCompileSdk();
  } else if (groovy.existsSync()) {
    final s = groovy.readAsStringSync();
    if (s.contains(marker)) return;
    const block = '''
$marker
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
    afterEvaluate { p ->
        if (p.plugins.hasPlugin("com.android.library")) {
            p.android { compileSdkVersion 36 }
        }
    }
}

''';
    groovy.writeAsStringSync(block + s);
    stdout.writeln('build.gradle update ho gaya.');
    _appCompileSdk();
  }
}

/// Launcher icon: copies tool/icons/mipmap-*/ic_launcher.png over the default Flutter icon.
void _icons() {
  final src = Directory('tool/icons');
  if (!src.existsSync()) return;
  for (final d in src.listSync().whereType<Directory>()) {
    final name = d.path.split(Platform.pathSeparator).last;
    if (!name.startsWith('mipmap-')) continue;
    final from = File('${d.path}/ic_launcher.png');
    final toDir = Directory('android/app/src/main/res/$name');
    if (!from.existsSync() || !toDir.existsSync()) continue;
    from.copySync('${toDir.path}/ic_launcher.png');
  }
  stdout.writeln('Launcher icon lag gaya.');
}

void _appCompileSdk() {
  for (final f in [File('android/app/build.gradle.kts'), File('android/app/build.gradle')]) {
    if (!f.existsSync()) continue;
    final s = f.readAsStringSync();
    final out = s
        .replaceAll(RegExp(r'compileSdk\s*=\s*flutter\.compileSdkVersion'), 'compileSdk = 36')
        .replaceAll(RegExp(r'compileSdkVersion\s+flutter\.compileSdkVersion'), 'compileSdkVersion 36');
    if (out != s) {
      f.writeAsStringSync(out);
      stdout.writeln('${f.path}: compileSdk 36.');
    }
  }
}

void _ios() {
  final f = File('ios/Runner/Info.plist');
  if (!f.existsSync()) return;
  var s = f.readAsStringSync();
  if (!s.contains('NSMicrophoneUsageDescription')) {
    s = s.replaceFirst('<dict>', '<dict>\n\t<key>NSMicrophoneUsageDescription</key>\n\t<string>Voice room mein bolne ke liye mic chahiye</string>');
  }
  if (!s.contains('NSAppTransportSecurity')) {
    // Allows http:// during development. Remove once the server uses https.
    s = s.replaceFirst('<dict>', '<dict>\n\t<key>NSAppTransportSecurity</key>\n\t<dict>\n\t\t<key>NSAllowsArbitraryLoads</key>\n\t\t<true/>\n\t</dict>');
  }
  f.writeAsStringSync(s);
  stdout.writeln('iOS Info.plist update ho gaya.');
}
