import json, sys
def load(p):
    return [r for r in (json.loads(l) for l in open(p)) if r.get("phase") == "single"]
a, b = load(sys.argv[1]), load(sys.argv[2])
same = sum(1 for x, y in zip(a, b) if x.get("text") == y.get("text"))
print(f"PARITY: {same}/{len(b)} exact bit-identical")
for i, (x, y) in enumerate(zip(a, b)):
    wl = x["workload"]
    da, db = x.get("decode_tok_s", 0.0), y.get("decode_tok_s", 0.0)
    m = x.get("text") == y.get("text")
    print(f"  [{i}] {wl:10s}: {da:6.2f} vs {db:6.2f} tok/s  match={m}")
