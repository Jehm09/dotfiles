#!/usr/bin/env python3
"""Traduce y explica en español (Colombia) el texto en inglés de una región (bocadillos de cómic/manga).

    explain-region.py <image> [WxH+X+Y] [--json] [--bg WxH+X+Y]
    explain-region.py --stats | --clear [--dry-run]

Recorta la imagen y se la pasa a Claude Code (`claude -p`, con la suscripción: sin API key). La imagen siempre se
borra; el detalle de cada corrida queda en explain.log junto a ella. Las respuestas se guardan en
$XDG_CACHE_HOME/explain-region/cache.jsonl: el mismo recorte, o uno donde tesseract lee casi el mismo texto, reusa la
respuesta sin gastar tokens. Cada consulta borra las de más de EXPLAIN_KEEP_DAYS días (30; 0 = nunca).
Modelo: EXPLAIN_MODEL (haiku por defecto; sonnet u opus explican mejor pero tardan más). Cuenta: EXPLAIN_ACCOUNT, un
alias o email de claude-swap (`cswap run`, sin cambiar la cuenta activa); vacío = el login activo de Claude Code.
Las tres las pasa el shell desde Settings → Services → Translate.
  --stats   {"entries", "bytes", "oldest"} de lo guardado.
  --clear   borra todo lo guardado ({"removed": n}); con --dry-run solo dice cuántas borraría.
  --json  para el shell (services/Explain.qml): una línea JSON por evento en stdout, {"bg": "#rrggbb"} primero
          (con --bg) y al final {"translation", "original", "notes": [{"term", "meaning"}]} o {"error"}.
          Sin --json la respuesta sale en una ventana de zenity (atajo sin shell).
  --bg    zona de la captura donde va el popup: su color promedio, para que el popup se funda con la página.
"""
import base64
import difflib
import hashlib
import json
import re
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

MODEL = os.environ.get("EXPLAIN_MODEL") or "haiku"
KEEP_DAYS = int(os.environ.get("EXPLAIN_KEEP_DAYS") or 30)
ACCOUNT = (os.environ.get("EXPLAIN_ACCOUNT") or "").strip()
# Instalado con uv en ~/.local/bin, que no está en el PATH de la sesión de Hyprland
CSWAP = shutil.which("cswap") or str(Path.home() / ".local/bin/cswap")
TIMEOUT = 120
MAX_EDGE = 1568  # Más grande no lo lee mejor, solo gasta más

SYSTEM_PROMPT = """You help a native Spanish speaker from Colombia with solid (B2) English read comics, manga and manhwa in English.
The image is a crop of a page: speech bubbles, captions, sound effects or game-style system windows.

All Spanish must be Latin American Spanish as spoken in Colombia: tú/usted and ustedes (never vosotros or its verb
forms), Latin American vocabulary (carro, celular, plata, computador, chévere, parce, bacano, joder in the sense of
"molestar", etc.) and never Spain-only words (tío, guay, mola, vale, coger, gilipollas, cabrón, hostia, flipar, móvil).
Insults and swearing get natural Colombian equivalents (malparido, hijueputa, gonorrea, marica, huevón) at the same level of rudeness.

Reply with only one JSON object, no Markdown and no code fences:
{"original": "<the English text in reading order, one bubble per line, normal capitalization instead of all caps>",
 "translation": "<a natural Colombian Spanish translation that keeps the tone; not word for word; one line per bubble>",
 "notes": [{"term": "<English expression>", "meaning": "<in Spanish: what it means here, and briefly why it is said that way or when it is used>"}]}

In notes list only idioms, slang, phrasal verbs, wordplay, gaming/fantasy jargon or uncommon words a B2 reader may not know.
Skip basic grammar (tag questions, contractions, tenses) and common words like quit, guess or gonna. notes may be empty.
If the image has no readable text, reply {"original": "", "translation": "", "notes": []}."""

cache_file = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "explain-region" / "cache.jsonl"
# Cambiar el prompt o el modelo invalida lo guardado (p. ej. respuestas en español de España de antes)
CACHE_VERSION = hashlib.sha1((MODEL + SYSTEM_PROMPT).encode()).hexdigest()[:12]
OCR_MIN = 8          # con menos letras leídas no se compara por texto (demasiado ambiguo)
OCR_SIMILAR = 0.9    # tesseract lee distinto un par de letras según cómo quede el recorte
json_mode = False


def log(msg):
    print(msg, file=sys.stderr, flush=True)


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False), flush=True)


def notify(summary, body=""):
    subprocess.run(["notify-send", "-a", "Explain text", "-i", "accessories-dictionary", summary, body], check=False)


def fail(msg):
    log(f"error: {msg}")
    if json_mode:
        emit({"error": msg})
    else:
        notify("Explain text failed", msg[:200])
    return 1


def crop(src, geometry, dest):
    cmd = ["magick", src]
    if geometry:
        cmd += ["-crop", geometry, "+repage"]
    cmd += ["-resize", f"{MAX_EDGE}x{MAX_EDGE}>", dest]
    subprocess.run(cmd, check=True)


def mean_color(src, geometry):
    out = subprocess.run(["magick", src, "-crop", geometry, "+repage", "-resize", "1x1!", "-format",
                          "%[hex:p{0,0}]", "info:"], capture_output=True, text=True, check=True).stdout.strip()
    return "#" + out[:6]


def parse(answer):
    # Por si el modelo envuelve el JSON en texto o en ```json
    start, end = answer.find("{"), answer.rfind("}")
    data = json.loads(answer[start:end + 1])
    notes = [n for n in data.get("notes") or [] if isinstance(n, dict) and n.get("term")]
    return {"original": str(data.get("original") or "").strip(), "translation": str(data.get("translation") or "").strip(),
            "notes": [{"term": str(n["term"]), "meaning": str(n.get("meaning") or "")} for n in notes]}


def ask_claude(png):
    data = base64.b64encode(Path(png).read_bytes()).decode()
    message = {"type": "user", "message": {"role": "user", "content": [
        {"type": "image", "source": {"type": "base64", "media_type": "image/png", "data": data}},
        {"type": "text", "text": "Explain this."},
    ]}}
    # Sin herramientas, MCP, ajustes ni CLAUDE.md: solo este prompt y la imagen (~1k tokens por consulta)
    with tempfile.TemporaryDirectory() as cwd:
        empty_mcp = Path(cwd, "mcp.json")
        empty_mcp.write_text('{"mcpServers":{}}')
        proc = subprocess.run(
            ([CSWAP, "run", ACCOUNT, "--"] if ACCOUNT else ["claude"]) + ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
             "--model", MODEL, "--tools", "", "--strict-mcp-config", "--mcp-config", str(empty_mcp),
             "--setting-sources", "", "--no-session-persistence", "--system-prompt", SYSTEM_PROMPT],
            input=json.dumps(message) + "\n", capture_output=True, text=True, cwd=cwd, timeout=TIMEOUT)
    if proc.stderr:
        log(proc.stderr.strip())
    for line in proc.stdout.splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if event.get("type") == "result":
            log(f"model={MODEL} account={ACCOUNT or 'active'} ms={event.get('duration_ms')} usage={json.dumps(event.get('usage', {}).get('iterations', ''))}")
            if event.get("is_error") or event.get("subtype") != "success":
                raise RuntimeError(event.get("result") or event.get("subtype") or "Claude Code failed")
            return (event.get("result") or "").strip()
    raise RuntimeError(proc.stderr.strip().splitlines()[-1] if proc.stderr.strip() else f"claude exited with {proc.returncode}")


def ocr_key(png):
    """Texto que lee tesseract, solo letras y números en minúscula; vacío si falla o lee muy poco."""
    try:
        gray = subprocess.run(["magick", png, "-colorspace", "Gray", "-resize", "200%", "png:-"],
                              capture_output=True, check=True, timeout=20).stdout
        text = subprocess.run(["tesseract", "-", "stdout", "-l", "eng"], input=gray, capture_output=True,
                              check=True, timeout=20).stdout.decode(errors="ignore")
    except (subprocess.SubprocessError, OSError) as e:
        log(f"ocr: {e}")
        return ""
    key = re.sub(r"[^a-z0-9]", "", text.lower())
    return key if len(key) >= OCR_MIN else ""


def cache_lookup(digest, ocr):
    if not cache_file.exists():
        return None
    best, best_ratio = None, 0.0
    for line in cache_file.read_text().splitlines():
        try:
            entry = json.loads(line)
        except json.JSONDecodeError:
            continue
        if entry.get("v") != CACHE_VERSION:
            continue
        if entry.get("hash") == digest:
            return entry["result"]
        if ocr and entry.get("ocr"):
            ratio = difflib.SequenceMatcher(None, ocr, entry["ocr"]).ratio()
            if ratio > best_ratio:
                best, best_ratio = entry["result"], ratio
    if best_ratio >= OCR_SIMILAR:
        log(f"cache: ocr match {best_ratio:.2f}")
        return best
    return None


def cache_store(digest, ocr, result):
    cache_file.parent.mkdir(parents=True, exist_ok=True)
    with open(cache_file, "a") as f:
        f.write(json.dumps({"v": CACHE_VERSION, "time": int(time.time()), "model": MODEL, "hash": digest, "ocr": ocr,
                            "result": result}, ensure_ascii=False) + "\n")


def cache_entries():
    if not cache_file.exists():
        return []
    return [line for line in cache_file.read_text().splitlines() if line.strip()]


def cache_prune():
    """Quita lo guardado hace más de KEEP_DAYS días (las entradas sin fecha cuentan como de hoy)."""
    if KEEP_DAYS <= 0:
        return
    limit, now = time.time() - KEEP_DAYS * 86400, int(time.time())
    lines = cache_entries()
    keep = []
    for line in lines:
        try:
            if json.loads(line).get("time", now) >= limit:
                keep.append(line)
        except json.JSONDecodeError:
            pass
    if len(keep) != len(lines):
        tmp = cache_file.with_suffix(".tmp")
        tmp.write_text("".join(line + "\n" for line in keep))
        tmp.replace(cache_file)
        log(f"cache: pruned {len(lines) - len(keep)}")


def cache_stats():
    lines = cache_entries()
    times = []
    for line in lines:
        try:
            times.append(json.loads(line).get("time"))
        except json.JSONDecodeError:
            pass
    times = [t for t in times if t]
    return {"entries": len(lines), "bytes": cache_file.stat().st_size if cache_file.exists() else 0,
            "oldest": min(times) if times else 0}


def as_text(result):
    parts = [result["original"], "", result["translation"]]
    if result["notes"]:
        parts += ["", *(f"• {n['term']} — {n['meaning']}" for n in result["notes"])]
    return "\n".join(parts)


def main():
    global json_mode
    args = sys.argv[1:]
    if "--stats" in args:
        emit(cache_stats())
        return 0
    if "--clear" in args:
        n = len(cache_entries())
        if "--dry-run" not in args:
            cache_file.unlink(missing_ok=True)
        emit({"removed": n, "dryRun": "--dry-run" in args})
        return 0
    json_mode = "--json" in args
    bg = ""
    if "--bg" in args:
        i = args.index("--bg")
        bg = args[i + 1] if i + 1 < len(args) else ""
        del args[i:i + 2]
    args = [a for a in args if a != "--json"]
    if not args:
        sys.exit("usage: explain-region.py <image> [WxH+X+Y] [--json] [--bg WxH+X+Y]")
    img = args[0]
    geometry = args[1] if len(args) > 1 else ""
    sys.stderr = open(Path(img).parent / "explain.log", "a")
    log(f"--- {time.strftime('%F %T')} {img} {geometry} bg={bg}")
    fd, work = tempfile.mkstemp(suffix=".png")
    os.close(fd)
    try:
        if bg:
            try:
                emit({"bg": mean_color(img, bg)})
            except (subprocess.CalledProcessError, OSError) as e:
                log(f"bg: {e}")
        crop(img, geometry, work)
        digest = hashlib.sha1(Path(work).read_bytes()).hexdigest()
        ocr = ocr_key(work)
        result = cache_lookup(digest, ocr)
        cached = result is not None
        if cached:
            log("cache: hit")
        else:
            if not json_mode:
                notify("Reading the text…", f"Asking Claude ({MODEL})")
            result = parse(ask_claude(work))
    except subprocess.TimeoutExpired:
        return fail(f"Claude Code did not answer in {TIMEOUT} s")
    except (json.JSONDecodeError, ValueError):
        return fail("Claude's answer was not valid JSON")
    except Exception as e:  # noqa: BLE001 — cualquier fallo termina en un aviso visible
        return fail(str(e))
    finally:
        for f in (img, work):
            Path(f).unlink(missing_ok=True)
    if not cached:
        cache_store(digest, ocr, result)
    cache_prune()
    if json_mode:
        emit(result)
    elif shutil.which("zenity"):
        subprocess.run(["zenity", "--text-info", "--title", "Explain text", "--width", "620", "--height", "520",
                        "--font", "sans 12"], input=as_text(result), text=True, check=False)
    else:
        notify("Explanation", as_text(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
