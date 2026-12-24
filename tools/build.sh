#!/bin/bash
# Builds the game into build/ (git-ignored). Needs Godot 4.8 with its export templates, and Python 3.
#   tools/build.sh                 everything
#   tools/build.sh web             build/RTSRougue.html (one self-contained file) and build/web/
#   tools/build.sh windows linux   build/RTSRougue-windows.zip, build/RTSRougue-linux.zip
# Set GODOT if Godot is not on the PATH, for example: GODOT=/opt/godot/godot tools/build.sh
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-}"
if [ -z "$GODOT" ]; then
	for g in godot godot4 /opt/godot/godot; do
		if command -v "$g" >/dev/null; then GODOT="$g"; break; fi
	done
fi
[ -n "$GODOT" ] || { echo "Godot not found. Set GODOT to its path." >&2; exit 1; }

mkdir -p build
touch build/.gdignore   # stops Godot importing the build's own files
LOG=build/build.log
: > "$LOG"

# Runs Godot, keeps its output in the log, and stops the build on any script or export error.
run_godot() {
	local out=build/step.log
	if ! "$GODOT" --headless --path . "$@" >"$out" 2>&1; then
		cat "$out" >&2
		echo "Godot failed: $*" >&2
		exit 1
	fi
	cat "$out" >>"$LOG"
	if grep -qE 'SCRIPT ERROR|Parse Error|Failed to load script|export failed|Cannot export' "$out"; then
		cat "$out" >&2
		echo "Godot reported errors: $*" >&2
		exit 1
	fi
	rm -f "$out"
}

export_preset() {   # preset name, folder, file
	rm -rf "build/$2"
	mkdir -p "build/$2"
	run_godot --export-release "$1" "build/$2/$3"
	[ -s "build/$2/$3" ] || { echo "Export made no file: build/$2/$3" >&2; exit 1; }
}

zip_folder() {   # folder, zip name; keeps the Linux "executable" bit
	cp assets/fonts/ChakraPetch-OFL.txt "build/$1/"
	python3 - "build/$1" "build/$2" <<'PY'
import os, sys, zipfile
src, out = sys.argv[1:]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for name in sorted(os.listdir(src)):
        z.write(os.path.join(src, name), "RTSRougue/" + name)
PY
}

[ $# -gt 0 ] || set -- web windows linux
for t in "$@"; do
	case "$t" in web|windows|linux) ;; *) echo "Unknown target: $t (use web, windows or linux)" >&2; exit 1 ;; esac
done

# Tells downloads apart, so that friends with different ones hear about it (scripts/net/net.gd)
ID_FILE=scripts/net/build_id.gd
trap 'rm -f "$ID_FILE" "$ID_FILE.uid"' EXIT
ID="$(git rev-parse --short=10 HEAD 2>/dev/null || date +%s)"
[ -z "$(git status --porcelain 2>/dev/null)" ] || ID="$ID-$({ git status --porcelain; git diff HEAD; } | git hash-object --stdin | cut -c1-8)"
printf 'const ID := "%s"\n' "$ID" > "$ID_FILE"

echo "Importing assets"
# The first import of a clean checkout can complain about classes it has not indexed yet, so only its exit code counts.
"$GODOT" --headless --path . --import >>"$LOG" 2>&1 || { tail -40 "$LOG" >&2; exit 1; }

for t in "$@"; do
	echo "Building $t"
	case "$t" in
		web)
			export_preset Web web index.html
			python3 tools/make_single_html.py build/web build/RTSRougue.html ;;
		windows)
			export_preset Windows windows RTSRougue.exe
			zip_folder windows RTSRougue-windows.zip ;;
		linux)
			export_preset Linux linux RTSRougue.x86_64
			chmod +x build/linux/RTSRougue.x86_64
			zip_folder linux RTSRougue-linux.zip ;;
	esac
done

echo "Done:"
ls -l build/*.html build/*.zip 2>/dev/null || true
