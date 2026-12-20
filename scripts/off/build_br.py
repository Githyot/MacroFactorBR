#!/usr/bin/env python3
"""Recorta os produtos vendidos no Brasil da exportação CSV do Open Food Facts.

Lê o CSV (gzip) pela entrada padrão e grava off-br.tsv: um produto por linha, só com
código de barras, nome, marca, porção e os nutrientes por 100 g que o app usa.
Ordem: mais escaneados primeiro (a busca do app usa isso para ranquear).

Dados: Open Food Facts (https://world.openfoodfacts.org), licença ODbL 1.0.
"""
import csv, gzip, io, sys

csv.field_size_limit(1 << 30)

# coluna do CSV -> fator para a unidade do app (g, mg ou µg como no Nutrients do app)
NUTS = [
    ("energy-kcal_100g", 1), ("proteins_100g", 1), ("carbohydrates_100g", 1), ("sugars_100g", 1),
    ("added-sugars_100g", 1), ("fat_100g", 1), ("saturated-fat_100g", 1), ("trans-fat_100g", 1),
    ("fiber_100g", 1), ("sodium_100g", 1000),
]
# Vitaminas, minerais e ômegas (opcionais no rótulo brasileiro; vêm quando o produto informa).
# Colunas novas vão no fim do arquivo com o nome da chave do app: quem lê pelo cabeçalho continua funcionando.
MICROS = [
    ("calcium_100g", "calcium", 1000),
    ("iron_100g", "iron", 1000),
    ("potassium_100g", "potassium", 1000),
    ("magnesium_100g", "magnesium", 1000),
    ("zinc_100g", "zinc", 1000),
    ("vitamin-a_100g", "vitaminA", 1000000),
    ("vitamin-c_100g", "vitaminC", 1000),
    ("vitamin-d_100g", "vitaminD", 1000000),
    ("vitamin-b12_100g", "vitaminB12", 1000000),
    ("cholesterol_100g", "cholesterol", 1000),
    ("phosphorus_100g", "phosphorus", 1000),
    ("copper_100g", "copper", 1000),
    ("manganese_100g", "manganese", 1000),
    ("selenium_100g", "selenium", 1000000),
    ("iodine_100g", "iodine", 1000000),
    ("vitamin-e_100g", "vitaminE", 1000),
    ("vitamin-k_100g", "vitaminK", 1000000),
    ("vitamin-b1_100g", "thiamin", 1000),
    ("vitamin-b2_100g", "riboflavin", 1000),
    ("vitamin-pp_100g", "niacin", 1000),
    ("pantothenic-acid_100g", "pantothenicAcid", 1000),
    ("vitamin-b6_100g", "vitaminB6", 1000),
    ("vitamin-b9_100g", "folate", 1000000),
    ("biotin_100g", "biotin", 1000000),
    ("omega-3-fat_100g", "omega3", 1),
    ("omega-6-fat_100g", "omega6", 1),
]
# EPA + DHA somados (o Open Food Facts traz separados).
EPA_DHA = ("eicosapentaenoic-acid_100g", "docosahexaenoic-acid_100g")
HEADER = ["code", "name", "brand", "serving", "serving_g", "kcal", "protein", "carbs", "sugars",
          "added_sugars", "fat", "sat_fat", "trans_fat", "fiber", "sodium_mg"] + [k for _, k, _ in MICROS] + ["epaDha"]


def num(s):
    if not s:
        return None
    try:
        v = float(s)
    except ValueError:
        return None
    if v != v or v < 0 or v > 100000:
        return None
    return v


def fmt(v):
    if v is None:
        return ""
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return s or "0"


def clean(s):
    return " ".join((s or "").replace("\t", " ").split())


def main(src, out):
    reader = csv.reader(io.TextIOWrapper(gzip.open(src, "rb") if src != "-" else sys.stdin.buffer, encoding="utf-8", errors="replace"), delimiter="\t", quoting=csv.QUOTE_NONE)
    head = next(reader)
    ix = {k: i for i, k in enumerate(head)}
    need = ["code", "product_name", "brands", "countries_tags", "serving_size", "serving_quantity", "unique_scans_n"] + [k for k, _ in NUTS] + [c for c, _, _ in MICROS] + list(EPA_DHA)
    missing = [k for k in need if k not in ix]
    if missing:
        print("colunas ausentes:", missing, file=sys.stderr)
    g = lambda row, k: row[ix[k]] if k in ix and ix[k] < len(row) else ""
    rows, total = [], 0
    seen = set()
    for row in reader:
        total += 1
        if "en:brazil" not in g(row, "countries_tags"):
            continue
        code = g(row, "code").strip()
        name = clean(g(row, "product_name"))
        if not code or not code.isdigit() or not name or code in seen:
            continue
        vals = [num(g(row, k)) for k, _ in NUTS]
        if vals[1] is None and vals[2] is None and vals[5] is None:
            continue
        if vals[0] is None and "energy_100g" in ix:
            kj = num(g(row, "energy_100g"))
            if kj is not None:
                vals[0] = kj / 4.184
        seen.add(code)
        vals = [None if v is None else v * f for v, (_, f) in zip(vals, NUTS)]
        brand = clean(g(row, "brands").split(",")[0])
        scans = num(g(row, "unique_scans_n")) or 0
        micros = [num(g(row, c)) for c, _, _ in MICROS]
        micros = [None if v is None else v * f for v, (_, _, f) in zip(micros, MICROS)]
        epa, dha = (num(g(row, c)) for c in EPA_DHA)
        epa_dha = None if epa is None and dha is None else (epa or 0) + (dha or 0)
        rows.append((scans, [code, name[:120], brand[:60], clean(g(row, "serving_size"))[:40], fmt(num(g(row, "serving_quantity")))]
                     + [fmt(v) for v in vals] + [fmt(v) for v in micros] + [fmt(epa_dha)]))
    rows.sort(key=lambda r: -r[0])
    with open(out, "w", encoding="utf-8") as f:
        f.write("\t".join(HEADER) + "\n")
        for _, r in rows:
            f.write("\t".join(r) + "\n")
    print(f"linhas lidas: {total}; produtos do Brasil com macros: {len(rows)}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
