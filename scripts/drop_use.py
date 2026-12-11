import re
import sys

p = sys.argv[1]
s = open(p, encoding="utf-8").read()
parts = re.split(r'(?m)^(?=\[\[injection\]\][ \t]*$)', s)
keep = []
dropped = 0
for part in parts:
    if part.startswith("[[injection]]") and re.search(r'(?m)^id\s*=\s*"use"\s*$', part):
        dropped += 1
        continue
    keep.append(part)
if dropped != 1:
    sys.exit("drop_use: expected 1 use block, found %d" % dropped)
open(p, "w", encoding="utf-8").write("".join(keep))
print("drop_use: removed the use injection")
