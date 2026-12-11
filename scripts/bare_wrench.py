import pathlib
import sys
import tomllib

# 0.9.2: o wrench mira hooks (native_mods, native_settings, ...) que este commit nao tem mais.
# Para aquecer o cache basta um mod que o horizon-mixins aceite: o mesmo [mod] e um modulo vazio.
toml_path = pathlib.Path(sys.argv[1])
folder = toml_path.parent
text = toml_path.read_text(encoding="utf-8")
cut = text.find("\n[[")
head = text if cut < 0 else text[: cut + 1]
head = head.rstrip("\n") + "\n"
tail = '''
[[module]]
id = "warm"
file = "crates/sunrise-client/src/game.rs"
name = "warm_cache"
source = "warm.rs"
'''
for rs in folder.glob("*.rs"):
    rs.unlink()
(folder / "warm.rs").write_text("#[allow(dead_code)]\npub fn warm() {}\n", encoding="utf-8")
toml_path.write_text(head + tail, encoding="utf-8")
parsed = tomllib.loads(toml_path.read_text(encoding="utf-8"))
if parsed["mod"]["id"] != "wrench" or len(parsed["module"]) != 1 or "injection" in parsed:
    sys.exit("bare_wrench: unexpected result")
print("bare_wrench: wrench is now an empty warm-up module")
