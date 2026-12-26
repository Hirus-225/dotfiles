#!/usr/bin/env python3
"""Fichiers du tiroir (Shelf.qml). Chaque commande écrit une ligne JSON.

  add <dossier> <json>    json = {"urls": [...], "html": "...", "raw": "fichier"}
  paste <dossier>         ce que contient le presse-papiers
  discard <dossier> <json>  éléments retirés : nos copies vont à la corbeille
  copy <chemin> <genre>   met le fichier dans le presse-papiers
  check <chemin>...       chemins disparus, et taille des autres

Un fichier local reste où il est : le tiroir ne garde que son chemin. Une image
du web, ou un fichier temporaire (Zen en crée un par glisser et l'efface
ensuite), est copiée dans <dossier>.
"""
import base64, html.parser, json, mimetypes, os, re, shutil, subprocess, sys
import urllib.parse, urllib.request, uuid

MAX_BYTES = 500 * 1024 * 1024
VOLATILE = ("/tmp/", "/var/tmp/", "/run/", "/dev/shm/")


class Refused(Exception):
    """Message affiché tel quel dans le tiroir."""


def mime_of(path):
    try:
        out = subprocess.run(["file", "-b", "--mime-type", "--", path],
                             capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        out = ""
    if out in ("", "application/octet-stream", "text/plain"):
        out = mimetypes.guess_type(path)[0] or out
    return out


def kind_of(path):
    if os.path.isdir(path):
        return "folder"
    m = mime_of(path)
    if m.startswith("image/"):
        return "image"
    if m.startswith("video/"):
        return "video"
    return "pdf" if m == "application/pdf" else "file"


def clean_name(name):
    name = re.sub(r"[\x00-\x1f/\\]", "", name).strip().lstrip(".")
    root, ext = os.path.splitext(name)
    return (root[:80] + ext[:12]) or "fichier"


def free_path(folder, name):
    os.makedirs(folder, mode=0o700, exist_ok=True)
    root, ext = os.path.splitext(clean_name(name))
    path, n = os.path.join(folder, root + ext), 2
    while os.path.lexists(path):
        path, n = os.path.join(folder, f"{root}-{n}{ext}"), n + 1
    return path


def with_extension(name, mime):
    """Donne à `name` l'extension de son vrai contenu (Zen réencode les images)."""
    if mimetypes.guess_type(name)[0] == mime:
        return name
    ext = {"image/jpeg": ".jpg"}.get(mime) or mimetypes.guess_extension(mime or "")
    if not ext:
        return name
    root = os.path.splitext(name)[0]
    return (root if (mimetypes.guess_type(name)[0] or "").startswith("image/") else name) + ext


def thumbnail(folder, item):
    """Vignette des vidéos et des PDF. Sans elle, le tiroir montre une icône."""
    out = os.path.join(folder, ".thumbs", item["id"])
    if item["kind"] == "video":
        cmd = ["ffmpegthumbnailer", "-i", item["path"], "-o", out + ".png", "-s", "256"]
    elif item["kind"] == "pdf":
        cmd = ["pdftoppm", "-png", "-singlefile", "-scale-to", "256", item["path"], out]
    else:
        return ""
    os.makedirs(os.path.dirname(out), mode=0o700, exist_ok=True)
    try:
        subprocess.run(cmd, capture_output=True, timeout=15)
    except (OSError, subprocess.SubprocessError):
        return ""
    return out + ".png" if os.path.exists(out + ".png") else ""


def make_item(folder, path, owned):
    item = {"id": uuid.uuid4().hex, "name": os.path.basename(path.rstrip("/")) or path,
            "path": path, "kind": kind_of(path), "owned": owned}
    item["thumb"] = thumbnail(folder, item)
    return item


def add_local(folder, url):
    path = urllib.parse.unquote(urllib.parse.urlsplit(url).path)
    if not os.path.exists(path):
        raise Refused("Fichier introuvable")
    real = os.path.realpath(path)
    if real.startswith(VOLATILE) and os.path.isfile(real):
        copy = free_path(folder, os.path.basename(path))
        shutil.copyfile(real, copy)
        return make_item(folder, copy, True)
    return make_item(folder, path, False)


def add_data(folder, url):
    head, _, body = url[5:].partition(",")
    mime = head.split(";")[0]
    if not mime.startswith(("image/", "video/", "application/pdf")):
        raise Refused("Contenu non pris en charge")
    data = base64.b64decode(body) if ";base64" in head else urllib.parse.unquote_to_bytes(body)
    path = free_path(folder, with_extension("image", mime))
    with open(path, "wb") as f:
        f.write(data)
    return make_item(folder, path, True)


def add_web(folder, url):
    """None si l'adresse mène à une page et non à un fichier."""
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=15) as r:
        mime = r.headers.get_content_type()
        if mime in ("text/html", "application/xhtml+xml"):
            return None
        if int(r.headers.get("Content-Length") or 0) > MAX_BYTES:
            raise Refused("Fichier trop gros (plus de 500 Mo)")
        name = r.headers.get_filename() or os.path.basename(
            urllib.parse.unquote(urllib.parse.urlsplit(r.url).path)) or "image"
        path = free_path(folder, with_extension(name, mime))
        part, size = path + ".part", 0
        try:
            with open(part, "wb") as f:
                while chunk := r.read(1 << 18):
                    size += len(chunk)
                    if size > MAX_BYTES:
                        raise Refused("Fichier trop gros (plus de 500 Mo)")
                    f.write(chunk)
            os.rename(part, path)
        finally:
            if os.path.exists(part):
                os.unlink(part)
    return make_item(folder, path, True)


class ImageFinder(html.parser.HTMLParser):
    src = ""

    def handle_starttag(self, tag, attrs):
        if tag == "img" and not self.src:
            self.src = dict(attrs).get("src") or ""


def add(folder, drop):
    urls = [u.strip() for u in drop.get("urls", []) if u.strip()]
    local = [u for u in urls if u.startswith("file:")]
    if local:
        return [add_local(folder, u) for u in local]

    # Les octets fournis par le navigateur d'abord : ils marchent même quand
    # l'image demande d'être connecté au site.
    raw = drop.get("raw")
    if raw and os.path.exists(raw) and os.path.getsize(raw):
        mime = mime_of(raw)
        if mime.startswith(("image/", "video/", "application/pdf")):
            name = drop.get("name") or "image"
            if mime == "image/png" and mimetypes.guess_type(name)[0] == "image/jpeg":
                # Photo JPEG passée en PNG par Zen : dix fois trop lourde.
                path = free_path(folder, name)
                subprocess.run(["magick", raw, "-quality", "95", "jpg:" + path], capture_output=True)
                if os.path.exists(path) and os.path.getsize(path):
                    return [make_item(folder, path, True)]
            path = free_path(folder, with_extension(name, mime))
            shutil.move(raw, path)
            return [make_item(folder, path, True)]

    finder = ImageFinder()
    finder.feed(drop.get("html") or "")
    failed = False
    for url in urls[:1] + [finder.src]:
        try:
            if url.startswith("data:"):
                return [add_data(folder, url)]
            if url.startswith(("http://", "https://")):
                item = add_web(folder, url)
                if item:
                    return [item]
        except (OSError, ValueError):
            failed = True
    raise Refused("Téléchargement refusé par le site" if failed
                  else "Juste un lien : ouvre la photo d'abord")


def paste(folder):
    run = lambda *a: subprocess.run(["wl-paste", *a], capture_output=True, timeout=10).stdout
    types = run("--list-types").decode(errors="replace").split()
    if "text/uri-list" in types:
        lines = run("-n", "-t", "text/uri-list").decode(errors="replace").splitlines()
        return add(folder, {"urls": [u for u in lines if u and not u.startswith("#")]})
    image = next((t for t in ("image/png", *types) if t in types and t.startswith("image/")), None)
    if not image:
        raise Refused("Pas d'image ni de fichier à coller")
    path = free_path(folder, with_extension("image", image))
    with open(path, "wb") as f:
        f.write(run("-t", image))
    return [make_item(folder, path, True)]


def discard(folder, items):
    base = os.path.realpath(folder) + os.sep
    inside = lambda p: p and os.path.realpath(p).startswith(base)
    for it in items:
        if inside(it.get("thumb")) and os.path.exists(it["thumb"]):
            os.unlink(it["thumb"])
        if it.get("owned") and inside(it.get("path")):
            subprocess.run(["gio", "trash", "--", it["path"]], capture_output=True)


def copy(path, kind):
    if kind == "image":
        data = open(path, "rb").read()
        if mime_of(path) != "image/png":     # le seul format que tout le monde colle
            data = subprocess.run(["magick", path + "[0]", "-auto-orient", "png:-"],
                                  capture_output=True).stdout
        if data:
            subprocess.run(["wl-copy", "-t", "image/png"], input=data)
            return
    uri = "file://" + urllib.parse.quote(path) + "\r\n"
    subprocess.run(["wl-copy", "-t", "text/uri-list"], input=uri.encode())


def main():
    cmd, args = sys.argv[1], sys.argv[2:]
    try:
        if cmd == "add":
            drop = json.loads(args[1])
            try:
                result = {"items": add(args[0], drop)}
            finally:
                if drop.get("raw") and os.path.exists(drop["raw"]):
                    os.unlink(drop["raw"])
        elif cmd == "paste":
            result = {"items": paste(args[0])}
        elif cmd == "discard":
            result = discard(args[0], json.loads(args[1])) or {}
        elif cmd == "copy":
            result = copy(*args) or {}
        elif cmd == "check":
            result = {"missing": [p for p in args if not os.path.exists(p)],
                      "sizes": {p: os.path.getsize(p) for p in args if os.path.isfile(p)}}
    except Refused as e:
        result = {"error": str(e)}
    except Exception as e:
        print(repr(e), file=sys.stderr)
        result = {"error": "Impossible de ranger ce fichier"}
    print(json.dumps(result))


main()
