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
PY
