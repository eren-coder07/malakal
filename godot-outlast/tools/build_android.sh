#!/usr/bin/env bash
# Builds a phone-sized Android APK from a temporary copy of the project (the desktop project keeps
# its full-resolution textures).  Needs: Godot 4.3 + Android export templates, Android SDK
# (build-tools 34, platform 34), JDK 17+, and editor settings pointing at them (see README).
# Usage: tools/build_android.sh /path/to/godot out.apk
set -euo pipefail
GODOT=${1:?path to godot 4.3 binary}
OUT=${2:-build/hollowbrook.apk}
SRC=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK_DIR:-$(mktemp -d)/game}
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
# phone-cheap surface materials: one albedo sample, no normal/roughness maps, no triplanar, no specular
python3 - "$WORK" <<'PY'
import os,re,sys
root=os.path.join(sys.argv[1],"materials")
scales={"wall":(2,2),"rusty_metal":(1,1),"ground":(10,10),"asphalt":(3,2),"brick":(6,3),"roof":(6,3),"gravel":(2,16),"wood":(1,1),"stone":(2,2),"metal_dark":(1,1)}
for f in os.listdir(root):
    if not f.endswith(".tres"): continue
    name=f[:-5]; p=os.path.join(root,f); s=open(p).read()
    if "albedo_texture" not in s: continue
    tri="uv1_triplanar = true" in s
    s=re.sub(r"roughness_texture = .*\n","",s)
    s=re.sub(r"normal_texture = .*\n","",s)
    s=re.sub(r"normal_enabled = true\n","",s)
    s=re.sub(r"uv1_world_triplanar = true\n","",s)
    s=re.sub(r"uv1_triplanar = true\n","",s)
    if tri and name in scales:
        a,b=scales[name]
        s=re.sub(r"uv1_scale = .*\n","uv1_scale = Vector3(%s, %s, 1)\n"%(a,b),s)
    s=s.rstrip("\n")+"\nroughness = 0.9\ndiffuse_mode = 1\nspecular_mode = 2\n"
    open(p,"w").write(s)
print("simplified materials")
PY
# heavy Poly Haven props -> phone triangle budgets (glTF post-import hook), then the enemy meshes
python3 - "$WORK" <<'PY'
import os,re,sys
root=os.path.join(sys.argv[1],"assets","models")
n=0
for dp,_,fs in os.walk(root):
    for f in fs:
        if f.endswith(".gltf.import"):
            p=os.path.join(dp,f); s=open(p).read()
            s=re.sub(r'import_script/path=".*"','import_script/path="res://tools/decimate_post.gd"',s)
            open(p,"w").write(s); n+=1
print("decimation hook set on",n,"models")
PY
cd "$WORK"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --script res://tools/decimate_res.gd 2>&1 | grep decimated || true
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
if [ -n "${SKIP_EXPORT:-}" ]; then echo "WORK=$WORK"; exit 0; fi
mkdir -p "$(dirname "$SRC/$OUT")"
"$GODOT" --headless --path . --export-release "Android" "$SRC/$OUT" 2>&1 | grep -E "ERROR|export: (step 10|end)|Signed|Verifying" || true
ls -la "$SRC/$OUT"
