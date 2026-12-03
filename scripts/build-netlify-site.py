#!/usr/bin/env python3
"""Build static Netlify bundle hosting sidestore-source.json, app icon, and unsigned IPA(s)."""
import hashlib
import html
import json
import os
import shutil
import sys
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "netlify-dist"
RELEASES_OUT = OUT / "releases"
LOCAL_DIST = ROOT / "dist"


def base_url() -> str:
    url = (
        os.environ.get("NETLIFY_SITE_URL")
        or os.environ.get("URL")
        or os.environ.get("DEPLOY_PRIME_URL")
        or ""
    ).strip().rstrip("/")
    if not url:
        print("Warning: URL env var not set; using placeholder https://example.netlify.app", file=sys.stderr)
        url = "https://example.netlify.app"
    return url


def fetch_ipa(download_url: str, filename: str) -> Path:
    dest = RELEASES_OUT / filename
    local_copy = LOCAL_DIST / filename
    if local_copy.is_file():
        print(f"Using local IPA: {local_copy}")
        shutil.copy2(local_copy, dest)
        return dest
    print(f"Downloading IPA: {download_url}")
    req = urllib.request.Request(download_url, headers={"User-Agent": "digital-paper-manager-netlify-build"})
    with urllib.request.urlopen(req, timeout=120) as resp, open(dest, "wb") as f:
        shutil.copyfileobj(resp, f)
    return dest


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def build_index(site_url: str, source_url: str, latest: dict | None) -> str:
    sidestore_link = f"sidestore://source?url={urllib.parse.quote(source_url, safe='')}"
    altstore_link = f"altstore://source?url={urllib.parse.quote(source_url, safe='')}"
    version_html = ""
    if latest:
        ver = html.escape(latest.get("version", ""))
        ipa_url = html.escape(latest.get("downloadURL", ""))
        size_mb = latest.get("size", 0) / (1024 * 1024)
        version_html = (
            f'<p class="meta">Latest iOS release: <strong>v{ver}</strong> ({size_mb:.1f} MB) &middot; '
            f'<a href="{ipa_url}">Direct IPA download</a></p>'
        )
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Digital Paper Manager — SideStore Source</title>
  <style>
    :root {{ color-scheme: light dark; }}
    body {{
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      max-width: 640px; margin: 48px auto; padding: 0 20px; line-height: 1.6;
    }}
    .hero {{ text-align: center; margin-bottom: 28px; }}
    .hero img {{ width: 96px; height: 96px; border-radius: 22px; box-shadow: 0 8px 24px rgba(0,0,0,.15); }}
    h1 {{ margin: 14px 0 6px; font-size: 1.6rem; }}
    .sub {{ opacity: .75; margin: 0 0 18px; }}
    .actions {{ display: flex; gap: 10px; justify-content: center; flex-wrap: wrap; margin: 20px 0; }}
    a.btn {{
      display: inline-block; padding: 11px 18px; border-radius: 10px; text-decoration: none;
      font-weight: 600; background: #2563EB; color: #fff;
    }}
    a.btn.secondary {{ background: rgba(128,128,128,.18); color: inherit; }}
    .box {{
      background: rgba(128,128,128,.12); padding: 12px 14px; border-radius: 10px;
      word-break: break-all; font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: .88rem;
    }}
    .meta {{ text-align: center; font-size: .92rem; opacity: .85; }}
    footer {{ margin-top: 36px; font-size: .82rem; opacity: .65; text-align: center; }}
  </style>
</head>
<body>
  <div class="hero">
    <img src="{html.escape(site_url)}/app-icon.png" alt="Digital Paper Manager icon" />
    <h1>Digital Paper Manager</h1>
    <p class="sub">Wireless document manager for Sony DPT-RP1 (iOS SideStore / AltStore Source)</p>
    <div class="actions">
      <a class="btn" href="{html.escape(sidestore_link)}">Add to SideStore</a>
      <a class="btn secondary" href="{html.escape(altstore_link)}">Add to AltStore</a>
    </div>
    {version_html}
  </div>
  <p><strong>Source URL:</strong></p>
  <div class="box">{html.escape(source_url)}</div>
  <footer>
    Independent community project &middot; Unsigned IPA &middot; Local Wi-Fi only
  </footer>
</body>
</html>
"""


def main() -> None:
    site_url = base_url()
    if OUT.exists():
        shutil.rmtree(OUT)
    RELEASES_OUT.mkdir(parents=True, exist_ok=True)

    icon_src = ROOT / "ios" / "App" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"
    shutil.copy2(icon_src, OUT / "app-icon.png")
    icon_url = f"{site_url}/app-icon.png"

    with open(ROOT / "sidestore-source.json", "r", encoding="utf-8") as f:
        source = json.load(f)

    source["name"] = "Digital Paper Manager (Netlify)"
    source["identifier"] = "com.vrpolice.digital-paper-manager.netlify"
    source["iconURL"] = icon_url
    latest_version = None

    for app in source.get("apps", []):
        app["iconURL"] = icon_url
        versions = app.get("versions", [])
        # Mirror up to 3 most recent versions onto Netlify CDN
        mirrored = []
        for idx, ver in enumerate(versions[:3]):
            orig_url = ver.get("downloadURL", "")
            filename = os.path.basename(urllib.parse.urlparse(orig_url).path) or f"app-{ver.get('version', idx)}.ipa"
            ipa_path = fetch_ipa(orig_url, filename)
            new_url = f"{site_url}/releases/{filename}"
            ver = dict(ver)
            ver["downloadURL"] = new_url
            ver["size"] = ipa_path.stat().st_size
            ver["sha256"] = sha256_file(ipa_path)
            mirrored.append(ver)
        app["versions"] = mirrored
        if mirrored:
            top = mirrored[0]
            app["version"] = top["version"]
            app["versionDate"] = top["date"]
            app["versionDescription"] = top.get("localizedDescription", "")
            app["downloadURL"] = top["downloadURL"]
            app["size"] = top["size"]
            latest_version = top

    with open(OUT / "sidestore-source.json", "w", encoding="utf-8") as f:
        json.dump(source, f, indent=2, ensure_ascii=False)
        f.write("\n")

    source_url = f"{site_url}/sidestore-source.json"
    (OUT / "index.html").write_text(build_index(site_url, source_url, latest_version), encoding="utf-8")
    print(f"Built Netlify site in {OUT} for {site_url}")


if __name__ == "__main__":
    main()
