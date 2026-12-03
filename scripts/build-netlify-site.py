#!/usr/bin/env python3
"""Build static Netlify site hosting the landing page, sidestore-source.json, app icon, and unsigned IPA(s)."""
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
REPO_URL = "https://github.com/vrpolice/DPT-RP1-Digital-Paper-document-manager"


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


def read_mac_version() -> str:
    pkg = ROOT / "package.json"
    if pkg.is_file():
        try:
            return json.loads(pkg.read_text(encoding="utf-8")).get("version", "1.2.1")
        except Exception:
            pass
    return "1.2.1"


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


def build_index(site_url: str, source_url: str, latest_ios: dict | None, mac_version: str) -> str:
    sidestore_link = f"sidestore://source?url={urllib.parse.quote(source_url, safe='')}"
    altstore_link = f"altstore://source?url={urllib.parse.quote(source_url, safe='')}"
    ios_ver = html.escape(latest_ios.get("version", "0.2.0")) if latest_ios else "0.2.0"
    ios_ipa_url = html.escape(latest_ios.get("downloadURL", f"{REPO_URL}/releases")) if latest_ios else f"{REPO_URL}/releases"
    ios_size = f"{latest_ios.get('size', 0) / (1024 * 1024):.1f} MB" if latest_ios and latest_ios.get("size") else "3.0 MB"
    mac_ver = html.escape(mac_version)
    mac_release_url = f"{REPO_URL}/releases/tag/v{mac_ver}"
    mac_zip_url = f"{REPO_URL}/releases/download/v{mac_ver}/Digital-Paper-Manager-mac-arm64.zip"

    return f"""<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Digital Paper Manager — Sony DPT-RP1 for macOS &amp; iOS</title>
  <meta name="description" content="Open-source local Wi-Fi document manager for Sony DPT-RP1 on macOS and iOS (iPhone & iPad)." />
  <link rel="icon" type="image/png" href="{html.escape(site_url)}/app-icon.png" />
  <style>
    :root {{
      --bg: #f6f8fb;
      --surface: #ffffff;
      --border: #e5e9f0;
      --text: #0f172a;
      --muted: #526075;
      --accent: #2563eb;
      --accent-hover: #1d4ed8;
      --soft: #eef4ff;
      --code-bg: #f1f5f9;
      --shadow: 0 10px 30px rgba(15, 23, 42, 0.06);
    }}
    @media (prefers-color-scheme: dark) {{
      :root {{
        --bg: #0b101b;
        --surface: #131b2c;
        --border: #232f46;
        --text: #f1f5f9;
        --muted: #94a3b8;
        --accent: #3b82f6;
        --accent-hover: #60a5fa;
        --soft: rgba(59, 130, 246, 0.14);
        --code-bg: #0d1422;
        --shadow: 0 12px 32px rgba(0, 0, 0, 0.35);
      }}
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Segoe UI", Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.6;
      -webkit-font-smoothing: antialiased;
    }}
    .wrap {{ max-width: 960px; margin: 0 auto; padding: 24px 20px 64px; }}
    .topbar {{
      display: flex; justify-content: space-between; align-items: center;
      margin-bottom: 32px; gap: 12px;
    }}
    .brand {{
      display: flex; align-items: center; gap: 10px; font-weight: 700; font-size: .98rem;
      text-decoration: none; color: inherit;
    }}
    .brand img {{ width: 28px; height: 28px; border-radius: 7px; }}
    .nav-actions {{ display: flex; align-items: center; gap: 10px; }}
    .pill {{
      border: 1px solid var(--border); background: var(--surface); color: var(--text);
      padding: 6px 12px; border-radius: 999px; font-size: .85rem; font-weight: 500;
      cursor: pointer; text-decoration: none;
    }}
    .pill:hover {{ border-color: var(--accent); color: var(--accent); }}
    .hero {{ text-align: center; padding: 12px 0 36px; }}
    .hero-icon {{
      width: 104px; height: 104px; border-radius: 24px;
      box-shadow: 0 14px 36px rgba(15, 23, 42, 0.22);
    }}
    h1 {{ margin: 18px 0 10px; font-size: clamp(1.8rem, 4vw, 2.4rem); letter-spacing: -0.02em; }}
    .tagline {{
      max-width: 620px; margin: 0 auto 22px; color: var(--muted); font-size: 1.05rem;
    }}
    .badges {{
      display: flex; justify-content: center; flex-wrap: wrap; gap: 8px; margin-bottom: 10px;
    }}
    .badge {{
      background: var(--soft); color: var(--accent); padding: 4px 11px;
      border-radius: 999px; font-size: .8rem; font-weight: 600;
    }}
    .grid {{
      display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
      gap: 20px; margin-top: 12px;
    }}
    .card {{
      background: var(--surface); border: 1px solid var(--border); border-radius: 18px;
      padding: 24px; box-shadow: var(--shadow); display: flex; flex-direction: column;
    }}
    .card-head {{ display: flex; justify-content: space-between; align-items: baseline; gap: 8px; margin-bottom: 6px; }}
    .card h2 {{ margin: 0; font-size: 1.25rem; }}
    .ver {{ font-size: .82rem; font-weight: 600; color: var(--accent); background: var(--soft); padding: 2px 9px; border-radius: 999px; }}
    .card-desc {{ margin: 0 0 16px; color: var(--muted); font-size: .92rem; }}
    .btn-row {{ display: flex; flex-wrap: wrap; gap: 10px; margin-bottom: 14px; }}
    .btn {{
      display: inline-flex; align-items: center; justify-content: center; gap: 6px;
      padding: 10px 16px; border-radius: 10px; font-weight: 600; font-size: .92rem;
      text-decoration: none; border: 1px solid transparent; cursor: pointer;
      background: var(--accent); color: #fff; transition: background .15s;
    }}
    .btn:hover {{ background: var(--accent-hover); }}
    .btn.secondary {{
      background: var(--code-bg); color: var(--text); border-color: var(--border);
    }}
    .btn.secondary:hover {{ border-color: var(--accent); color: var(--accent); }}
    .source-box {{
      display: flex; align-items: center; gap: 8px; background: var(--code-bg);
      border: 1px solid var(--border); border-radius: 10px; padding: 8px 10px; margin-top: 4px;
    }}
    .source-url {{
      flex: 1; font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      font-size: .78rem; word-break: break-all; color: var(--text);
    }}
    .copy-btn {{
      border: 1px solid var(--border); background: var(--surface); color: var(--text);
      padding: 5px 10px; border-radius: 7px; font-size: .78rem; font-weight: 600; cursor: pointer;
      white-space: nowrap;
    }}
    .copy-btn:hover {{ border-color: var(--accent); color: var(--accent); }}
    .note {{ margin: 12px 0 0; font-size: .82rem; color: var(--muted); }}
    .section-title {{ margin: 44px 0 16px; font-size: 1.25rem; text-align: center; }}
    .features {{
      display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 14px;
    }}
    .feat {{
      background: var(--surface); border: 1px solid var(--border); border-radius: 14px; padding: 18px;
    }}
    .feat h3 {{ margin: 0 0 6px; font-size: .98rem; }}
    .feat p {{ margin: 0; font-size: .86rem; color: var(--muted); }}
    .callout {{
      margin-top: 28px; background: var(--surface); border: 1px solid var(--border);
      border-left: 4px solid var(--accent); border-radius: 12px; padding: 16px 18px;
      font-size: .88rem; color: var(--muted);
    }}
    .callout strong {{ color: var(--text); }}
    footer {{
      margin-top: 48px; padding-top: 20px; border-top: 1px solid var(--border);
      text-align: center; font-size: .82rem; color: var(--muted);
    }}
    footer a {{ color: inherit; }}
    [data-lang="en"] {{ display: none; }}
    html.en [data-lang="zh"] {{ display: none; }}
    html.en [data-lang="en"] {{ display: revert; }}
  </style>
</head>
<body>
  <div class="wrap">
    <header class="topbar">
      <a class="brand" href="{html.escape(site_url)}">
        <img src="{html.escape(site_url)}/app-icon.png" alt="Icon" />
        <span>Digital Paper Manager</span>
      </a>
      <div class="nav-actions">
        <a class="pill" href="{REPO_URL}" target="_blank" rel="noopener">GitHub</a>
        <button class="pill" id="langToggle" type="button">English</button>
      </div>
    </header>

    <section class="hero">
      <img class="hero-icon" src="{html.escape(site_url)}/app-icon.png" alt="Digital Paper Manager App Icon" />
      <h1>Digital Paper Manager</h1>
      <p class="tagline" data-lang="zh">面向 Sony DPT-RP1 的开源局域网无线文档管理器，同时支持 macOS 与 iOS（iPhone / iPad），无需官方软件即可无线管理文件夹和收发 PDF。</p>
      <p class="tagline" data-lang="en">Open-source local Wi-Fi document manager for the Sony DPT-RP1 on macOS and iOS (iPhone &amp; iPad). Manage folders and transfer PDFs without Sony's desktop software.</p>
      <div class="badges">
        <span class="badge">Sony DPT-RP1</span>
        <span class="badge" data-lang="zh">纯局域网 · 无追踪</span>
        <span class="badge" data-lang="en">Local Wi-Fi · Privacy-First</span>
        <span class="badge">MIT Open Source</span>
      </div>
    </section>

    <section class="grid">
      <article class="card">
        <div class="card-head">
          <h2>iOS (iPhone &amp; iPad)</h2>
          <span class="ver">v{ios_ver} · {ios_size}</span>
        </div>
        <p class="card-desc" data-lang="zh">原生 SwiftUI 实现，支持内置配对、导入 Mac 凭据、Quick Look 预览，以及从微信/文件等 App 直接选文件夹上传 PDF。需要 iOS 17.0+。</p>
        <p class="card-desc" data-lang="en">Native SwiftUI app with built-in Wi-Fi pairing, Mac credential import, Quick Look preview, and "Open in Digital Paper" with folder selection. Requires iOS 17.0+.</p>
        <div class="btn-row">
          <a class="btn" href="{html.escape(sidestore_link)}" data-lang="zh">添加到 SideStore</a>
          <a class="btn" href="{html.escape(sidestore_link)}" data-lang="en">Add to SideStore</a>
          <a class="btn secondary" href="{html.escape(altstore_link)}" data-lang="zh">添加到 AltStore</a>
          <a class="btn secondary" href="{html.escape(altstore_link)}" data-lang="en">Add to AltStore</a>
          <a class="btn secondary" href="{ios_ipa_url}" data-lang="zh">直接下载 .ipa</a>
          <a class="btn secondary" href="{ios_ipa_url}" data-lang="en">Download .ipa</a>
        </div>
        <div class="source-box">
          <span class="source-url" id="sourceUrl">{html.escape(source_url)}</span>
          <button class="copy-btn" id="copyBtn" type="button" data-zh="复制源地址" data-en="Copy URL">复制源地址</button>
        </div>
        <p class="note" data-lang="zh">由 Netlify CDN 托管未签名 .ipa，直连下载无需经过 GitHub；SideStore 会用你自己的 Apple ID 在本地签名并自动接收更新。</p>
        <p class="note" data-lang="en">Unsigned .ipa hosted on Netlify CDN. SideStore signs it locally with your own Apple ID and delivers future updates automatically.</p>
      </article>

      <article class="card">
        <div class="card-head">
          <h2>macOS (Apple Silicon)</h2>
          <span class="ver">v{mac_ver}</span>
        </div>
        <p class="card-desc" data-lang="zh">内置独立 <code>dptrp1</code> 运行环境，无需额外安装 Python。支持 Finder 一键拖入上传与 macOS 原生 File Promise 一次拖出下载。</p>
        <p class="card-desc" data-lang="en">Self-contained arm64 app with a bundled <code>dptrp1</code> runtime (no Python install needed). Supports Finder drag-in uploads and one-step File Promise drag-out downloads.</p>
        <div class="btn-row">
          <a class="btn" href="{mac_zip_url}" data-lang="zh">下载 macOS ZIP (arm64)</a>
          <a class="btn" href="{mac_zip_url}" data-lang="en">Download macOS ZIP (arm64)</a>
          <a class="btn secondary" href="{mac_release_url}" target="_blank" rel="noopener" data-lang="zh">GitHub Releases</a>
          <a class="btn secondary" href="{mac_release_url}" target="_blank" rel="noopener" data-lang="en">GitHub Releases</a>
        </div>
        <p class="note" data-lang="zh">提示：macOS 发行版采用 ad-hoc 签名、未经 Apple 公证；首次打开请在 Finder 中按住 Control 点击应用并选择「打开」。</p>
        <p class="note" data-lang="en">Note: The macOS build uses ad-hoc signing and is not notarized by Apple. On first launch, Control-click the app in Finder and choose Open.</p>
      </article>
    </section>

    <h2 class="section-title" data-lang="zh">核心特性</h2>
    <h2 class="section-title" data-lang="en">Key Features</h2>
    <section class="features">
      <div class="feat">
        <h3 data-lang="zh">自动发现与配对</h3>
        <h3 data-lang="en">Auto Discovery &amp; Pairing</h3>
        <p data-lang="zh">通过 Bonjour/mDNS 自动发现电子纸并记住新 IP，支持内置 PIN 码配对或直接导入 Mac 凭据。</p>
        <p data-lang="en">Finds your DPT-RP1 via Bonjour/mDNS with manual IP fallback, built-in PIN pairing, and Mac credential import.</p>
      </div>
      <div class="feat">
        <h3 data-lang="zh">完整文件管理</h3>
        <h3 data-lang="en">Full File Management</h3>
        <p data-lang="zh">浏览、新建、重命名、删除文件夹与 PDF 文档，所有删除操作均有二次确认保护。</p>
        <p data-lang="en">Browse, create, rename, and delete folders and PDFs, with confirmation dialogs before every deletion.</p>
      </div>
      <div class="feat">
        <h3 data-lang="zh">跨 App 快速传书</h3>
        <h3 data-lang="en">Fast Cross-App Sharing</h3>
        <p data-lang="zh">macOS 支持 Finder 双向拖拽；iOS 支持在微信或「文件」中直接选定目标文件夹发送 PDF。</p>
        <p data-lang="en">Two-way Finder drag-and-drop on macOS; send PDFs from WeChat or Files to any folder on iOS.</p>
      </div>
      <div class="feat">
        <h3 data-lang="zh">纯本地与隐私安全</h3>
        <h3 data-lang="en">Local-Only &amp; Private</h3>
        <p data-lang="zh">所有通信仅在局域网进行，无统计追踪；iOS 使用 Keychain 与首次连接信任（TOFU）证书固定。</p>
        <p data-lang="en">All traffic stays on your local Wi-Fi with zero analytics. iOS stores keys in Keychain with TOFU TLS pinning.</p>
      </div>
    </section>

    <div class="callout" data-lang="zh">
      <strong>为什么 iOS 版不上架 App Store？</strong> Apple 开发者计划每年需要 <strong>$99（约 700 元/年）</strong> 年费，对于只想免费分享开源小工具的独立开发者来说门槛过高。通过 SideStore / AltStore 开源订阅源，你可以免费安装并自动获取更新。
    </div>
    <div class="callout" data-lang="en">
      <strong>Why isn't the iOS app on the App Store?</strong> Apple charges <strong>$99/year</strong> for the Developer Program even for completely free, open-source community tools with no ads or monetization. Hosting an unsigned IPA via a SideStore / AltStore source keeps it free and automatically updatable.
    </div>

    <footer>
      <p data-lang="zh">独立社区开源项目（MIT 协议）· 与 Sony 无关联或背书 · <a href="{REPO_URL}" target="_blank" rel="noopener">查看源代码</a></p>
      <p data-lang="en">Independent community project (MIT License) · Not affiliated with or endorsed by Sony · <a href="{REPO_URL}" target="_blank" rel="noopener">Source Code</a></p>
    </footer>
  </div>

  <script>
    (function () {{
      var root = document.documentElement;
      var toggle = document.getElementById("langToggle");
      var copyBtn = document.getElementById("copyBtn");
      var sourceUrl = document.getElementById("sourceUrl").textContent.trim();

      function applyLang(isEn) {{
        root.classList.toggle("en", isEn);
        root.lang = isEn ? "en" : "zh-CN";
        toggle.textContent = isEn ? "中文" : "English";
        copyBtn.textContent = isEn ? copyBtn.dataset.en : copyBtn.dataset.zh;
      }}

      var saved = localStorage.getItem("dpt-lang");
      var initialEn = saved ? saved === "en" : !(navigator.language || "").toLowerCase().startsWith("zh");
      applyLang(initialEn);

      toggle.addEventListener("click", function () {{
        var nextEn = !root.classList.contains("en");
        localStorage.setItem("dpt-lang", nextEn ? "en" : "zh");
        applyLang(nextEn);
      }});

      copyBtn.addEventListener("click", function () {{
        var isEn = root.classList.contains("en");
        navigator.clipboard.writeText(sourceUrl).then(function () {{
          copyBtn.textContent = isEn ? "Copied!" : "已复制";
          setTimeout(function () {{
            copyBtn.textContent = isEn ? copyBtn.dataset.en : copyBtn.dataset.zh;
          }}, 1800);
        }});
      }});
    }})();
  </script>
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
    mac_version = read_mac_version()
    (OUT / "index.html").write_text(build_index(site_url, source_url, latest_version, mac_version), encoding="utf-8")
    print(f"Built Netlify site in {OUT} for {site_url} (iOS {latest_version['version'] if latest_version else '-'}, macOS {mac_version})")


if __name__ == "__main__":
    main()
