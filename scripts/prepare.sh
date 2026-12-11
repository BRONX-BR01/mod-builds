#!/usr/bin/env bash
# What every job needs first: the version's commit, its source as the sandbox expects it, and the build
# scripts. The sandbox's paths are the build cache's, so they never change: ~/modbuild, ~/android, ~/.rustup.
set -euo pipefail

COMMIT=$(python3 - <<'EOF'
import json, os, sys
versions = json.load(open("versions.json"))
version = os.environ["VERSION"]
if version not in versions:
    sys.exit(f"No commit for version {version!r} in versions.json")
print(versions[version])
EOF
)
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "Not a commit: $COMMIT"; exit 1; }
echo "COMMIT=$COMMIT" >> "$GITHUB_ENV"

mkdir -p tools
for name in mod_build_sandbox.sh mod_build_server.py mod_build_once.py; do
  curl -fsS --retry 5 -o "tools/$name" \
    "https://raw.githubusercontent.com/BRONX-BR01/starling/$COMMIT/packaging/android/$name"
done

root=$HOME/modbuild
mkdir -p "$root/jobs" "$root/base"
git init -q "$root/source"
git -C "$root/source" fetch -q --depth 1 https://github.com/BRONX-BR01/starling "$COMMIT"
git -C "$root/source" checkout -q --detach FETCH_HEAD

# What the build reads when it starts, in the sandbox's home.
cat > "$HOME/.profile" <<'EOF'
export ANDROID_HOME=$HOME/android
EOF

# 0.9.2: native_build.sh exige uma linha que o lib.rs nao tem mais
sed -i '/^grep -qxF "\$lib_attr"/,/no longer has/d' "$root/source/packaging/android/native_build.sh"

# 0.9.2: o ROOTS do native_mod_adapt.py cita o crate sunrise-client-core, que nao existe neste commit
sed -i '/^    "sunrise_client_core": /d' "$root/source/packaging/android/native_mod_adapt.py"

# 0.9.2: o telemetry.rs inclui benchmark_retention.rs que o native_mixins_source.py move para cut_layout/
python3 - "$root/source/packaging/android/native_build.sh" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = 'python3 "$source/packaging/android/native_mixins_source.py" "$work/source"\n'
add = r'''sed -i 's|#\[path = "benchmark_retention.rs"\]|#[path = "cut_layout/benchmark_retention.rs"]|' "$work/source/crates/sunrise-client/src/telemetry.rs"''' + "\n"
assert anchor in s, "anchor not found"
open(p, "w").write(s.replace(anchor, anchor + add))
PY
