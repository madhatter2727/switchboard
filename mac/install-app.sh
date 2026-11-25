#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$HOME/Applications/Switchboard.app"   # renamed from "Model Picker" on Oct 21 (same bundle id, so macOS permissions carry over)
LA="$HOME/Library/LaunchAgents/com.tara.modelpicker.proxy.plist"
LABEL=com.tara.modelpicker.proxy
swift build -c release
BIN="$(swift build -c release --show-bin-path)/ModelPicker"
launchctl bootout gui/$(id -u)/$LABEL >/dev/null 2>&1 || true
osascript -e 'tell application id "com.tara.modelpicker" to quit' >/dev/null 2>&1 || true; sleep 1; pkill -f "Applications/(Model Picker|Switchboard).app/Contents/MacOS/" >/dev/null 2>&1 || true
rm -rf "$APP/Contents/Resources/web"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/web"
rm -f "$APP/Contents/MacOS/ModelPicker"; cp "$BIN" "$APP/Contents/MacOS/Switchboard"
rsync -a --exclude "*.bak*" ../web/ "$APP/Contents/Resources/web/"   # Nov 2: never ship backup copies inside the app
# Nov 10: Read aloud helper (Kokoro). Copy the scripts only; never a venv, logs, or pid files.
mkdir -p "$HOME/Models/switchboard-kokoro"
rsync -a --delete --exclude ".venv*" --exclude "__pycache__" --exclude "*.pyc" --exclude "*.log" --exclude "*.pid"   "$(cd .. && pwd)/mac/kokoro-engine/" "$HOME/Models/switchboard-kokoro/"
chmod +x "$HOME/Models/switchboard-kokoro/start.sh" "$HOME/Models/switchboard-kokoro/check-wav.py"
# Nov 13: Big Brain (Gemma 4 26B via TurboFieldfare on 8124). Script only; the runtime and model stay in ~/Projects/turbo-fieldfare.
mkdir -p "$HOME/Models/switchboard-bigbrain"; cp bigbrain-start.sh "$HOME/Models/switchboard-bigbrain/start.sh"; chmod +x "$HOME/Models/switchboard-bigbrain/start.sh"
# Nov 25: Bonsai 2.5 27B (Ternary). Script only; weights stay in ~/Models/prism-ml.
mkdir -p "$HOME/Models/switchboard-bonsai25"; cp bonsai25-start.sh "$HOME/Models/switchboard-bonsai25/start.sh"; chmod +x "$HOME/Models/switchboard-bonsai25/start.sh"
P="$APP/Contents/Info.plist"; cp Resources/Info.plist "$P"
pb(){ /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$P"; }
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"; pb CFBundleIconFile AppIcon   # app icon (source: AppIcon-1024.png)
pb CFBundleExecutable Switchboard; pb CFBundleIdentifier com.tara.modelpicker; pb CFBundlePackageType APPL
pb NSCalendarsFullAccessUsageDescription "Switchboard reads your calendar to answer schedule questions, and adds an event only after you press Approve."
pb NSRemindersFullAccessUsageDescription "Switchboard lists your open reminders when you ask. It never changes them."
pb NSRemindersUsageDescription "Switchboard lists your open reminders when you ask."
pb NSMicrophoneUsageDescription "Switchboard uses the microphone for hold-to-talk. Audio stays on this Mac."
pb NSSpeechRecognitionUsageDescription "Switchboard turns your speech into text on this Mac. Recognition stays on device."
pb NSAppleEventsUsageDescription "Switchboard controls Pages only when you ask it to make a document for you."
pb NSCalendarsUsageDescription "Switchboard reads your calendar only when you ask about your schedule."
codesign --force --deep -s - -r="designated => identifier \"com.tara.modelpicker\"" "$APP"  # stable identity: macOS keeps permissions across updates
# Background helper: keeps the fixed address http://127.0.0.1:7777/v1 alive after login, even with the window closed.
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$LA" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array><string>$APP/Contents/MacOS/Switchboard</string><string>--proxy</string></array>
<key>RunAtLoad</key><true/><key>KeepAlive</key><true/><key>ThrottleInterval</key><integer>20</integer>
<key>StandardErrorPath</key><string>$HOME/Library/Logs/ModelPickerProxy.log</string>
<key>StandardOutPath</key><string>$HOME/Library/Logs/ModelPickerProxy.log</string>
</dict></plist>
PL
launchctl bootstrap gui/$(id -u) "$LA"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" >/dev/null 2>&1 || true; mdimport "$APP" >/dev/null 2>&1 || true  # Spotlight + Launchpad
echo "Installed: $APP  (proxy LaunchAgent: $LA)"
