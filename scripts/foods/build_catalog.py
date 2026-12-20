#!/usr/bin/env python3
"""Monta a base de alimentos do HeavyFactor (tabela public.food_catalog do Supabase).

Junta três fontes num arquivo JSONL (um alimento por linha, no formato da tabela):
  - TACO (alimentos comuns): apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/taco.json
  - Open Food Facts, produtos do Brasil: off-br.tsv(.gz) gerado por scripts/off/build_br.py
    (dados © Open Food Facts contributors, ODbL 1.0)
  - Rótulos conferidos à mão: scripts/foods/heavyfactor.csv

Os produtos do Open Food Facts passam por uma limpeza: precisam ter kcal, proteína, carboidrato e
gordura; nada acima de 100 g por 100 g; kcal perto da conta 4/4/9 (senão o rótulo foi digitado
errado); nome em maiúsculas vira normal; um produto por código de barras.

Uso: build_catalog.py --taco taco.json --off off-br.tsv.gz --curated heavyfactor.csv --out catalog.jsonl
"""
import argparse, csv, gzip, io, json, re, sys

OFF_NUTS = [  # coluna do off-br.tsv -> chave do Nutrients do app (já nas unidades do app)
    ("kcal", "kcal"), ("protein", "protein"), ("carbs", "carbs"), ("sugars", "sugars"),
    ("added_sugars", "addedSugars"), ("fat", "fat"), ("sat_fat", "saturatedFat"),
    ("trans_fat", "transFat"), ("fiber", "fiber"), ("sodium_mg", "sodium"),
]
# Micronutrientes e ômegas do off-br.tsv (colunas com o nome da chave do app, já na unidade do app).
OFF_MICROS = ['calcium', 'iron', 'potassium', 'magnesium', 'zinc', 'vitaminA', 'vitaminC', 'vitaminD', 'vitaminB12', 'cholesterol', 'phosphorus', 'copper', 'manganese', 'selenium', 'iodine', 'vitaminE', 'vitaminK', 'thiamin', 'riboflavin', 'niacin', 'pantothenicAcid', 'vitaminB6', 'folate', 'biotin', 'omega3', 'omega6', 'epaDha']
# Valor acima disto por 100 g é erro de digitação no rótulo: descarta só o campo.
UNIT_CAP = {"g": 100, "mg": 20000, "µg": 200000}
MICRO_UNIT = {k: ("g" if k in ("omega3", "omega6", "epaDha") else "µg" if k in ("vitaminA", "vitaminD", "vitaminB12", "selenium",
              "iodine", "vitaminK", "folate", "biotin") else "mg") for k in OFF_MICROS}
CURATED_NUTS = ["kcal", "protein", "carbs", "sugars", "addedSugars", "fat", "saturatedFat", "transFat",
                "fiber", "sodium", "calcium", "iron", "potassium", "cholesterol"]
REQUIRED = ("kcal", "protein", "carbs", "fat")


def num(s):
    if s is None or s == "":
        return None
    try:
        v = float(str(s).replace(",", "."))
    except ValueError:
        return None
    return v if v == v and v >= 0 else None


def rnd(v):
    return round(v, 2) if v < 100 else round(v, 1)


def clean(s):
    return " ".join((s or "").replace("\t", " ").split())


def nice_case(s):
    """'BISCOITO RECHEADO CHOCOLATE' -> 'Biscoito recheado chocolate' (mantém siglas curtas)."""
    letters = [c for c in s if c.isalpha()]
    if len(letters) < 4 or any(c.islower() for c in letters):
        return s
    return s.lower().capitalize()


def nice_brand(s):
    s = clean(s)
    letters = [c for c in s if c.isalpha()]
    if len(letters) > 4 and not any(c.islower() for c in letters):
        return s.title()
    return s


def macro_problem(n):
    """Motivo para descartar um alimento com valores impossíveis, ou None se estiver ok."""
    for k in REQUIRED:
        if n.get(k) is None:
            return f"sem {k}"
    if n["kcal"] > 950:
        return "kcal acima de 950"
    for k in ("protein", "carbs", "fat", "fiber", "sugars", "saturatedFat"):
        if (n.get(k) or 0) > 100:
            return f"{k} acima de 100 g"
    if n["protein"] + n["carbs"] + n["fat"] > 102:
        return "macros somam mais de 100 g"
    est = 4 * n["protein"] + 4 * n["carbs"] + 9 * n["fat"]
    if abs(n["kcal"] - est) > max(30, 0.25 * max(n["kcal"], est)):
        return "kcal não batem com os macros"
    return None


def tidy(n):
    """Corrige incoerências pequenas em campos opcionais (descarta o campo, não o alimento)."""
    if n.get("sugars") is not None and n["sugars"] > n["carbs"] + 0.5:
        n.pop("sugars")
    if n.get("addedSugars") is not None and n["addedSugars"] > max(n.get("sugars") or n["carbs"], n["carbs"]) + 0.5:
        n.pop("addedSugars")
    for k in ("saturatedFat", "transFat"):
        if n.get(k) is not None and n[k] > n["fat"] + 0.5:
            n.pop(k)
    return {k: rnd(v) for k, v in n.items() if v is not None}


LIQUID = re.compile(r"\d\s*(ml|l)\b", re.I)


def row(id_, source, name, per100g, barcode=None, brand=None, category=None, serving_g=None, serving_desc=None,
        liquid=False, popularity=0):
    out = {"id": id_, "source": source, "barcode": barcode or None, "name": name[:160], "brand": (brand or None) and brand[:80],
           "category": (category or None) and category[:80], "per100g": per100g, "serving_grams": None,
           "serving_description": None, "liquid": bool(liquid), "popularity": int(popularity)}
    if serving_g and 0 < serving_g < 5000:
        out["serving_grams"] = rnd(serving_g)
        out["serving_description"] = (serving_desc or f"{rnd(serving_g):g} {'ml' if liquid else 'g'}")[:60]
    return out


def load_taco(path):
    with open(path, encoding="utf-8") as f:
        foods = json.load(f)
    out = []
    for f in foods:
        # Só a TACO de verdade: as médias de mercado (generico-*) e os pratos são estimativas do app.
        if not f["id"].startswith("taco-"):
            continue
        n = {k: v for k, v in f["per100g"].items() if isinstance(v, (int, float))}
        out.append(row(f["id"], "taco", f["name"], {k: rnd(v) for k, v in n.items()}, category=f.get("category"),
                       liquid=bool(re.search(r"\b(leite|suco|bebida|refrigerante|caldo|água|agua|café|cafe)\b", f["name"], re.I))))
    return out


def open_text(path):
    raw = open(path, "rb")
    return io.TextIOWrapper(gzip.open(raw) if path.endswith(".gz") else raw, encoding="utf-8", errors="replace")


def load_off(path, stats):
    reader = csv.DictReader(open_text(path), delimiter="\t", quoting=csv.QUOTE_NONE)
    rows, seen = [], set()
    for r in reader:
        code = (r.get("code") or "").strip()
        if not re.fullmatch(r"\d{8,14}", code):
            stats["código inválido"] = stats.get("código inválido", 0) + 1
            continue
        key = code.lstrip("0")
        if key in seen:
            stats["código repetido"] = stats.get("código repetido", 0) + 1
            continue
        name = nice_case(clean(r.get("name")))
        if len(name) < 2 or not any(c.isalpha() for c in name):
            stats["sem nome"] = stats.get("sem nome", 0) + 1
            continue
        n = {dst: num(r.get(src)) for src, dst in OFF_NUTS}
        for k in OFF_MICROS:
            v = num(r.get(k))
            if v is not None and v <= UNIT_CAP[MICRO_UNIT[k]]:
                n[k] = v
        problem = macro_problem(n)
        if problem:
            stats[problem] = stats.get(problem, 0) + 1
            continue
        seen.add(key)
        serving = clean(r.get("serving"))
        rows.append(row(f"off-{code}", "off", name, tidy(n), barcode=code, brand=nice_brand(r.get("brand")),
                        serving_g=num(r.get("serving_g")), serving_desc=serving or None,
                        liquid=bool(LIQUID.search(serving)) or bool(re.search(r"\d\s*ml\b", name, re.I))))
    # O arquivo vem do mais escaneado para o menos: a posição vira popularidade.
    total = len(rows)
    for i, r in enumerate(rows):
        r["popularity"] = total - i
    return rows


def load_curated(path, stats):
    out = []
    with open(path, encoding="utf-8") as f:
        for r in csv.DictReader(f):
            slug = clean(r["id"])
            if not re.fullmatch(r"[a-z0-9-]{2,40}", slug):
                raise SystemExit(f"heavyfactor.csv: id inválido {slug!r}")
            if not clean(r.get("fonte")):
                raise SystemExit(f"heavyfactor.csv: {slug} sem fonte (link do rótulo ou do fabricante)")
            n = {k: num(r.get(k)) for k in CURATED_NUTS}
            problem = macro_problem(n)
            if problem:
                raise SystemExit(f"heavyfactor.csv: {slug}: {problem}")
            code = clean(r.get("barcode"))
            if code and not re.fullmatch(r"\d{8,14}", code):
                raise SystemExit(f"heavyfactor.csv: {slug}: código de barras inválido")
            out.append(row(f"hf-{slug}", "heavyfactor", clean(r["name"]), tidy(n), barcode=code or None,
                           brand=clean(r.get("brand")) or None, category=clean(r.get("category")) or None,
                           serving_g=num(r.get("serving_grams")), serving_desc=clean(r.get("serving_description")) or None,
                           liquid=clean(r.get("liquid")).lower() in ("1", "sim", "true"), popularity=2_000_000))
    stats["rótulos conferidos"] = len(out)
    return out


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--taco", required=True)
    ap.add_argument("--off")
    ap.add_argument("--curated")
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    stats = {}
    taco = load_taco(a.taco)
    curated = load_curated(a.curated, stats) if a.curated else []
    off = load_off(a.off, stats) if a.off else []
    # Um rótulo conferido à mão vale mais que o mesmo código no Open Food Facts.
    hand_codes = {r["barcode"].lstrip("0") for r in curated if r["barcode"]}
    off = [r for r in off if r["barcode"].lstrip("0") not in hand_codes]
    rows = taco + curated + off
    with open(a.out, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"TACO: {len(taco)} · rótulos conferidos: {len(curated)} · Open Food Facts: {len(off)} · total: {len(rows)}")
    for k, v in sorted(stats.items(), key=lambda kv: -kv[1]):
        print(f"  {k}: {v}")
    return rows


if __name__ == "__main__":
    main()
