#!/usr/bin/python3 -I
"""Programme « askpass » de sudo : demande le mot de passe à la barre Quickshell.

Lancé par sudo -A (voir ~/.local/bin/sudo), avec l'invite en argument. Le mot de
passe sort sur stdout, que sudo lit ; code 1 = annulé.

Dialogue avec minimal/Sudo.qml, une ligne JSON par message, sur un socket Unix de
$XDG_RUNTIME_DIR (dossier 0700) — ni argument de commande ni journal :
  -> {"pid", "prompt", "command", "from"}
  <- {"ack": true}                   la barre est vivante
  <- {"password": "…"} ou {"cancel": true}
  -> {"event": "running" | "gone"}   sudo a lancé la commande / s'est terminé

Barre absente, muette ou rechargée en route : l'invite revient dans le terminal.
"""
import getpass
import json
import os
import select
import signal
import socket
import sys
import time

ACK_TIMEOUT = 1.5
SHELLS = {"sh", "bash", "zsh", "fish", "dash", "sudo", "systemd"}


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read().decode("utf-8", "replace")
    except OSError:
        return ""


def clean(text):
    """Un argument ne doit pas pouvoir maquiller l'affichage : retours à la
    ligne, caractères invisibles et inversions de sens deviennent visibles."""
    return "".join(c if c.isprintable() else "\N{REPLACEMENT CHARACTER}" for c in text)


def command_of(pid):
    args = read(f"/proc/{pid}/cmdline").split("\0")[:-1]
    if len(args) > 1 and args[1] == "-A":
        del args[1]          # ajouté par ~/.local/bin/sudo
    if args:
        args[0] = os.path.basename(args[0])
    text = clean(" ".join(a if a and " " not in a else f"'{a}'" for a in args))
    # Trop longue pour la fenêtre : couper au MILIEU, la fin d'une commande dit
    # souvent l'essentiel et ne doit pas pouvoir être poussée hors de vue.
    return text if len(text) <= 250 else f"{text[:145]} […] {text[-90:]}"


def parent_of(pid):
    # Le nom, entre parenthèses, peut contenir des espaces : couper après « ) ».
    fields = read(f"/proc/{pid}/stat").rpartition(")")[2].split()
    return int(fields[1]) if len(fields) > 1 else 0


def origin_of(pid):
    """Les deux premiers ancêtres parlants : « yay · kitty »."""
    names = []
    pid = parent_of(pid)
    while pid > 1 and len(names) < 2:
        name = clean(read(f"/proc/{pid}/comm").strip())
        if name and name not in SHELLS and name not in names:
            names.append(name)
        pid = parent_of(pid)
    return " · ".join(names)


def children_of(pid):
    return read(f"/proc/{pid}/task/{pid}/children").split()


def send(conn, message):
    conn.sendall((json.dumps(message) + "\n").encode())


def ask_window(sudo, prompt):
    """(connexion, réponse) ; réponse None = se rabattre sur le terminal."""
    path = os.environ.get("QS_SUDO_SOCKET") or \
        os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/nonexistent"), "qs-sudo.sock")
    conn = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    conn.settimeout(ACK_TIMEOUT)
    try:
        conn.connect(path)
        send(conn, {"pid": sudo, "prompt": clean(prompt).strip(),
                    "command": command_of(sudo), "from": origin_of(sudo)})
        buffer = b""
        acked = False
        deadline = time.monotonic() + ACK_TIMEOUT
        while True:
            if not select.select([conn], [], [], 0.5)[0]:
                if os.getppid() != sudo:
                    sys.exit(1)          # sudo est mort sans nous
                if not acked and time.monotonic() > deadline:
                    return conn, None
                continue
            data = conn.recv(65536)
            if not data:
                return conn, None
            buffer += data
            while b"\n" in buffer:
                line, buffer = buffer.split(b"\n", 1)
                message = json.loads(line)
                if "ack" in message:
                    acked = True
                else:
                    return conn, message
    except (OSError, ValueError):
        return conn, None


def watch(conn, sudo):
    """Dit à la fenêtre ce que sudo a fait du mot de passe. sudo n'en dit rien
    lui-même : on regarde s'il lance un processus ou s'il disparaît. En cas de
    refus, il relance ce programme, et c'est cette connexion-là qui compte."""
    me = os.path.basename(__file__)
    since = None
    deadline = time.monotonic() + 30
    event = "gone"
    while time.monotonic() < deadline:
        if not os.path.exists(f"/proc/{sudo}"):
            break
        children = children_of(sudo)
        if any(me in read(f"/proc/{c}/cmdline") for c in children):
            return
        # 150 ms : un nouvel essai commence par un fils encore nommé « sudo ».
        if not children:
            since = None
        elif since is None:
            since = time.monotonic()
        elif time.monotonic() - since > 0.15:
            event = "running"
            break
        time.sleep(0.03)
    try:
        send(conn, {"event": event})
    except OSError:
        pass


def main():
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    prompt = sys.argv[1] if len(sys.argv) > 1 else "Mot de passe : "
    sudo = os.getppid()
    conn, answer = ask_window(sudo, prompt)

    if answer is None:
        conn.close()
        try:
            with open("/dev/tty", "w+b", buffering=0):
                pass
        except OSError:
            sys.exit(1)
        try:
            print(getpass.getpass(prompt), flush=True)
        except EOFError:
            sys.exit(1)
        return

    if "password" not in answer:
        sys.exit(1)

    sys.stdout.buffer.write(answer["password"].encode() + b"\n")
    sys.stdout.flush()

    # sudo attend notre fin : la surveillance continue dans un processus
    # détaché, qui ne garde ni le tube du mot de passe ni le terminal.
    if os.fork():
        os._exit(0)
    os.setsid()
    null = os.open(os.devnull, os.O_RDWR)
    for fd in (0, 1, 2):
        os.dup2(null, fd)
    watch(conn, sudo)


if __name__ == "__main__":
    main()
