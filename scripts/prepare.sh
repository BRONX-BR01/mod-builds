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

# 0.9.2: #[path = "../.."] fora do sunrise-client (biome_facts, mob_conversion): mesma regra do native_mixins_source.py
cat > "$root/source/packaging/android/extra_moves.py" <<'PY'
import pathlib
import re
import sys

ATTR = re.compile(r'^(\s*)#\[path\s*=\s*"([^"]*\.\.[^"]*)"\]\s*$')
MOD = re.compile(r"^\s*(pub(\([^)]*\))?\s+)?mod\s+\w+\s*;")
CHILD = re.compile(r"^\s*(pub(\([^)]*\))?\s+)?mod\s+\w+\s*;", re.M)

source = pathlib.Path(sys.argv[1]).resolve()
moves = {}
edits = []
for crate in sorted((source / "crates").iterdir()):
    src = crate / "src"
    if crate.name == "sunrise-client" or not src.is_dir():
        continue
    for file in sorted(src.rglob("*.rs")):
        lines = file.read_text(encoding="utf-8").split("\n")
        for i, line in enumerate(lines):
            m = ATTR.match(line)
            if not m:
                continue
            j = i + 1
            attrs = [line]
            while j < len(lines) and lines[j].strip().startswith(("#[", "//")):
                attrs.append(lines[j])
                j += 1
            k = i - 1
            while k >= 0 and lines[k].strip().startswith(("#[", "///")):
                attrs.append(lines[k])
                k -= 1
            if j >= len(lines) or not MOD.match(lines[j]) or any("cfg(test)" in a for a in attrs):
                continue
            target = (file.parent / m.group(2)).resolve()
            if not target.is_file() or src not in target.parents:
                continue
            if target in moves:
                sys.exit(f"extra_moves: {target.relative_to(source)} is named twice")
            if CHILD.search(target.read_text(encoding="utf-8")):
                sys.exit(f"extra_moves: {target.relative_to(source)} names modules of its own")
            new = file.parent / target.name
            if new.exists():
                sys.exit(f"extra_moves: {new.relative_to(source)} is taken")
            moves[target] = new
            edits.append((file, i, f'{m.group(1)}#[path = "{target.name}"]'))
for target, new in moves.items():
    target.rename(new)
by_file = {}
for file, i, text in edits:
    by_file.setdefault(file, []).append((i, text))
for file, changes in by_file.items():
    lines = file.read_text(encoding="utf-8").split("\n")
    for i, text in changes:
        lines[i] = text
    file.write_text("\n".join(lines), encoding="utf-8", newline="\n")
for target, new in moves.items():
    print(f"extra_moves: {target.relative_to(source)} -> {new.relative_to(source)}")
PY
python3 - "$root/source/packaging/android/native_build.sh" <<'PY2'
import sys
p = sys.argv[1]
s = open(p).read()
anchor = 'python3 "$source/packaging/android/native_mixins_source.py" "$work/source"\n'
add = 'python3 "$source/packaging/android/extra_moves.py" "$work/source"\n'
assert anchor in s, "anchor not found"
open(p, "w").write(s.replace(anchor, anchor + add))
PY2

# 0.9.2: o jogo vive em sunrise-client/src/cut_layout/; o native_mod_adapt.py nao procura la
python3 - "$root/source/packaging/android/native_mod_adapt.py" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '"crates/sunrise-client-input/src/")'
assert s.count(old) == 1, "FOLDERS anchor not found"
open(p, "w").write(s.replace(old, '"crates/sunrise-client-input/src/", "crates/sunrise-client/src/cut_layout/")'))
PY
