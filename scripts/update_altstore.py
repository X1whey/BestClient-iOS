import json
import os
import plistlib
import subprocess
import datetime
import sys

def version_key(v):
    parts = []
    for p in str(v).split("."):
        digits = "".join(ch for ch in p if ch.isdigit())
        parts.append(int(digits) if digits else 0)
    while len(parts) < 3:
        parts.append(0)
    return tuple(parts[:3])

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
path = "apps.json"
with open(path) as f:
    data = json.load(f)
app0 = data["apps"][0]
prev_url = ""
prev_version = ""
if app0.get("versions"):
    prev_url = app0["versions"][0].get("downloadURL", "")
    prev_version = app0["versions"][0].get("version", "")
# The IPA link must point at the IPA that was just uploaded, never at a stale URL
url = os.environ.get("IPA_DOWNLOAD_URL") or os.environ.get("DROPBOX_IPA_URL") or prev_url
if not url:
    sys.exit("No download URL for the new IPA: set IPA_DOWNLOAD_URL (GitHub release) or DROPBOX_IPA_URL")
if prev_version and version_key(version) < version_key(prev_version):
    sys.exit(f"Refusing to publish version {version}, it is lower than the current {prev_version}")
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
print("Updated apps.json", version, build, size, url)
