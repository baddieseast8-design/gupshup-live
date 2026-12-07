// Run once after `flutter create`:  dart run tool/setup_platforms.dart
// Adds microphone/internet permissions for Android and iOS.
import 'dart:io';

void main() {
  _android();
  _gradle();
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
  if (!s.contains('usesCleartextTraffic')) {
    s = s.replaceFirst('<application', '<application\n        android:usesCleartextTraffic="true"');
  }
  f.writeAsStringSync(s);
  stdout.writeln('Android manifest update ho gaya.');
}

// Some plugins (agora_rtc_engine) still compile against an old Android SDK,
// while their androidx dependencies need SDK 34+. Raise it for every plugin.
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
                compileSdk = 35
            }
        }
    }
}

''';
    kts.writeAsStringSync(block + s);
    stdout.writeln('build.gradle.kts update ho gaya.');
  } else if (groovy.existsSync()) {
    final s = groovy.readAsStringSync();
    if (s.contains(marker)) return;
    const block = '''
$marker
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
    afterEvaluate { p ->
        if (p.plugins.hasPlugin("com.android.library")) {
            p.android { compileSdkVersion 35 }
        }
    }
}

''';
    groovy.writeAsStringSync(block + s);
    stdout.writeln('build.gradle update ho gaya.');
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
