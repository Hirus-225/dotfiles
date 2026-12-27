#!/usr/bin/python3 -I
"""Range une note rapide (minimal/Note.qml) en Markdown, prête à importer dans Notion.

Lit sur stdin {"dir", "title", "body", "daily"} ; écrit le chemin du fichier sur stdout.

- Note : un fichier par note, nommé d'après son titre (Notion en fait le titre de
  la page), ou daté si elle n'en a pas. Jamais d'écrasement : « Titre (2).md ».
- Journal : ajout à « Journal AAAA-MM-JJ.md », sous un intertitre à l'heure.
"""
import json
import os
import re
import sys
from datetime import datetime


def file_name(title):
    name = "".join(c if c.isprintable() else " " for c in title)
    name = re.sub(r'[/\\:*?"<>|]', "-", name)
    name = re.sub(r"\s+", " ", name).strip(" .")
    # 255 octets au plus pour un nom de fichier, accents compris.
    return name.encode()[:200].decode("utf-8", "ignore").strip()


def main():
    note = json.load(sys.stdin)
    folder, title = note["dir"], note["title"].strip()
    body = note["body"].strip("\n").rstrip()
    now = datetime.now()
    os.makedirs(folder, exist_ok=True)

    if note["daily"]:
        path = os.path.join(folder, f"Journal {now:%Y-%m-%d}.md")
        heading = f"## {now:%Hh%M}" + (f" — {title}" if title else "")
        with open(path, "a", encoding="utf-8") as f:
            if f.tell():
                f.write("\n")
            f.write(heading + "\n" + (f"\n{body}\n" if body else ""))
            f.flush()
            os.fsync(f.fileno())
    else:
        name = file_name(title) or f"Note du {now:%Y-%m-%d à %Hh%M}"
        n = 1
        while True:
            path = os.path.join(folder, name + (f" ({n})" if n > 1 else "") + ".md")
            try:
                f = open(path, "x", encoding="utf-8")
                break
            except FileExistsError:
                n += 1
        with f:
            f.write(body + "\n" if body else "")
            f.flush()
            os.fsync(f.fileno())
    print(path)


if __name__ == "__main__":
    try:
        main()
    except OSError as e:
        sys.exit(f"{e.strerror} : {e.filename}")
