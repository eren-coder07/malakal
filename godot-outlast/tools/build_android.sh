#!/usr/bin/env bash
# Builds a phone-sized Android APK from a temporary copy of the project (the desktop project keeps
# its full-resolution textures).  Needs: Godot 4.3 + Android export templates, Android SDK
# (build-tools 34, platform 34), JDK 17+, and editor settings pointing at them (see README).
# Usage: tools/build_android.sh /path/to/godot out.apk
set -euo pipefail
GODOT=${1:?path to godot 4.3 binary}
OUT=${2:-build/hollowbrook.apk}
SRC=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)/game
mkdir -p "$WORK"
rsync -a --exclude .godot --exclude build --exclude screenshots --exclude .git "$SRC"/ "$WORK"/
python3 - "$WORK" <<'PY'
import os,re,sys
root=sys.argv[1]
def limit_for(rel):
    if rel.startswith("assets/ui/"): return 1024
    if rel.startswith("assets/chars/miles/") or rel.startswith("assets/chars/jeep/"): return 1024
    if rel.startswith("assets/chars/"): return 512
    if rel.startswith("assets/tex/") or "/textures/" in rel: return 512
    return 0
n=0
for dp,_,fs in os.walk(os.path.join(root,"assets")):
    for f in fs:
        if f.endswith(".import") and f[:-7].rsplit(".",1)[-1].lower() in ("png","jpg","jpeg","webp"):
            p=os.path.join(dp,f); rel=os.path.relpath(p,root)
            lim=limit_for(rel)
            if not lim: continue
            s=open(p).read()
            if "process/size_limit=" in s:
                s=re.sub(r"process/size_limit=\d+","process/size_limit=%d"%lim,s)
                open(p,"w").write(s); n+=1
print("texture size limits applied to",n,"files")
PY
cd "$WORK"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p "$(dirname "$SRC/$OUT")"
"$GODOT" --headless --path . --export-release "Android" "$SRC/$OUT" 2>&1 | grep -E "ERROR|export: (step 10|end)|Signed|Verifying" || true
ls -la "$SRC/$OUT"
