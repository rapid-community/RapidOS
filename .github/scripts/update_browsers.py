import argparse
from collections.abc import Callable, Iterator, Mapping, Sequence
from datetime import datetime, timezone
import html
import http.client
import json
import os
from pathlib import Path
import re
import sys
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET

type JsonDict = dict[str, object]
type ReleaseItem = tuple[str, tuple[tuple[str, str], ...]]

UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36"
MANIFEST_PATH = Path(__file__).resolve().parents[2] / "browsers.json"
TIMEOUT = 20

PE_MAGIC = b"MZ"
MSI_MAGIC = b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"
ATOM_NS = {"a": "http://www.w3.org/2005/Atom"}
NETWORK_ERRORS = (urllib.error.URLError, http.client.HTTPException, OSError, ValueError)

RE_DIGITS = re.compile(r"\d+")
RE_ASSET_LINK = re.compile(r'href="([^"]+/releases/download/[^"]+)"')
RE_VIVALDI_X64 = re.compile(r"https://downloads\.vivaldi\.com/stable/Vivaldi\.([0-9.]+)\.x64\.exe")
RE_VIVALDI_ARM = re.compile(r"https://downloads\.vivaldi\.com/stable/Vivaldi\.([0-9.]+)\.arm64\.exe")

STATIC_BROWSERS: dict[str, dict[str, str]] = {
    "brave": {
        "x64": "https://laptop-updates.brave.com/latest/winx64",
        "arm64": "https://laptop-updates.brave.com/latest/winarm64",
    },
    "chrome": {
        "x64": "https://dl.google.com/dl/chrome/install/googlechromestandaloneenterprise64.msi",
        "arm64": "https://dl.google.com/dl/chrome/install/googlechromestandaloneenterprise_Arm64.msi",
    },
    "firefox": {
        "x64": "https://download.mozilla.org/?product=firefox-latest-ssl&os=win64",
        "arm64": "https://download.mozilla.org/?product=firefox-latest-ssl&os=win64-aarch64",
    },
}


def version_key(tag: str) -> tuple[int, ...]:
    nums = [int(part) for part in RE_DIGITS.findall(tag)]
    return tuple(nums) if nums else (0,)


def fetch_text(url: str, *, token: str = "", github_api: bool = False) -> str:
    headers = {"User-Agent": UA}
    if github_api:
        headers["Accept"] = "application/vnd.github+json"
        if token:
            headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
        return resp.read().decode("utf-8", "replace")


def verify_url(url: str) -> bool:
    magic = MSI_MAGIC if url.split("?", 1)[0].lower().endswith(".msi") else PE_MAGIC
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Range": "bytes=0-15"})
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            ctype = (resp.headers.get("Content-Type") or "").lower()
            return "text/html" not in ctype and resp.read(16).startswith(magic)
    except NETWORK_ERRORS:
        return False


def github_atom_releases(repo: str) -> Iterator[list[ReleaseItem]]:
    try:
        root = ET.fromstring(fetch_text(f"https://github.com/{repo}/releases.atom"))
    except (*NETWORK_ERRORS, ET.ParseError) as err:
        print(f"github/{repo}: Atom feed failed ({err})", file=sys.stderr)
        return

    tags = sorted(
        {
            tag
            for entry in root.findall("a:entry", ATOM_NS)
            if (link := entry.find("a:link", ATOM_NS)) is not None
            and (tag := link.attrib.get("href", "").rsplit("/", 1)[-1])
        },
        key=version_key,
        reverse=True,
    )
    for tag in tags:
        try:
            body = fetch_text(f"https://github.com/{repo}/releases/expanded_assets/{tag}")
        except NETWORK_ERRORS:
            continue
        assets = tuple(
            (url.split("?", 1)[0].rsplit("/", 1)[-1], url)
            for raw in RE_ASSET_LINK.findall(body)
            if (clean := html.unescape(raw))
            and (url := f"https://github.com{clean}" if clean.startswith("/") else clean)
        )
        if assets:
            yield [(tag, assets)]


def github_release_pages(repo: str, *, token: str = "") -> Iterator[list[ReleaseItem]]:
    for page in range(1, 6):
        try:
            payload = json.loads(
                fetch_text(
                    f"https://api.github.com/repos/{repo}/releases?per_page=20&page={page}",
                    token=token,
                    github_api=True,
                )
            )
            if not payload:
                return
            items = [
                (rel["tag_name"], tuple((a["name"], a["browser_download_url"]) for a in rel["assets"]))
                for rel in payload
                if not rel.get("draft") and not rel.get("prerelease") and rel.get("assets")
            ]
        except (*NETWORK_ERRORS, json.JSONDecodeError, KeyError, TypeError) as err:
            if page == 1:
                print(f"github/{repo}: API failed ({err}), falling back to Atom feed", file=sys.stderr)
                yield from github_atom_releases(repo)
            else:
                print(f"github/{repo}: stopped on page {page} ({err})", file=sys.stderr)
            return

        if items:
            yield items
        if len(payload) < 20:
            return


def _match_release(
    repo: str,
    matchers: Mapping[str, Callable[[str], bool]],
    optional: Mapping[str, Callable[[str], bool]] | None,
    *,
    token: str,
) -> dict[str, str] | None:
    for page_items in github_release_pages(repo, token=token):
        for tag, assets in sorted(page_items, key=lambda item: version_key(item[0]), reverse=True):
            matched = {k: u for k, pred in matchers.items() if (u := next((url for n, url in assets if pred(n)), None))}
            if len(matched) != len(matchers) or not all(verify_url(u) for u in matched.values()):
                continue
            if optional:
                for k, pred in optional.items():
                    if (u := next((url for n, url in assets if pred(n)), None)) and verify_url(u):
                        matched[k] = u
            return {"version": tag, **matched}
    return None


def resolve_github_browser(
    repos: str | Sequence[str],
    matchers: Mapping[str, Callable[[str], bool]],
    *,
    optional: Mapping[str, Callable[[str], bool]] | None = None,
    token: str = "",
) -> dict[str, str] | None:
    repo_list = (repos,) if isinstance(repos, str) else tuple(repos)
    candidates = [
        found
        for repo in repo_list
        if (found := _match_release(repo, matchers, optional, token=token)) is not None
    ]
    return max(candidates, key=lambda entry: version_key(entry["version"])) if candidates else None


def simd_exe(simd: str, *, require_win64: bool = False) -> Callable[[str], bool]:
    pattern = re.compile(rf"(?:^|[-_.]){re.escape(simd)}(?:[-_.]|$)", re.IGNORECASE)
    return lambda name: (
        name.lower().endswith(".exe")
        and "installer" in name.lower()
        and (not require_win64 or "win64" in name.lower())
        and pattern.search(name) is not None
    )


def fetch_vivaldi() -> dict[str, str] | None:
    try:
        body = fetch_text("https://vivaldi.com/download/")
    except NETWORK_ERRORS as err:
        print(f"vivaldi: page fetch failed ({err})", file=sys.stderr)
        return None

    x64 = {ver: f"https://downloads.vivaldi.com/stable/Vivaldi.{ver}.x64.exe" for ver in RE_VIVALDI_X64.findall(body)}
    arm = {ver: f"https://downloads.vivaldi.com/stable/Vivaldi.{ver}.arm64.exe" for ver in RE_VIVALDI_ARM.findall(body)}
    for ver in sorted(x64.keys() & arm.keys(), key=version_key, reverse=True):
        if verify_url(x64[ver]) and verify_url(arm[ver]):
            return {"version": ver, "x64": x64[ver], "arm64": arm[ver]}
    return None


def fetch_edge() -> dict[str, str] | None:
    try:
        data = json.loads(fetch_text("https://edgeupdates.microsoft.com/api/products"))
        stable = next(p for p in data if p.get("Product") == "Stable")
        by_arch: dict[str, dict[str, str]] = {"x64": {}, "arm64": {}}
        for rel in stable["Releases"]:
            arch, ver = rel.get("Architecture"), rel.get("ProductVersion")
            if rel.get("Platform") != "Windows" or arch not in by_arch or not ver:
                continue
            loc = next(
                (a["Location"] for a in rel.get("Artifacts", ()) if a.get("Location", "").split("?", 1)[0].lower().endswith(".msi")),
                None,
            )
            if loc:
                by_arch[arch].setdefault(ver, loc)
    except (*NETWORK_ERRORS, json.JSONDecodeError, KeyError, TypeError, StopIteration) as err:
        print(f"edge: API fetch failed ({err})", file=sys.stderr)
        return None

    for ver in sorted(by_arch["x64"].keys() & by_arch["arm64"].keys(), key=version_key, reverse=True):
        if verify_url(by_arch["x64"][ver]) and verify_url(by_arch["arm64"][ver]):
            return {"version": ver, "x64": by_arch["x64"][ver], "arm64": by_arch["arm64"][ver]}
    return None


def refresh_manifest(current: JsonDict, *, token: str = "") -> tuple[JsonDict, int, list[str]]:
    updated = dict(current)
    dynamic: dict[str, dict[str, str] | None] = {
        "helium": resolve_github_browser(
            "imputnet/helium-windows",
            {"x64": lambda n: n.endswith("_x64-installer.exe"), "arm64": lambda n: n.endswith("_arm64-installer.exe")},
            token=token,
        ),
        "thorium": resolve_github_browser(
            ("Alex313031/Thorium-Win", "gz83/thorium"),
            {s: simd_exe(s) for s in ("avx2", "avx", "sse4", "sse3")},
            optional={"arm64": simd_exe("arm64")},
            token=token,
        ),
        "mercury": resolve_github_browser(
            "Alex313031/Mercury",
            {s: simd_exe(s, require_win64=True) for s in ("avx2", "avx", "sse4", "sse3")},
            token=token,
        ),
        "vivaldi": fetch_vivaldi(),
        "edge": fetch_edge(),
    }

    report: list[str] = []
    changes = 0

    for name, entry in dynamic.items():
        prev = current.get(name)
        prev_dict = prev if isinstance(prev, dict) else {}
        prev_ver = prev_dict.get("version")
        if entry is None:
            report.append(f"{name}: failed, kept {prev_ver}" if prev_ver else f"{name}: failed")
            continue
        ver = entry["version"]
        if entry == prev_dict:
            report.append(f"{name}: {ver} (up to date)")
            continue
        updated[name] = entry
        changes += 1
        status = f"{prev_ver} -> {ver}" if prev_ver and prev_ver != ver else (f"added {ver}" if not prev_ver else f"{ver} (links refreshed)")
        report.append(f"{name}: {status}")

    for name, urls in STATIC_BROWSERS.items():
        prev = current.get(name)
        failed = [arch for arch, url in urls.items() if not verify_url(url)]
        if failed:
            report.append(f"{name}: {', '.join(failed)} check failed" + (", kept previous" if prev else ""))
            continue
        if urls == prev:
            report.append(f"{name}: ok")
            continue
        updated[name] = dict(urls)
        changes += 1
        report.append(f"{name}: links refreshed" if prev else f"{name}: added")

    if not changes:
        return current, 0, report
    after = {k: v for k, v in updated.items() if k != "updated_at"}
    return {"updated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), **after}, changes, report


def main() -> int:
    parser = argparse.ArgumentParser(description="Refresh verified browser URLs in browsers.json")
    parser.add_argument("--dry-run", action="store_true", help="Verify upstream sources without writing the manifest")
    parser.add_argument("--manifest", type=Path, default=MANIFEST_PATH, help="Path to browsers.json")
    args = parser.parse_args()

    token = os.environ.get("GITHUB_TOKEN", "")
    current: JsonDict = json.loads(args.manifest.read_text(encoding="utf-8")) if args.manifest.exists() else {}

    updated, changes, report = refresh_manifest(current, token=token)
    for line in report:
        print(line)

    if not changes:
        print("Nothing changed.")
        return 0
    noun = "browser" if changes == 1 else "browsers"
    if args.dry_run:
        print(f"Dry run: {changes} {noun} would change, {args.manifest.name} left untouched.")
        return 0

    args.manifest.parent.mkdir(parents=True, exist_ok=True)
    args.manifest.write_text(json.dumps(updated, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"Saved {changes} updated {noun} to {args.manifest}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
