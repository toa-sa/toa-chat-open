#!/bin/zsh
set -euo pipefail

TOOL_DIR_NAME="$(printf 'b3BlbmNvZGU=' | base64 -D)"
APP_SUPPORT="$HOME/Library/Application Support/ai.${TOOL_DIR_NAME}.desktop"
CLI=""
if [ -d "$APP_SUPPORT/cli" ]; then
    CLI="$(find "$APP_SUPPORT/cli" -type f -name "${TOOL_DIR_NAME}-cli" 2>/dev/null | sort | tail -1)"
fi
if [ -z "$CLI" ] && command -v "$TOOL_DIR_NAME" >/dev/null 2>&1; then
    CLI="$(command -v "$TOOL_DIR_NAME")"
fi
if [ -z "$CLI" ]; then
    echo "لم يتم العثور على خدمة الوكيل على الماك. ثبّت تطبيق سطح المكتب أولًا."
    exit 1
fi

echo "جارٍ تشغيل خدمة الوكيل..."
"$CLI" service start >/dev/null 2>&1 || true
if ! "$CLI" service status >/dev/null 2>&1; then
    echo "تعذّر تشغيل خدمة الوكيل. افتح تطبيق سطح المكتب ثم أعد المحاولة."
    exit 1
fi

echo "جارٍ تفعيل OpenTunnel..."
"$CLI" pair --remote --yes >/dev/null 2>&1 || true

python3 - "$TOOL_DIR_NAME" <<'PY'
import base64, json, os, sys, urllib.request
app_name = sys.argv[1]
service_file = os.path.expanduser(f"~/.config/{app_name}/service.json")
if not os.path.exists(service_file):
    print("لم يتم العثور على إعدادات الخدمة.")
    raise SystemExit(1)
config = json.load(open(service_file, encoding="utf-8"))
password = config.get("password", "")
auth = base64.b64encode(f"{app_name}:{password}".encode()).decode()
request = urllib.request.Request("http://127.0.0.1:49374/api/info", headers={"Authorization": f"Basic {auth}"})
with urllib.request.urlopen(request, timeout=20) as response:
    info = json.loads(response.read().decode())
urls = info.get("urls") or []
remote = next((u for u in urls if isinstance(u, str) and u.startswith("https://")), None)
print("")
print("جاهز ✅")
print("عنوان الخدمة (HTTPS):")
print(remote or "لم يظهر رابط OpenTunnel بعد. أعد تشغيل الخدمة ثم شغّل السكربت مرة ثانية.")
print("كلمة السر:")
print(password)
print("")
print("انسخ هاتين القيمتين إلى التطبيق: الإعدادات ← جهازي، ولا تشاركهما مع أحد.")
PY
