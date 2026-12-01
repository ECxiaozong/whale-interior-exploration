"""File layout of the stand-alone, file:// playable WhaleForge campaign."""
import io
import json
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

NAME = "whale-requiem-51-rooms.zip"
LIMIT = 6_000_000
DATA = "assets/game/campaign-data.js"
GAME = "assets/game/workshop.js"
READER = "assets/audio-reader.js"
ENTRY_FILES = {"play.html", "play.css", READER, DATA, GAME}


def campaign_data(script):
    match = re.fullmatch(r"\s*window\.campaignData\s*=\s*(\{.*\});\s*", script, re.S)
    if not match:
        raise ValueError("Expected a JSON campaign assigned to window.campaignData")
    return json.loads(match[1])


def runtime_assets(html, css, game, data):
    """Follow the entry page, the game manifests and the runtime's asset tables."""
    paths = set(re.findall(r'(?:src|href)="([^"]+)"', html))
    paths.update(re.findall(r'url\(["\']?([^)"\']+)["\']?\)', css))
    paths.update(re.findall(r'(?:src=|src = )"(assets/[^"]+\.(?:png|webp))"', game))
    paths.update("assets/" + path for path in data["sprites"].values())
    paths.update("assets/requiem/pixel/" + sheet["image"] for sheet in data["pixels"]["sheets"].values())

    def strings_in(table, opening, closing):
        declaration = f"var {table} = {opening}"
        start = game.index(declaration) + len(declaration)
        end = game.index(closing + ";", start)
        return re.findall(r'"([a-z0-9_-]+)"', game[start:end])

    for table, ext in (("backgrounds", ".webp"), ("art", ".png")):
        paths.update("assets/requiem/" + stem + ext for stem in strings_in(table, "[", "]"))
    tracks = strings_in("acts", "[", "]")
    effects = strings_in("cues", "{", "}")
    if len(set(tracks)) != 6 or len(set(effects)) != 32:
        raise ValueError("Expected six in-game loops and 32 sound effects")
    paths.update("assets/local-audio/" + stem + ".js" for stem in tracks + effects)
    return paths | ENTRY_FILES


def build_demo(site):
    html = (site / "play.html").read_text(encoding="utf-8")
    html = re.sub(r' *<a href="index\.html#press">[^<]*</a>\n', "", html)
    css = (site / "play.css").read_text(encoding="utf-8")
    game = (site / GAME).read_text(encoding="utf-8")
    # Only the pause menu needs an exit. The ending already has a title button.
    game = game.replace('${button("editor", tr("返回官网", "Return to field guide"))}',
                        '${mode === "pause" ? button("editor", tr("回到标题", "Return to title")) : ""}')
    game = game.replace('location.assign("index.html?lang=" + locale + "#press")', 'location.reload()')
    if "index.html" in html + game or "Return to field guide" in game:
        raise ValueError("The offline demo still links to the website")

    script = (site / DATA).read_text(encoding="utf-8")
    paths = runtime_assets(html, css, game, campaign_data(script))
    overrides = {"play.html": html, GAME: game, READER: Path(__file__).with_name("offline_audio.js").read_text(encoding="utf-8")}
    buffer = io.BytesIO()
    with ZipFile(buffer, "w") as archive:
        for name in sorted(paths):
            if not re.fullmatch(r"[A-Za-z0-9_-]+(?:/[A-Za-z0-9_-]+)*\.(html|css|js|png|webp)", name):
                raise ValueError(f"Invalid demo path: {name}")
            payload = overrides[name].encode() if name in overrides else (site / name).read_bytes()
            if not payload:
                raise ValueError(f"Empty demo file: {name}")
            # Stable member times and permissions keep repeat builds byte-identical.
            entry = ZipInfo(name)
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, payload, compress_type=ZIP_DEFLATED, compresslevel=9)
    if buffer.tell() > LIMIT:
        raise ValueError(f"Offline demo exceeds {LIMIT:,} bytes")
    return buffer.getvalue()
