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
    match = re.search(r'<activity\\b[^>]*>', content)
    if not match:
        raise SystemExit("Could not find Android activity opening tag")
    content = content[:match.end()] + intent_filter + content[match.end():]
manifest.write_text(content)
PY
