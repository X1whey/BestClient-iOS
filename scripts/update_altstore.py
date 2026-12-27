import json
import os
import plistlib
import subprocess
import datetime

ipa = "artifacts/BestClient.ipa"
app = "Payload/BestClient.app"
with open(os.path.join(app, "Info.plist"), "rb") as f:
    info = plistlib.load(f)
version = str(info.get("CFBundleShortVersionString", "1.0"))
build = str(info.get("CFBundleVersion", version))
size = os.path.getsize(ipa)
date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d")
try:
    note = subprocess.check_output(["git", "log", "-1", "--pretty=%s"], text=True).strip()
except Exception:
    note = "Build"
if not note:
    note = "Build"
prev_url = ""
if app0.get("versions"):
    prev_url = app0["versions"][0].get("downloadURL", "")
url = os.environ.get("DROPBOX_IPA_URL", prev_url)
path = "apps.json"
with open(path) as f:
    data = json.load(f)
app0 = data["apps"][0]
ver = {
    "version": version,
    "buildVersion": build,
    "date": date,
    "downloadURL": url,
    "size": size,
    "localizedDescription": note,
}
app0["versions"] = [ver] + [v for v in app0.get("versions", []) if v.get("buildVersion") != build][:4]
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
print("Updated apps.json", version, build, size)
