import plistlib
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit


def pinned_apps(preferences):
    for tile in preferences.get("persistent-apps", []):
        data = tile.get("tile-data", {}).get("file-data", {})
        url = urlsplit(data.get("_CFURLString", ""))
        if url.scheme != "file" or url.netloc not in ("", "localhost"):
            continue
        path = Path(unquote(url.path))
        if path.is_absolute() and path.suffix.lower() == ".app":
            yield path


def activate(slot):
    preferences = plistlib.loads(
        subprocess.check_output(["/usr/bin/defaults", "export", "com.apple.dock", "-"])
    )
    apps = list(pinned_apps(preferences))
    if 1 <= slot <= len(apps) and apps[slot - 1].is_dir():
        subprocess.run(["/usr/bin/open", "-a", str(apps[slot - 1])], check=True)


if __name__ == "__main__":
    activate(int(sys.argv[1]))
