#!/usr/bin/env bash
# Publish the signed Ad Hoc IPA straight onto GitHub Pages, DayAtlas style.
# Writes versioned IPA + manifest files so Safari does not reuse a cached 404.
set -euo pipefail

IPA="${1:-}"
if [ -z "$IPA" ]; then
  IPA=$(ls build/ios/ipa/*.ipa | head -1)
fi
test -f "$IPA"
echo "IPA=$IPA ($(wc -c < "$IPA") bytes)"

ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT"

read_plist_field() {
  python3 - "$IPA" "$1" <<'PY'
import plistlib, sys, zipfile
ipa, field = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(ipa) as z:
    name = next(
        x for x in z.namelist()
        if x.endswith(".app/Info.plist") and (x.startswith("Payload/") or "/Payload/" in x)
    )
    info = plistlib.loads(z.read(name))
print(info.get(field) or "")
PY
}

VERSION=$(read_plist_field CFBundleShortVersionString)
BUILD=$(read_plist_field CFBundleVersion)
VERSION=${VERSION:-0.0.0}
BUILD=${BUILD:-1}
SAFE_VERSION=$(printf '%s' "$VERSION" | tr -c 'A-Za-z0-9._-' '-')
SAFE_BUILD=$(printf '%s' "$BUILD" | tr -c 'A-Za-z0-9._-' '-')
STEM="MediaAtlas-${SAFE_VERSION}-${SAFE_BUILD}"
PAGE="install-${SAFE_VERSION}-${SAFE_BUILD}.html"
IPA_NAME="${STEM}.ipa"
MANIFEST_NAME="manifest-${SAFE_VERSION}-${SAFE_BUILD}.plist"
CACHE_BUST="${SAFE_VERSION}-${SAFE_BUILD}"
IPA_URL="https://alid67-git.github.io/MedyaAtlas/adhoc/${IPA_NAME}?v=${CACHE_BUST}"
MANIFEST_URL="https://alid67-git.github.io/MedyaAtlas/adhoc/${MANIFEST_NAME}?v=${CACHE_BUST}"
INSTALL_PAGE="https://alid67-git.github.io/MedyaAtlas/${PAGE}"
STABLE_PAGE="https://alid67-git.github.io/MedyaAtlas/install-adhoc.html"

OUT=$(mktemp -d)
cp "$IPA" "$OUT/MediaAtlas.ipa"
cp "$IPA" "$OUT/$IPA_NAME"
export OUT VERSION BUILD IPA_URL MANIFEST_URL PAGE IPA_NAME MANIFEST_NAME INSTALL_PAGE

python3 <<'PY'
import os, pathlib, urllib.parse

out = pathlib.Path(os.environ["OUT"])
version = os.environ["VERSION"]
build = os.environ["BUILD"]
ipa_url = os.environ["IPA_URL"]
manifest_url = os.environ["MANIFEST_URL"]
page_name = os.environ["PAGE"]
manifest_name = os.environ["MANIFEST_NAME"]
install_page = os.environ["INSTALL_PAGE"]

def manifest_body(url: str) -> str:
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
        '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
        '<plist version="1.0">\n'
        "<dict>\n"
        "  <key>items</key>\n"
        "  <array>\n"
        "    <dict>\n"
        "      <key>assets</key>\n"
        "      <array>\n"
        "        <dict>\n"
        "          <key>kind</key>\n"
        "          <string>software-package</string>\n"
        "          <key>url</key>\n"
        f"          <string>{url}</string>\n"
        "        </dict>\n"
        "      </array>\n"
        "      <key>metadata</key>\n"
        "      <dict>\n"
        "        <key>bundle-identifier</key>\n"
        "        <string>com.medyaatlas.medyaatlasMobil</string>\n"
        "        <key>bundle-version</key>\n"
        f"        <string>{version}</string>\n"
        "        <key>kind</key>\n"
        "        <string>software</string>\n"
        "        <key>title</key>\n"
        f"        <string>MediaAtlas {version}</string>\n"
        "      </dict>\n"
        "    </dict>\n"
        "  </array>\n"
        "</dict>\n"
        "</plist>\n"
    )

out.joinpath(manifest_name).write_text(manifest_body(ipa_url), encoding="utf-8")
out.joinpath("manifest.plist").write_text(
    manifest_body("https://alid67-git.github.io/MedyaAtlas/adhoc/MediaAtlas.ipa?v=" + version + "-" + build),
    encoding="utf-8",
)

itms = "itms-services://?action=download-manifest&url=" + urllib.parse.quote(manifest_url, safe="")
href = itms.replace("&", "&amp;")
html = f"""<!DOCTYPE html>
<html lang="tr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate" />
  <meta http-equiv="Pragma" content="no-cache" />
  <title>MediaAtlas {version} — Ad Hoc</title>
  <style>
    :root {{
      --bg: #10243a;
      --fg: #f4f7fb;
      --accent: #2f6fad;
      --muted: #b7c6d6;
      --warn: #f0c674;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      min-height: 100vh;
      font-family: "Segoe UI", system-ui, sans-serif;
      color: var(--fg);
      background:
        radial-gradient(1200px 600px at 20% -10%, #2f6fad55, transparent 60%),
        radial-gradient(900px 500px at 100% 0%, #16324f66, transparent 55%),
        var(--bg);
      display: grid;
      place-items: center;
      padding: 2rem 1.25rem;
    }}
    main {{ width: min(28rem, 100%); text-align: center; }}
    h1 {{
      font-size: clamp(2rem, 8vw, 2.75rem);
      letter-spacing: -0.03em;
      margin: 0 0 0.35rem;
    }}
    .ver {{
      color: var(--warn);
      font-weight: 700;
      margin: 0 0 1rem;
    }}
    p {{ color: var(--muted); line-height: 1.45; margin: 0 0 1rem; }}
    ol {{
      text-align: left;
      color: var(--muted);
      line-height: 1.5;
      margin: 0 0 1.5rem;
      padding-left: 1.25rem;
    }}
    a.install {{
      display: inline-block;
      background: var(--accent);
      color: var(--fg);
      text-decoration: none;
      font-weight: 650;
      padding: 0.95rem 1.4rem;
      border-radius: 0.85rem;
    }}
    small {{
      display: block;
      margin-top: 1.25rem;
      color: var(--muted);
      font-size: 0.85rem;
      line-height: 1.4;
    }}
  </style>
</head>
<body>
  <main>
    <h1>MediaAtlas</h1>
    <p class="ver">Sürüm {version} ({build}) · Ad Hoc</p>
    <ol>
      <li>Önce eski MediaAtlas’ı <strong>sil</strong> (uzun bas → Uygulamayı Sil).</li>
      <li>Yalnızca <strong>Safari</strong> ile aç (Chrome OTA kuramaz).</li>
      <li>Aşağıya bas → <strong>Yükle</strong> → ana ekranda bitsin.</li>
      <li>Gerekirse: Ayarlar → Genel → VPN ve Cihaz Yönetimi → geliştiriciye güven.</li>
    </ol>
    <a class="install" href="{href}">{version}’ü Yükle</a>
    <small>
      Bu kurulum yalnızca kayıtlı iPhone’a gider (DayAtlas Ad Hoc ile aynı yol).<br />
      Yükle, IPA’yı doğrudan GitHub Pages’ten kurar.
    </small>
  </main>
</body>
</html>
"""
out.joinpath(page_name).write_text(html, encoding="utf-8")
# Query cache-bust so Safari does not keep an old install-adhoc.html
# that still redirects to a previous versioned page.
target = f"{page_name}?v={version}-{build}"
redirect = f"""<!DOCTYPE html>
<html lang="tr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate" />
  <meta http-equiv="Pragma" content="no-cache" />
  <meta http-equiv="Expires" content="0" />
  <meta http-equiv="refresh" content="0; url={target}" />
  <title>MediaAtlas — Ad Hoc → {version}</title>
  <script>location.replace("{target}");</script>
</head>
<body>
  <p><a href="{target}">MediaAtlas {version} kurulumuna git</a></p>
</body>
</html>
"""
out.joinpath("install-adhoc.html").write_text(redirect, encoding="utf-8")
pathlib.Path("/tmp/MEDIAATLAS_ITMS_URL.txt").write_text(itms + "\n", encoding="utf-8")
print("ITMS:", itms)
print("INSTALL PAGE:", install_page)
print("VERSION", version, build)
print("MANIFEST", manifest_name)
PY

upload_for_pages() {
  local sha bytes url
  sha=$(shasum -a 256 "$OUT/MediaAtlas.ipa" | awk '{print $1}')
  bytes=$(wc -c < "$OUT/MediaAtlas.ipa" | tr -d ' ')
  echo "Uploading Ad Hoc IPA ${VERSION} (${BUILD}) before GitHub Pages publish."
  cp "$OUT/MediaAtlas.ipa" "$OUT/MediaAtlas.bin"
  curl -fsS -m 180 -F "files[]=@${OUT}/MediaAtlas.bin" \
    https://pomf.lain.la/upload.php > /tmp/pomf-ipa.json
  url=$(python3 - <<'PY'
import json
data = json.load(open("/tmp/pomf-ipa.json"))
files = data.get("files") or []
if not data.get("success") or not files or not files[0].get("url"):
    raise SystemExit("IPA upload did not return a download URL")
print(files[0]["url"])
PY
)
  case "$url" in
    https://pomf2.lain.la/*|https://pomf.lain.la/*) ;;
    *)
      echo "Unexpected IPA download host: $url"
      exit 1
      ;;
  esac
  python3 - "$url" "$sha" "$bytes" "$VERSION" "$BUILD" <<'PY'
import json, sys
url, sha, size, version, build = sys.argv[1:]
json.dump({
    "name": "mediaatlas-adhoc-latest",
    "data": {
        "url": url,
        "sha256": sha,
        "bytes": int(size),
        "version": version,
        "build": build,
    },
}, open("/tmp/adhoc-pointer.json", "w"))
PY
  curl -fsS -m 60 -A 'curl/8' -X PUT -H 'Content-Type: application/json' \
    --data-binary @/tmp/adhoc-pointer.json \
    'https://api.restful-api.dev/objects/ff808181a2289a8e01a2648270e71537'
  echo
  printf '{"sha256":"%s","bytes":%s,"version":"%s","build":"%s","url":"%s"}\n' \
    "$sha" "$bytes" "$VERSION" "$BUILD" "$url" > "$OUT/adhoc-meta.json"
  echo "Uploaded Ad Hoc IPA ${VERSION} (${BUILD}) for GitHub Pages publish."
  echo "INSTALL PAGE: ${STABLE_PAGE}"
  echo "Pages publish follows automatically after this upload."
}

# Upload before any git fetch or push. Those steps can stall without a write token,
# and the IPA would never reach the Pages publisher.
if [ "${ADHOC_PUBLISH_IN_PLACE:-}" != "1" ] && [ "${ADHOC_PUBLISH_DRY_RUN:-}" != "1" ]; then
  upload_for_pages
fi

find_token() {
  local candidate
  for candidate in \
    "${GH_PAT:-}" \
    "${GITHUB_TOKEN:-}" \
    "${GH_TOKEN:-}" \
    "${GITHUB_PAT:-}" \
    "${CM_GITHUB_ACCESS_TOKEN:-}" \
    "${GITHUB_ACCESS_TOKEN:-}"; do
    if [ -n "$candidate" ]; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  local remote
  remote=$(git remote get-url origin 2>/dev/null || true)
  if [[ "$remote" =~ x-access-token:([^@]+)@ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$remote" =~ ://[^:/]+:([^@]+)@github\.com ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

TOKEN=""
if TOKEN=$(find_token); then
  export GITHUB_TOKEN="$TOKEN"
  export GH_TOKEN="$TOKEN"
  echo "GitHub write token found; publishing release and Pages files."
else
  echo "No GH_PAT in the environment; trying the checkout credentials, then GitHub Pages publish."
fi

if [ "${ADHOC_SKIP_RELEASE:-}" != "1" ] && [ -n "${GITHUB_TOKEN:-}" ] && command -v gh >/dev/null 2>&1; then
  TAG=ios-adhoc-latest
  if gh release view "$TAG" --repo alid67-git/MedyaAtlas >/dev/null 2>&1; then
    gh release delete "$TAG" --repo alid67-git/MedyaAtlas --yes --cleanup-tag || true
  fi
  gh release create "$TAG" \
    --repo alid67-git/MedyaAtlas \
    --title "MediaAtlas iOS Ad Hoc (latest)" \
    --notes "Ad Hoc IPA. iPhone Safari: ${STABLE_PAGE}" \
    "$OUT/MediaAtlas.ipa" \
    "$OUT/manifest.plist" \
    "$OUT/$IPA_NAME" \
    "$OUT/$MANIFEST_NAME" || echo "Release publish skipped"
fi

stage_pages_files() {
  mkdir -p adhoc
  cp "$OUT/MediaAtlas.ipa" adhoc/MediaAtlas.ipa
  cp "$OUT/manifest.plist" adhoc/manifest.plist
  cp "$OUT/$IPA_NAME" "adhoc/$IPA_NAME"
  cp "$OUT/$MANIFEST_NAME" "adhoc/$MANIFEST_NAME"
  cp "$OUT/$PAGE" "$PAGE"
  cp "$OUT/install-adhoc.html" install-adhoc.html
  git add adhoc/MediaAtlas.ipa adhoc/manifest.plist "adhoc/$IPA_NAME" "adhoc/$MANIFEST_NAME" "$PAGE" install-adhoc.html
}

git config user.email "codemagic-bot@medyaatlas.app"
git config user.name "Codemagic Ad Hoc"

if [ "${ADHOC_PUBLISH_IN_PLACE:-}" = "1" ]; then
  stage_pages_files
else
  export GIT_TERMINAL_PROMPT=0
  if ! python3 - <<'PY'
import os, subprocess
env = os.environ.copy()
env["GIT_TERMINAL_PROMPT"] = "0"
try:
    subprocess.check_call(["git", "fetch", "origin", "main"], env=env, timeout=45)
except Exception as exc:
    print(f"git fetch did not finish: {exc}")
    raise SystemExit(2)
PY
  then
    echo "Git fetch did not finish; the uploaded IPA will be published by GitHub Actions."
    SKIP_GIT_PUBLISH=1
  else
    git checkout -B adhoc-pages-publish origin/main
    stage_pages_files
  fi
fi

if [ "${SKIP_GIT_PUBLISH:-}" != "1" ]; then
  if git diff --cached --quiet; then
    echo "No Pages asset changes to commit"
  else
    git commit -m "chore(ios): publish Ad Hoc ${VERSION} (${BUILD}) to GitHub Pages [skip ci]"
  fi
fi

push_pages() {
  export GIT_TERMINAL_PROMPT=0
  python3 - "$TOKEN" <<'PY'
import os, subprocess, sys
token = sys.argv[1]
env = os.environ.copy()
env["GIT_TERMINAL_PROMPT"] = "0"
if token:
    cmd = [
        "git", "push",
        f"https://x-access-token:{token}@github.com/alid67-git/MedyaAtlas.git",
        "HEAD:main",
    ]
else:
    cmd = ["git", "push", "origin", "HEAD:main"]
try:
    subprocess.check_call(cmd, env=env, timeout=45)
except subprocess.TimeoutExpired:
    print("GitHub Pages push timed out.")
    raise SystemExit(1)
except subprocess.CalledProcessError as exc:
    raise SystemExit(exc.returncode or 1)
PY
}

if [ "${ADHOC_PUBLISH_DRY_RUN:-}" = "1" ]; then
  echo "Dry run: staged Pages files, skipped push."
  git diff --cached --stat || true
  git show --stat --oneline HEAD || true
elif [ "${SKIP_GIT_PUBLISH:-}" = "1" ]; then
  echo "Skipped GitHub Pages push after the IPA upload."
else
  if ! push_pages; then
    if [ "${ADHOC_PUBLISH_IN_PLACE:-}" = "1" ]; then
      echo "ERROR: Ad Hoc IPA could not be pushed to GitHub Pages."
      exit 1
    fi
    echo "GitHub Pages push did not finish; the uploaded IPA will be published by GitHub Actions."
  fi
fi

echo "=========================================="
echo "INSTALL PAGE: ${INSTALL_PAGE}"
echo "STABLE PAGE: ${STABLE_PAGE}"
cat /tmp/MEDIAATLAS_ITMS_URL.txt
echo "=========================================="
{
  echo "MediaAtlas Ad Hoc OTA"
  echo "Version: ${VERSION} (${BUILD})"
  echo "Safari: ${INSTALL_PAGE}"
  echo "Stable: ${STABLE_PAGE}"
} > /tmp/MEDIAATLAS_ADHOC_INSTALL.txt
