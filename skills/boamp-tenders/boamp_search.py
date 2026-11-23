#!/usr/bin/env python3
"""Find open tenders in the BOAMP (public DILA API, no key) that a small software studio
could deliver: custom web/app/software development, application maintenance (TMA), AI.
Standard library only.

Usage:
  python3 -I boamp_search.py                 # open, closing in >=5 days, score>0
  python3 -I boamp_search.py --new 3         # only published in the last 3 days
  python3 -I boamp_search.py --min-days 2 --all --json
"""
import argparse, gzip, json, re, sys, urllib.parse, urllib.request
from datetime import date, datetime

API = "https://boamp-datadila.opendatasoft.com/api/explore/v2.1/catalog/datasets/boamp/records"
DESCRIPTORS = ["Site internet", "Logiciel", "Informatique (prestations de services)"]
# Strong IT phrases only: "plateforme", "portail", "développement" alone match gates, docks and
# "développement durable" (verified noise on 2026-11-16).
OBJ_TERMS = ["site internet", "site web", "application web", "application mobile", "applications web",
             "logiciel", "intelligence artificielle", "maintenance applicative", "tierce maintenance",
             "e-learning", "développement informatique", "développement web"]
# Hard excludes: hardware, licences, infra/ops, on-site IT, unrelated trades.
EXCLUDE = re.compile(r"mat[ée]riel|licence|infog[ée]rance|t[ée]l[ée]phon|fibre|copieur|imprim|serveur|r[ée]seau|"
                     r"c[âa]blage|sauvegarde|int[ée]rim|ordinateur|p[ée]riph[ée]rique|vid[ée]o ?(protection|surveillance)|"
                     r"rfid|scada|st[ée]rilisation|\bsap\b|microsoft|windows|adobe|oracle|cloud public|iaas|virtualisation|"
                     r"t[ée]l[ée]communication|travaux|fourniture et pose|simulateur|internet et interconnexion|"
                     r"acc[èe]s internet|cybers[ée]curit|chiffrement|paie\b|bureautique|ijss|portes?\b|portails? (automatique|et barri)|"
                     r"ascenseur|d[ée]veloppement durable|d[ée]chet|audits? de conformit|formation des agents|"
                     r"abonnement|veille m[ée]dia|sc[ée]nographie|asp\.net|ivalua|hr access|\bsap\b", re.I)
BUILD = re.compile(r"d[ée]velopp|conception|refonte|r[ée]alisation|cr[ée]ation|site internet|site web|application|"
                   r"plateforme|portail|tierce maintenance|maintenance (applicative|[ée]volutive|corrective)|\btma\b|"
                   r"intelligence artificielle|\bia\b|e-learning|serious game|[ée]volution", re.I)
PRODUCT = re.compile(r"acquisition|progiciel|\bsaas\b|fourniture d.une solution|mise [àa] disposition|"
                     r"solution (logicielle|de gestion|centralis)|renouvellement", re.I)


def get(params):
    req = urllib.request.Request(API + "?" + urllib.parse.urlencode(params),
                                 headers={"Accept-Encoding": "identity", "User-Agent": "boamp-search/1.0"})
    raw = urllib.request.urlopen(req, timeout=60).read()
    if raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    return json.loads(raw)


def find(o, keys):
    """First scalar under any key ending with one of `keys` (eForms or national schema)."""
    if isinstance(o, dict):
        for k, v in o.items():
            if any(k.endswith(x) for x in keys):
                if isinstance(v, dict) and "#text" in v:
                    return v["#text"]
                if isinstance(v, dict) and "valeur" in v:  # national schema: {"@devise","valeur"}
                    return v["valeur"]
                if isinstance(v, (str, int, float)):
                    return v
            r = find(v, keys)
            if r is not None:
                return r
    elif isinstance(o, list):
        for v in o:
            r = find(v, keys)
            if r is not None:
                return r
    return None


def enrich(r):
    try:
        d = json.loads(r.get("donnees") or "{}")
    except ValueError:
        d = {}
    amt = find(d, ["EstimatedOverallContractAmount", "FrameworkMaximumAmount", "valeurEstimee", "montant"])
    r["montant"] = amt
    r["duree_mois"] = find(d, ["nbMois", "DurationMeasure"])
    r["profil_acheteur"] = find(d, ["urlProfilAcheteur", "cbc:URI", "BuyerProfileURI", "urlDocConsul"])
    return r


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--min-days", type=int, default=5, help="minimum days left before the deadline")
    ap.add_argument("--new", type=int, help="only notices published in the last N days")
    ap.add_argument("--all", action="store_true", help="include score<=0 (product purchases)")
    ap.add_argument("--max-amount", type=float, default=1_000_000,
                    help="drop notices whose known estimated value is higher")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    desc = " OR ".join(f'descripteur_libelle="{x}"' for x in DESCRIPTORS)
    obj = " OR ".join(f'search(objet,"{t}")' for t in OBJ_TERMS)
    where = f'nature="APPEL_OFFRE" AND datelimitereponse>=now(days={a.min_days}) AND (({desc}) OR ({obj}))'
    if a.new:
        where += f" AND dateparution>=now(days=-{a.new})"
    sel = ("idweb,objet,nomacheteur,datelimitereponse,dateparution,famille_libelle,descripteur_libelle,"
           "code_departement,url_avis,donnees")

    rows, offset = [], 0
    while True:
        page = get({"where": where, "order_by": "datelimitereponse asc", "limit": 100, "offset": offset, "select": sel})
        rows += page.get("results", [])
        offset += 100
        if offset >= page.get("total_count", 0) or offset >= 1000:
            break

    out = []
    for r in rows:
        o = r["objet"] or ""
        if EXCLUDE.search(o):
            continue
        score = (2 if BUILD.search(o) else 0) - (2 if PRODUCT.search(o) else 0)
        if "Site internet" in (r.get("descripteur_libelle") or []):
            score += 1
        if score <= 0 and not a.all:
            continue
        r["score"] = score
        enrich(r)
        try:
            if r["montant"] is not None and float(r["montant"]) > a.max_amount:
                continue
        except ValueError:
            pass
        r["jours_restants"] = (datetime.fromisoformat(r["datelimitereponse"][:10]).date() - date.today()).days
        del r["donnees"]
        out.append(r)

    if a.json:
        json.dump(out, sys.stdout, ensure_ascii=False, indent=1)
        return
    print(f"{len(out)} notices (from {len(rows)} raw candidates)\n")
    for r in out:
        m = f"{float(r['montant']):,.0f} €" if r["montant"] and str(r["montant"]).replace('.', '').isdigit() else "—"
        print(f"[{r['score']:+d}] deadline {r['datelimitereponse'][:10]} ({r['jours_restants']}d) | {r['famille_libelle']} | {m}")
        print(f"     {o_clean(r['objet'])}")
        print(f"     {r['nomacheteur']} · dpto {','.join(r.get('code_departement') or [])} · {r['url_avis']}\n")


def o_clean(s):
    return re.sub(r"\s+", " ", s or "")[:160]


if __name__ == "__main__":
    main()
