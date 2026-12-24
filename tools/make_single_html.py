#!/usr/bin/env python3
"""Packs a Godot web export into one HTML file that needs no other files and no network.

Run:  python3 tools/make_single_html.py build/web build/RTSRougue.html

The engine (.wasm) and game data (.pck) are LZMA-compressed and stored as base64 text;
tools/web/lzma.js unpacks them in the browser, and tools/web/single.html hands them to
the engine from memory. Only the Python standard library is needed.
"""
import base64
import json
import lzma
import os
import re
import sys

LIMIT = int(15.5 * 1024 * 1024)
LC, LP, PB = 4, 0, 0  # LZMA settings; these pack WebAssembly best
WEB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "web")


def read(path):
    with open(path, "rb") as f:
        return f.read()


def pack(data):
    filters = [{"id": lzma.FILTER_LZMA1, "preset": 9 | lzma.PRESET_EXTREME, "dict_size": 1 << 26, "lc": LC, "lp": LP, "pb": PB}]
    return lzma.compress(data, lzma.FORMAT_RAW, filters=filters)


def safe_js(text):
    """Keeps the HTML parser from ending or nesting the script element early."""
    return re.sub(r"<(?=/script|script|!--)", r"\\x3C", text, flags=re.I)


def main(src, out):
    page = read(os.path.join(src, "index.html")).decode()
    found = re.search(r"const GODOT_CONFIG = (\{.*\});", page)
    if not found:
        sys.exit("No GODOT_CONFIG in %s/index.html; did the export change format?" % src)
    config = json.loads(found.group(1))
    exe = config["executable"]

    blobs, info = [], {}
    for name in (exe + ".wasm", exe + ".pck"):
        raw = read(os.path.join(src, name))
        small = pack(raw)
        text = base64.b64encode(small).decode()
        info[name] = {"id": "file%d" % len(blobs), "size": len(raw)}
        blobs.append('<script type="text/plain" id="file%d">%s</script>' % (len(blobs), text))
        print("  %-12s %6.2f MiB, packed %5.2f, as text %5.2f" % (name, len(raw) / 2**20, len(small) / 2**20, len(text) / 2**20))
    worklets = {n: read(os.path.join(src, n)).decode() for n in sorted(os.listdir(src)) if n.endswith(".worklet.js")}

    def js(value):
        return json.dumps(value).replace("<", "\\u003c")

    parts = {
        "CONFIG": js(config),
        "FILES": js(info),
        "WORKLETS": js(worklets),
        "LZMA_SETTINGS": js([LC, LP, PB]),
        "LZMA": safe_js(read(os.path.join(WEB, "lzma.js")).decode()),
        "ENGINE": safe_js(read(os.path.join(src, exe + ".js")).decode()),
        "BLOBS": "\n".join(blobs),
    }
    html = read(os.path.join(WEB, "single.html")).decode()
    html = re.sub(r"/\*@(\w+)@\*/|<!--@(\w+)@-->", lambda m: parts[m.group(1) or m.group(2)], html)
    data = html.encode()
    with open(out, "wb") as f:
        f.write(data)
    print("  %s: %d bytes, %.2f MiB (limit %.1f)" % (out, len(data), len(data) / 2**20, LIMIT / 2**20))
    if len(data) > LIMIT:
        sys.exit("Too big for a single page. Shrink the .pck: sounds and models are the largest parts.")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
