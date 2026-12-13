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
]
for permission in permissions:
    if permission not in content:
        content = content.replace("    <application", permission + "\n    <application", 1)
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

# AndroidX dependencies used by geocoding require compileSdk 34 or newer.
# Keep targetSdk/minSdk unchanged; compileSdk only controls compile-time APIs.
app_gradle = Path("android/app/build.gradle.kts")
if app_gradle.exists():
    gradle_content = app_gradle.read_text()
    gradle_content = gradle_content.replace(
        "compileSdk = flutter.compileSdkVersion",
        "compileSdk = 34",
    )
    app_gradle.write_text(gradle_content)
else:
    raise SystemExit("Generated Android app Gradle file was not found")
PY
