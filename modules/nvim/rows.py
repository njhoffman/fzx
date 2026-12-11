#!/usr/bin/env python3
"""The nvim module's rows: rows.py buffers|instances|oldfiles|summary, the running nvims on stdin
(fzx::nvim_panes' lines), every one asked at once, each for FZX_NVIM_TIMEOUT seconds at most."""

import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ASK = (
    'json_encode({"cwd":getcwd(),"uis":len(nvim_list_uis()),"old":v:oldfiles,"bufs":map('
    'filter(getbufinfo({"buflisted":1}),{_,b->b.name!=""||b.changed}),'
    '{_,b->{"n":b.bufnr,"name":b.name,"changed":b.changed,"line":b.lnum,"used":b.lastused,'
    '"type":getbufvar(b.bufnr,"&buftype")}})})'
)
# nvim's own list without a running one: its shada file read, and not written back
OLDFILES = "lua io.stdout:write(vim.json.encode(vim.v.oldfiles))"

env = os.environ
HOME = os.path.expanduser("~")
TIMEOUT = float(env.get("FZX_NVIM_TIMEOUT") or 2)
TOGGLES = env.get("FZX_TOGGLES", "").replace(",", " ").split()
SORT = env.get("FZX_SORT") or "recent"


def color(name, text):
    code = env.get("C_" + name, "")
    return text if not text or not code or env.get("NO_COLOR") else f"\033[{code}m{text}\033[0m"


def cell(name, text, width):
    """text in a color, cut or padded (uncolored) to width"""
    if len(text) > width:
        text = text[: width - 1] + "…"
    return color(name, text) + " " * (width - len(text))


def short(path):
    return "~" + path[len(HOME):] if path == HOME or path.startswith(HOME + "/") else path


def ask(args):
    try:
        out = subprocess.run(["nvim", *args], stdin=subprocess.DEVNULL, capture_output=True, timeout=TIMEOUT).stdout
        return json.loads(out.decode("utf-8", "replace"))
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None


class Nvim:
    def __init__(self, line):
        self.pid, self.socket, stopped, _, pane = (line.split("\t", 4) + [""] * 5)[:5]
        self.stopped = stopped == "1"
        self.where = pane.split(" ", 2)[2] if pane.count(" ") >= 2 else "no tmux pane"
        self.info = None

    def load(self):
        if not self.stopped:
            self.info = ask(["--server", self.socket, "--remote-expr", ASK])
        return self

    @property
    def unsaved(self):
        return [b for b in self.info["bufs"] if is_unsaved(b)] if self.info else []

    @property
    def stuck(self):
        return "" if self.info else "suspended" if self.stopped else "not answering"


def is_unsaved(buf):
    # a prompt's or a scratch buffer's changes are nothing to save
    return bool(buf["changed"]) and buf["type"] in ("", "acwrite")


def emit(ident, display, path="", line="", unsaved=0):
    if not any(c in f"{ident}{path}" for c in "\t\n"):
        print(ident, display.replace("\t", " ").replace("\n", " "), path, line, unsaved, sep="\t")


def stuck_row(n):
    emit(n.pid, "  " + cell("NAME", f"nvim {n.pid}", 40) + " " + cell("DIM", n.where, 24) + " " + color("STUCK", n.stuck))


def buffers(nvims):
    rows = [(n, b) for n in nvims if n.info for b in n.info["bufs"] if "unsaved" not in TOGGLES or is_unsaved(b)]
    by_name = SORT == "name"
    rows.sort(key=(lambda r: (os.path.basename(r[1]["name"]).lower(), r[1]["name"])) if by_name else (lambda r: -r[1]["used"]))
    for n, b in rows:
        path, plain = b["name"], b["type"] in ("", "acwrite")
        base = os.path.basename(path.rstrip("/")) or path or "[No Name]"
        where = os.path.dirname(path) if plain else b["type"]
        label = base if not (plain and b["line"] > 1) else f"{base}:{b['line']}"
        mark = color("UNSAVED", "●") if is_unsaved(b) else " "
        emit(f"{n.pid}:{b['n']}", f"{mark} {cell('NAME', label, 40)} {cell('DIM', n.where, 24)} {color('DIM', short(where))}",
             path, b["line"] or "", int(is_unsaved(b)))
    for n in nvims:
        if n.stuck:
            stuck_row(n)


def instances(nvims):
    for n in nvims:
        if not n.info:
            stuck_row(n)
            continue
        unsaved = len(n.unsaved)
        if "unsaved" in TOGGLES and not unsaved:
            continue
        count = len(n.info["bufs"])
        emit(n.pid, f"{color('UNSAVED', '●') if unsaved else ' '} {cell('NAME', short(n.info['cwd']), 40)} {cell('DIM', n.where, 24)} "
             f"{count} buffer{'' if count == 1 else 's'}" + (color("UNSAVED", f", {unsaved} unsaved") if unsaved else ""),
             n.info["cwd"], "", int(unsaved > 0))


def oldfiles(nvims):
    disk = ask(["--headless", "-u", "NONE", "-n", "-c", OLDFILES, "-c", "set shada= | qa!"]) or []
    seen = set()
    for path in [p for old in [disk, *(n.info["old"] for n in nvims if n.info)] for p in old]:
        path = os.path.expanduser(path)
        if path in seen or not os.path.isfile(path):
            continue
        seen.add(path)
        head, base = os.path.split(short(path))
        emit(path, (color("DIM", head + "/") if head else "") + color("NAME", base), path)


def main(mode):
    nvims = [Nvim(line) for line in sys.stdin.read().splitlines() if line]
    # tmux's order; the ones in no pane last
    nvims.sort(key=lambda n: (n.where == "no tmux pane", n.where, int(n.pid)))
    with ThreadPoolExecutor(max(len(nvims), 1)) as pool:
        nvims = list(pool.map(Nvim.load, nvims))
    if mode == "oldfiles":
        return oldfiles(nvims)
    if "headless" not in TOGGLES:
        nvims = [n for n in nvims if not n.info or n.info["uis"]]
    if mode == "summary":
        count, unsaved = sum(len(n.info["bufs"]) for n in nvims if n.info), sum(len(n.unsaved) for n in nvims)
        print(f"{len(nvims)} running, {count} buffer{'' if count == 1 else 's'}" + (f", {unsaved} unsaved" if unsaved else ""))
    elif mode == "instances":
        instances(nvims)
    else:
        buffers(nvims)


if __name__ == "__main__":
    main(sys.argv[1])
