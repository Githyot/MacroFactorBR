G = {}
def _sec(t):
    setup, steps, mistakes, tip = t
    d = {"setup": setup, "steps": steps}
    if mistakes: d["mistakes"] = mistakes
    if tip: d["tip"] = tip
    return d
def E(i, edb, pt, en):
    assert i not in G, i
    G[i] = {"edb": edb, "pt": _sec(pt), "en": _sec(en)}
