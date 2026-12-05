#!/usr/bin/env bash
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter SDK is required." >&2
  exit 1
fi

if [[ ! -d android ]]; then
  flutter create --platforms=android --org com.aurel --project-name aurel .
fi

python3 - <<'PY'
from pathlib import Path

gradle = Path("android/app/build.gradle.kts")
if gradle.exists():
    content = gradle.read_text()
    content = content.replace("minSdk = flutter.minSdkVersion", "minSdk = 24")
    gradle.write_text(content)

manifest = Path("android/app/src/main/AndroidManifest.xml")
content = manifest.read_text()
permissions = """    <uses-permission android:name="android.permission.READ_MEDIA_AUDIO" />
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
"""
if "android.permission.READ_MEDIA_AUDIO" not in content:
    content = content.replace("<application", permissions + "    <application", 1)

service = """        <service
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
        </receiver>
"""
if "com.ryanheise.audioservice.AudioService" not in content:
    content = content.replace("</application>", service + "    </application>", 1)
manifest.write_text(content)
PY
