---
name: boamp-tenders
description: Find open French public tenders (BOAMP) that a small software studio could bid on — custom web/app/software development, application maintenance (TMA), AI integration — and triage them for eligibility. Use when the user asks for "tenders", "appels d'offres", "marchés publics", "BOAMP" or new public-sector opportunities in France.
---

# French public tenders (BOAMP) → shortlist

## 0. Bidder profile (fill this in once)

The triage depends on who is bidding. Before the first run, fill in:

- **Company:** legal form, creation date, number of closed financial years
- **Scope we can deliver:** for example websites, web and mobile apps, custom platforms, TMA, AI integration
- **Out of scope:** for example hardware, licences, on-site support or infogérance, networks and telecom, buying an existing software package, third-party ERPs
- **References:** which delivered projects count as client references
- **Bidding alone or in a group (groupement):** state which

Re-check the company identifiers against the legal source before putting them in a DC1 or DUME form.

## Step 1 — Search

```bash
python3 -I skills/boamp-tenders/boamp_search.py            # open tenders, closing in ≥5 days
python3 -I skills/boamp-tenders/boamp_search.py --new 3    # published in the last 3 days
python3 -I skills/boamp-tenders/boamp_search.py --json     # machine-readable
```

Flags:
- `--min-days N`: minimum days left before the deadline.
- `--max-amount EUR` (default 1 000 000): drops notices whose known estimated value is higher.
- `--all`: also keeps product purchases.

It uses the public DILA / Opendatasoft API, with no key and only the Python standard library.

The filter works on keywords, so **always read each notice's object yourself** before putting it on the shortlist.

## Step 2 — Eligibility triage (this is what actually decides)

For each candidate, read the notice (`url_avis`) and its conditions: `donnees` → `conditions`, `capaciteEcoFin`, `capaciteTech`, `criterePondere`.

Most notices point to the **RC** (règlement de la consultation). The RC sits on the buyer's platform (PLACE / marches-publics.gouv.fr, e-marchespublics, klekoon…), which requires a free company account. Logging in there is a human step.

Flag each notice on these points:

- **Procedure family:**
  - MAPA (< 90 k€): the realistic entry point
  - 90 k€ to the EU threshold: possible
  - European procedure: only if the value is small
- **Minimum turnover over the last 3 financial years:** high risk for a young company if the notice states a minimum.
- **References** ("principales prestations des 3 dernières années"):
  - If the notice asks for client references and you don't have them, mark it ⚠️ or ❌.
  - Prioritise notices that don't ask for references (for example MAPA with "garanties : sans objet").
- **Mandatory site visit, on-site presence, or certifications** (RGS, HDS, SecNumCloud): drop the notice, or flag it.
- **Deadline:** with less than 7 days left, there is probably no time for a serious technical proposal (mémoire technique).
- **RC not read yet:** don't block the triage on it. Deliver the shortlist and mark the notice "check RC".

## Step 3 — Deliver

Deliver a short table with these columns:
- deadline
- procedure family
- value
- object
- buyer
- verdict: ✅ go / ⚠️ check RC / ❌ no, with the reason in one sentence

Mark anything not yet checked in the RC as unverified.

## Bonus: who won similar contracts

The `datagouv` MCP server (https://mcp.data.gouv.fr/mcp) doesn't query the BOAMP itself. It does read the **DECP** (awarded contracts: who won, for how much), which helps you price your bid and see the competition. Dataset: "Données essentielles de la commande publique - fichiers consolidés".
