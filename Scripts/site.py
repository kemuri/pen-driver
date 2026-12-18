"""Build only the public landing page and release history. No network access."""
import argparse
import json
import plistlib
import re
import shutil
from html import escape
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = root / "site/options/16-hello"
build = root / "build"
parser = argparse.ArgumentParser()
parser.add_argument("--sync", action="store_true", help="also refresh the local HTML previews")
parser.add_argument("--app", type=Path, help="update the chart from this signed app")
args = parser.parse_args()
version = plistlib.loads((root / "Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
releases = json.loads((root / "site/releases.json").read_text())
versions = [r["version"] for r in releases]
if not versions or versions[0] != version or len(set(versions)) != len(versions):
    raise SystemExit("Put the current version first in site/releases.json and keep each version unique.")
for r in releases:
    if not re.fullmatch(r"[0-9]+(?:[.][0-9]+){1,2}", r["version"]) or not r["title"] or not r["changes"]:
        raise SystemExit("Each release needs a numeric version, title and list of changes.")

home = (source / "index.html").read_text()
home, count = re.subn(r'v[0-9.]+ · Release notes', f'v{version} · Release notes', home)
if count != 1:
    raise SystemExit("Missing footer version link")
if args.app:
    info = plistlib.loads((args.app / "Contents/Info.plist").read_bytes())
    if info["CFBundleShortVersionString"] != version:
        raise SystemExit("The app and release notes must have the same version.")
    size = sum(f.stat().st_size for f in args.app.rglob("*") if f.is_file() and not f.is_symlink())
    mb = f"{size / 1_000_000:.2f}"
    home, count = re.subn(r'<dd style="--value:[0-9.]+"><span><span class="sr-only">wdrive </span>[0-9.]+ MB',
                          f'<dd style="--value:{mb}"><span><span class="sr-only">wdrive </span>{mb} MB', home, count=1)
    if count != 1:
        raise SystemExit("Missing app size bar")
latest = "https://github.com/kemuri/wdrive/releases/latest/download/wdrive.dmg"
if home.count(latest) != 2:
    raise SystemExit("Both download links must use the latest DMG")

# Reuse the theme, header and primary action in both standalone documents.
head = home[:home.index("  /* A native cursor")]
head = re.sub(r"<title>.*?</title>", "<title>Release notes · wdrive</title>", head)
head = re.sub(r'<meta name="description".*?>', '<meta name="description" content="What’s new in wdrive for Mac.">', head)
header = home[home.index("<header>"):home.index("</header>")+9]
download = home[home.index('<a class="download"'):home.index('Download for Mac</a>')+len("Download for Mac</a>")]
history = []
for r in releases:
    changes = "".join(f"<li>{escape(text)}</li>" for text in r["changes"])
    history.append(f"""<article id="v{r['version']}">
  <p>Version {r['version']}</p>
  <h2>{escape(r['title'])}</h2>
  <ul>{changes}</ul>
</article>""")
notes = head + """
  main { margin: 9vh auto; width: min(660px,100% - 2 * var(--edge)) }
  h1 { font-size: clamp(42px,7vw,72px); letter-spacing: -.055em; line-height: 1.05 }
  article { margin: 52px 0 }
  article p { color: var(--action); font-weight: 550; font-size: 15px }
  h2 { font-size: clamp(26px,4vw,36px); letter-spacing: -.035em; margin: 6px 0 16px; line-height: 1.15 }
  ul { padding-left: 1.2em; color: var(--quiet); font-size: 17px }
  li { margin-block: 10px; padding-left: .3em }
  .download { background: var(--ink); color: var(--paper); border-radius: 12px }
  .home { display: inline-block; margin-bottom: 24px; color: var(--quiet) }
  .home:hover { color: var(--ink) }
</style>
</head>
<body>
""" + header + """
<main>
<a class="home" href="./index.html">← Back to wdrive</a>
<h1>Release notes</h1>
""" + "\n".join(history) + "\n" + download + """
</main>
<script>
const root = document.documentElement;
const theme = document.querySelector('#theme');
function updateTheme() {
  theme.setAttribute('aria-pressed', root.dataset.theme === 'light');
  document.querySelector('meta[name=theme-color]').content = getComputedStyle(root).getPropertyValue('--paper').trim();
}
theme.onclick = () => {
  root.dataset.theme = root.dataset.theme === 'light' ? 'dark' : 'light';
  try { localStorage.setItem('wdrive-theme', root.dataset.theme); } catch {}
  updateTheme();
};
updateTheme();
</script>
</body>
</html>
"""
out = build / "site"
out.mkdir(parents=True, exist_ok=True)
# The custom hostname is a separate route. A Pages CNAME would redirect github.io.
(out / "CNAME").unlink(missing_ok=True)
base_url = "https://wdrive.kemuri.xyz/"
cards = [
    ("index.html", home, "share.png", "wdrive says hello in handwritten dots. A fast, open source pen tablet driver for Mac."),
    ("release-notes.html", notes, "share-notes.png", "The dotted wdrive app icon above the words wdrive and Release notes."),
]
for name, content, image, alt in cards:
    # Keep both pages' cards in the initial HTML, including the checked-in previews.
    content = re.sub(r"<!-- Social preview -->.*?<!-- End social preview -->\n", "", content, flags=re.S)
    title = re.search(r"<title>(.*?)</title>", content)[1]
    description = re.search(r'<meta name="description" content="([^"]*)"', content)[1]
    url = base_url if name == "index.html" else base_url + name
    card = f"""<!-- Social preview -->
<link rel="canonical" href="{url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="wdrive">
<meta property="og:url" content="{url}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{description}">
<meta property="og:image" content="{base_url}{image}">
<meta property="og:image:type" content="image/png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{escape(alt)}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:creator" content="@k3muri">
<meta name="twitter:title" content="{title}">
<meta name="twitter:description" content="{description}">
<meta name="twitter:image" content="{base_url}{image}">
<meta name="twitter:image:alt" content="{escape(alt)}">
<!-- End social preview -->
"""
    content = content.replace('<meta name="theme-color"', card + '<meta name="theme-color"', 1)
    shutil.copyfile(source / image, out / image)
    if args.sync:
        (source / name).write_text(content)
    (out / name).write_text(content.replace("../../../Resources/Contact.svg", "./Contact.svg"))
shutil.copyfile(root / "Resources/Contact.svg", out / "Contact.svg")
(out / ".nojekyll").touch()
current = releases[0]
(build / "release-notes.md").write_text(current["title"] + "\n\n" + "".join("- " + s + "\n" for s in current["changes"]))
print(f"Built wdrive {version} website in {out}")
