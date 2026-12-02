#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
REPO_RAW_BASE="https://raw.githubusercontent.com/Rhadepakreth/Petalo-Y-Campana-Updates/main/updates"
CHUNK_BYTES=$((40 * 1024 * 1024))

VERSION=$(grep -E 'const VERSION :=' "$PROJECT_DIR/scripts/san_luto_build_info.gd" | sed -E 's/.*"([^"]+)".*/\1/')
BUILD_NUMBER=$(grep -E 'const BUILD_NUMBER :=' "$PROJECT_DIR/scripts/san_luto_build_info.gd" | sed -E 's/.*:= ([0-9]+).*/\1/')
ENGINE_VER=$("$GODOT_BIN" --version | awk -F'.' '{print $1"."$2"."$3}')

echo "=== Pétalo y Campana — Build Production v${VERSION} (build ${BUILD_NUMBER} · Godot ${ENGINE_VER}) ==="

mkdir -p "$PROJECT_DIR/builds/mac_full" \
         "$PROJECT_DIR/builds/pc_full" \
         "$PROJECT_DIR/builds/mac_beta" \
         "$PROJECT_DIR/builds/pc_beta" \
         "$PROJECT_DIR/updates"

rm -rf "$PROJECT_DIR/builds/mac_full/"* \
       "$PROJECT_DIR/builds/pc_full/"* \
       "$PROJECT_DIR/builds/mac_beta/"* \
       "$PROJECT_DIR/builds/pc_beta/"* \
       "$PROJECT_DIR/updates/patch_"*

echo "[1/6] Rafraîchissement des ressources et classes..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --import --quit

echo "[2/6] Export macOS Complet..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "macOS Complet" "$PROJECT_DIR/builds/mac_full/PetaloYCampana.app"
xattr -cr "$PROJECT_DIR/builds/mac_full/PetaloYCampana.app" 2>/dev/null || true

echo "[3/6] Export Windows PC Complet..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "Windows Desktop Complet" "$PROJECT_DIR/builds/pc_full/PetaloYCampana.exe"

echo "[4/6] Export macOS Bêta (création de salon désactivée)..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "macOS Beta" "$PROJECT_DIR/builds/mac_beta/PetaloYCampana-Beta.app"
xattr -cr "$PROJECT_DIR/builds/mac_beta/PetaloYCampana-Beta.app" 2>/dev/null || true

echo "[5/6] Export Windows PC Bêta (création de salon désactivée)..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "Windows Desktop Beta" "$PROJECT_DIR/builds/pc_beta/PetaloYCampana-Beta.exe"

echo "[6/6] Empaquetage des archives .zip et génération des packs & manifeste d'auto-update..."
rm -f "$PROJECT_DIR/builds/PetaloYCampana-"*.zip
ditto -c -k --sequesterRsrc --keepParent "$PROJECT_DIR/builds/mac_full/PetaloYCampana.app" "$PROJECT_DIR/builds/PetaloYCampana-macOS-Complet.zip"
ditto -c -k --sequesterRsrc --keepParent "$PROJECT_DIR/builds/mac_beta/PetaloYCampana-Beta.app" "$PROJECT_DIR/builds/PetaloYCampana-macOS-Beta.zip"
(cd "$PROJECT_DIR/builds/pc_full" && zip -r -q "$PROJECT_DIR/builds/PetaloYCampana-Windows-Complet.zip" .)
(cd "$PROJECT_DIR/builds/pc_beta" && zip -r -q "$PROJECT_DIR/builds/PetaloYCampana-Windows-Beta.zip" .)

FULL_PCK="$PROJECT_DIR/builds/pc_full/PetaloYCampana.pck"
BETA_PCK="$PROJECT_DIR/builds/pc_beta/PetaloYCampana-Beta.pck"

python3 - "$FULL_PCK" "$BETA_PCK" "$PROJECT_DIR/updates" "$REPO_RAW_BASE" "$VERSION" "$BUILD_NUMBER" "$ENGINE_VER" "$CHUNK_BYTES" <<'PYEOF'
import hashlib, json, os, shutil, sys

full_pck, beta_pck, updates_dir, repo_raw_base, version, build_num, engine_ver, chunk_bytes = sys.argv[1:]
build_num = int(build_num)
chunk_bytes = int(chunk_bytes)

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(1024 * 1024)
            if not b:
                break
            h.update(b)
    return h.hexdigest()

def prepare_channel(pck_path, channel):
    sha = sha256_file(pck_path)
    size = os.path.getsize(pck_path)
    entry = {
        "version": version,
        "build_number": build_num,
        "engine_version": engine_ver,
        "binary_update": False,
        "pck_size": size,
        "pck_sha256": sha,
        "release_notes": f"Version {version} (build {build_num}) — San Luto, chat vocal 16 kHz, salons publics/privés et église paroissiale enrichie."
    }
    if size <= chunk_bytes:
        out_name = f"patch_{channel}.pck"
        shutil.copy2(pck_path, os.path.join(updates_dir, out_name))
        entry["pck_url"] = f"{repo_raw_base}/{out_name}"
        entry["pck_chunks"] = []
    else:
        chunks = []
        with open(pck_path, "rb") as src:
            idx = 0
            while True:
                buf = src.read(chunk_bytes)
                if not buf:
                    break
                part_name = f"patch_{channel}.pck.part{idx:02d}"
                with open(os.path.join(updates_dir, part_name), "wb") as dst:
                    dst.write(buf)
                chunks.append(f"{repo_raw_base}/{part_name}")
                idx += 1
        entry["pck_chunks"] = chunks
    return entry

manifest = {
    "schema_version": 1,
    "repository": "https://github.com/Rhadepakreth/Petalo-Y-Campana-Updates",
    "channels": {
        "full": prepare_channel(full_pck, "full"),
        "beta": prepare_channel(beta_pck, "beta")
    }
}

with open(os.path.join(updates_dir, "manifest.json"), "w", encoding="utf-8") as mf:
    json.dump(manifest, mf, indent=2, ensure_ascii=False)
    mf.write("\n")

print(json.dumps(manifest, indent=2, ensure_ascii=False))
PYEOF

echo "=== Builds générés dans $PROJECT_DIR/builds ==="
ls -lh "$PROJECT_DIR/builds/"
echo "=== Fichiers auto-update dans $PROJECT_DIR/updates ==="
ls -lh "$PROJECT_DIR/updates/"
