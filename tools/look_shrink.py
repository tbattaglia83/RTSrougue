"""Makes the game models small enough for the repository and the download. Run it after every conversion:

    python tools/look_shrink.py [names]        then  godot --headless --path . --import

For every texture that a converter left as PNG (or WebP) in assets/look (needs Pillow and numpy):
  _col.png -> _col.webp   full size, lossy colour, exact alpha (glow)
  _nrm.png -> _nrm.jpg    half size, no colour subsampling
  _orm.png -> _orm.jpg    half size, no colour subsampling
and the big file goes. Models lose what no shader reads and get small weights and texture coordinates; the
movements stay bit for bit. It also writes the import settings. Files done before are left alone.
"""
import glob, json, os, struct, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageFile

ImageFile.MAXBLOCK = 1 << 24          # room for a whole picture when JPEG looks for the best code table

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "look")
TEXTURE = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/look/%s"

[params]

%s
mipmaps/generate=true
process/fix_alpha_border=false
detect_3d/compress_to=0
"""
# UASTC: a third smaller than BC7 in the download, and turned into BC7 when the game loads it
KINDS = {
    "col": "compress/mode=4\ncompress/uastc_level=1\ncompress/rdo_quality_loss=4.0\ncompress/normal_map=0",
    "orm": "compress/mode=4\ncompress/uastc_level=1\ncompress/rdo_quality_loss=6.0\ncompress/normal_map=0",
    "nrm": "compress/mode=4\ncompress/uastc_level=1\ncompress/rdo_quality_loss=4.0\ncompress/normal_map=1",
}
SCENE = """[remap]

importer="scene"
type="PackedScene"

[deps]

source_file="res://assets/look/%s"

[params]

meshes/ensure_tangents=true
meshes/generate_lods=false
meshes/create_shadow_meshes=false
meshes/light_baking=0
animation/fps=30
animation/trimming=false
"""


def half(a):
    h, w = a.shape[:2]
    return a.reshape(h // 2, 2, w // 2, 2, -1).mean((1, 3))


def texture(path):
    base, kind = os.path.splitext(path)[0].rsplit("_", 1)
    im = Image.open(path)
    if kind == "col":
        im.save(base + "_col.webp", quality=90, method=6, exact=True, alpha_quality=100)
    else:
        a = half(np.asarray(im.convert("RGB"), np.float32))
        if kind == "nrm":
            v = a / 127.5 - 1
            a = (v / np.maximum(np.linalg.norm(v, axis=2, keepdims=True), 1e-4) + 1) * 127.5
        Image.fromarray((a + .5).clip(0, 255).astype(np.uint8)).save(base + f"_{kind}.jpg", quality={"nrm": 88, "orm": 82}[kind], subsampling=0, optimize=True)
    os.remove(path)
    if os.path.exists(path + ".import"):
        os.remove(path + ".import")


def model(path):
    """Weights as bytes, texture coordinates as 16 bits. Everything else is copied as it is."""
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    data = b[28 + n:]
    small = {}
    for m in j["meshes"]:
        for p in m["primitives"]:
            for k, i in p["attributes"].items():
                if k in ("WEIGHTS_0", "TEXCOORD_0") and j["accessors"][i]["componentType"] == 5126:
                    small[i] = k
    if not small:
        return
    views, blob = [], bytearray()

    def add(raw, old):
        blob.extend(b"\0" * (-len(blob) % 4))
        views.append({**{k: v for k, v in old.items() if k == "target"}, "buffer": 0, "byteOffset": len(blob), "byteLength": len(raw)})
        blob.extend(raw)
        return len(views) - 1

    for i, a in enumerate(j["accessors"]):
        v = j["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v and "sparse" not in a
        size = {5121: 1, 5123: 2, 5125: 4, 5126: 4, 5120: 1, 5122: 2}[a["componentType"]] * {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        o = v.get("byteOffset", 0) + a.pop("byteOffset", 0)
        raw = data[o:o + size * a["count"]]
        if i in small:
            f = np.frombuffer(raw, np.float32).reshape(a["count"], -1)
            if small[i] == "WEIGHTS_0":
                w = np.floor(f / f.sum(1, keepdims=True) * 255 + .5)
                w[np.arange(len(w)), w.argmax(1)] += 255 - w.sum(1)
                raw, a["componentType"] = w.astype(np.uint8).tobytes(), 5121
            else:
                if f.min() < 0 or f.max() > 1:
                    raw = None
                else:
                    raw, a["componentType"] = (f * 65535 + .5).astype(np.uint16).tobytes(), 5123
            if raw is None:
                raw = f.tobytes()
            else:
                a["normalized"] = True
                a.pop("min", None), a.pop("max", None)
        a["bufferView"] = add(raw, v)
    assert not j.get("images")
    j["bufferViews"] = views
    blob.extend(b"\0" * (-len(blob) % 4))
    j["buffers"] = [{"byteLength": len(blob)}]
    t = json.dumps(j, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(blob)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def settings(path, text):
    f = path + ".import"
    if os.path.exists(f):
        old = open(f, encoding="utf8").read()
        if all(line in old for line in text.split("[params]")[1].split()):
            return
    open(f, "w", encoding="utf8", newline="\n").write(text)


if __name__ == "__main__":
    want = sys.argv[1:]
    mine = lambda f: not want or os.path.basename(f).rsplit("_", 1)[0] in want or os.path.splitext(os.path.basename(f))[0] in want
    left = sorted(f for k in KINDS for f in glob.glob(f"{DIR}/*_{k}.png") + (glob.glob(f"{DIR}/*_{k}.webp") if k != "col" else []))
    with Pool(5) as pool:
        pool.map(texture, [f for f in left if mine(f)], 1)
    for f in sorted(glob.glob(DIR + "/*.glb")):
        if mine(f):
            model(f)
            settings(f, SCENE % os.path.basename(f))
    for f in glob.glob(DIR + "/*.webp") + glob.glob(DIR + "/*.jpg"):
        settings(f, TEXTURE % (os.path.basename(f), KINDS[os.path.splitext(f)[0][-3:]]))
    print("assets/look: %.1f MB" % (sum(os.path.getsize(f) for f in glob.glob(DIR + "/*")) / 1e6))
