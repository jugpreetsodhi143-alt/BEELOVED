#!/usr/bin/env bash
set -euo pipefail

flutter create --platforms=android --project-name beeloved --org com.beeloved --no-pub .

python3 - <<'PY'
from pathlib import Path

manifest = Path("android/app/src/main/AndroidManifest.xml")
content = manifest.read_text()
permissions = [
    '    <uses-permission android:name="android.permission.INTERNET" />',
    '    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />',
    '    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />',
    '    <uses-permission android:name="android.permission.WAKE_LOCK" />',
    '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />',
    '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />',
]
for permission in permissions:
    if permission not in content:
        content = content.replace("    <application", permission + "\n    <application", 1)
service_xml = """    <service
        android:name="com.ryanheise.audioservice.AudioService"
        android:foregroundServiceType="mediaPlayback"
        android:exported="true">
        <intent-filter>
            <action android:name="android.media.browse.MediaBrowserService" />
        </intent-filter>
    </service>
    <receiver
        android:name="com.ryanheise.audioservice.MediaButtonReceiver"
        android:exported="true">
        <intent-filter>
            <action android:name="android.intent.action.MEDIA_BUTTON" />
        </intent-filter>
    </receiver>"""
if 'com.ryanheise.audioservice.AudioService' not in content:
    content = content.replace('</application>', service_xml + '\\n    </application>')
manifest.write_text(content)

# Route Supabase email-confirmation links back into the Android app.
content = manifest.read_text()
activity_marker = '        <activity'
intent_filter = '''
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="com.beeloved.beeloved" android:host="login-callback" />
            </intent-filter>'''
if 'android:host="login-callback"' not in content:
    if activity_marker not in content:
        raise SystemExit("Could not find Android MainActivity in generated manifest")
    import re
    match = re.search(r'<activity[^>]*>', content)
    if not match:
        raise SystemExit("Could not find Android activity opening tag")
    content = content[:match.end()] + intent_filter + content[match.end():]
manifest.write_text(content)

# The app and Flutter's Android plugin modules must all compile against
# the same modern Android API level. Setting only the app module leaves
# plugins such as geocoding_android at their default compileSdk 33.
app_gradle = Path("android/app/build.gradle.kts")
if app_gradle.exists():
    gradle_content = app_gradle.read_text()
    gradle_content = gradle_content.replace(
        "compileSdk = flutter.compileSdkVersion",
        "compileSdk = 36",
    )
    app_gradle.write_text(gradle_content)
else:
    raise SystemExit("Generated Android app Gradle file was not found")

root_gradle = Path("android/build.gradle.kts")
if not root_gradle.exists():
    raise SystemExit("Generated Android root Gradle file was not found")

root_content = root_gradle.read_text()
plugin_compile_sdk = """
// Align Flutter Android library plugins with the app's compile SDK.
// Configure when the Android library plugin is applied; do not use
// afterEvaluate, because Flutter may have evaluated a plugin already.
subprojects {
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension> {
            compileSdk = 36
        }
    }
}
"""
if "Align Flutter Android library plugins with the app's compile SDK." not in root_content:
    root_gradle.write_text(root_content.rstrip() + "\n\n" + plugin_compile_sdk)
PY
