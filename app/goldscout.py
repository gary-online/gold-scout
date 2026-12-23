"""GoldScout - desktop app for the GoldScout addon.

Downloads auction prices, finds trade goods listed far below their usual price, can ask
an AI to review the list, and writes the result to a file the addon loads at /reload.
It never clicks, types into, or reads the memory of the game. Python 3.9+, no extra packages.

Prices: Data by Umbral Market, https://umbralmarket.com/forever
"""
import base64
import ctypes
import gzip
import json
import os
import queue
import re
import statistics
import sys
import threading
import time
import urllib.error
import urllib.request
import webbrowser
from pathlib import Path

VERSION = "3.3"
PRICES = "https://umbralmarket.com/api/forever/v1"
CREDIT_URL = "https://umbralmarket.com/forever"
CLAUDE_URL = "https://api.anthropic.com/v1/messages"
OLLAMA_URL = "http://127.0.0.1:11434"
CLAUDE_MODELS = ["claude-sonnet-5-5", "claude-haiku-5-5", "claude-opus-5-5"]
RULES, CLAUDE, OLLAMA = "Rules only (free)", "Claude (API key)", "Ollama (free, local)"
CONFIG = Path(os.environ.get("APPDATA") or Path.home() / ".config") / "GoldScoutAI" / "config.json"
RULESETS = {"normal": "Normal", "pvp": "PvP", "rp": "RP", "rppvp": "PvPRP"}  # as the addon names them
DAY, HOUR = 86400, 3600

# The buying rule. These numbers were chosen by testing on past Horde prices.
ROI, CUT = 0.15, 0.05
MIN_SLOW = 5  # goods and recipes that sell 5 to 50 a day: careful rule only (tested Dec 2026: 11 trades, 10 won)
MIN_SOLD, MIN_RATE, MIN_PRICE = 50, 0.30, 20  # units a day, share of listings that sell, copper
TREND, HEALTH = 0.90, 0.75
MAX_RISE, MAX_OVER_SALES = 1.15, 1.25  # limits against the two-week price and the average sale
WEAK_MAX = 1000  # when the whole market is lower too, only goods under 10 silver did well in tests
GEAR = (2, 4)  # weapons and armor: one item ID has many prices
# Market flips: buy at least 20% under the typical price of the last 3 days. Tested on two weeks of
# hourly Horde prices: about +11% to +13% a trade on average. Only when the price is not falling
# (now at least 90% of the 2-week typical price) and at most 2 days of sales are listed.
FLIP_ROI, FLIP_TREND, FLIP_SUPPLY = 0.20, 0.90, 4.0
# Enchanting essences: 3 lesser make 1 greater, and 1 greater splits into 3 lesser.
ESSENCES = ((10938, 10939), (10998, 11082), (11134, 11135), (11174, 11175), (16202, 16203))
# Vendor reagents and what vendors usually charge (Classic), used only when none are on the auction house.
VENDOR = {2320: 10, 2321: 100, 4291: 500, 8343: 2000, 14341: 5000, 2324: 25, 2604: 50, 2605: 100, 4340: 350, 4341: 500,
          4342: 2500, 6260: 50, 6261: 1000, 10290: 2500, 2325: 1000, 4470: 38, 6217: 124, 11291: 4500, 3371: 4,
          3372: 40, 8925: 500, 18256: 30000}
KIND_FLIP, KIND_CONVERT = 1, 2
KIND_LABEL = {0: "Deal", KIND_FLIP: "FLIP", KIND_CONVERT: "ESSENCE"}


# ---------------------------------------------------------------- prices and rule
def get_json(url):
    req = urllib.request.Request(url, headers={"accept-encoding": "gzip", "user-agent": "GoldScout/" + VERSION})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(gzip.decompress(raw) if r.headers.get("content-encoding") == "gzip" else raw)
    except (urllib.error.URLError, TimeoutError, OSError, ValueError) as e:
        raise RuntimeError("Could not download prices: %s" % getattr(e, "reason", e)) from None


def find_house(houses, ruleset, faction):
    for s in houses["sets"]:
        if RULESETS.get(s["ruleset"]) == ruleset and not s["empty"]:
            return s["set"], s["houses"][faction.lower()]
    raise RuntimeError("No price data for %s %s." % (ruleset, faction))


def judge(past, now_mkt):
    """past: daily [lowest, market, median, quantity], oldest first, up to 14 days before today.
    Returns (resale price, strong) or None when the price history is too short or falling."""
    past = [d for d in past if d][-14:]
    if len(past) < 7:
        return None
    last = past[-3:]
    usual = statistics.median(d[1] for d in last)
    if usual / statistics.median(d[1] for d in past) < TREND:
        return None
    # Never expect more than a little above the usual price of the last two weeks. This keeps out
    # goods whose price was pushed up for a few days and is falling back.
    resale = min(min((d[0] + d[1]) / 2 for d in last), MAX_RISE * statistics.median((d[0] + d[1]) / 2 for d in past))
    return int(resale), now_mkt / usual >= HEALTH


def analyse(items, history):
    """Returns a dict. prices: goods the addon may buy. usual: every good, for selling.
    now: lowest price and daily sales, for the Earn and Market tabs. hist: daily price, up to 30 days. names: item names."""
    f = {n: i for i, n in enumerate(items["fields"])}
    today = items["ts"] // DAY * DAY
    keep = [i for i, d in enumerate(history["days"]) if today - 14 * DAY <= d < today]
    prices, deals, usual, now, hist, names = {}, [], {}, {}, {}, {}
    rowmap, typical = {}, {}
    month = [i for i, d in enumerate(history["days"]) if today - 30 * DAY <= d < today]
    for r in items["rows"]:
        if r[f["bkey"]] or r[f["sfx"]]:
            continue
        # Everything, gear too, for the crafting list: lowest, listed, market, average sale, sold a day, class, name.
        rowmap[r[f["id"]]] = (r[f["minp"]], r[f["qty"]] or 0, r[f["mkt"]], r[f["avg_sale"]], r[f["sold_per_day"]] or 0, r[f["cls"]], r[f["name"]])
    for r in items["rows"]:
        sold, rate = r[f["sold_per_day"]] or 0, r[f["sale_rate"]] or 0
        if r[f["cls"]] in GEAR or r[f["bkey"]] or r[f["sfx"]] or not r[f["mkt"]]:
            continue
        days = history["items"].get(str(r[f["id"]]))
        past = [days[i] for i in keep if i < len(days)] if days else []
        recent = [d for d in past if d][-3:]
        if recent:
            typical[r[f["id"]]] = min(d[1] for d in recent)
        if recent:
            usual[r[f["id"]]] = max(1, int(min((d[0] + d[1]) / 2 for d in recent)))
        if r[f["minp"]] and sold >= 20:
            now[r[f["id"]]] = (r[f["minp"]], int(sold))
            names[r[f["id"]]] = r[f["name"]]
            line = [days[i] if days and i < len(days) else None for i in month]
            mid = [(d[0] + d[1]) / 2 for d in line if d]
            if mid:  # one silly listing must not flatten the whole chart
                top = 4 * statistics.median(mid)
                hist[r[f["id"]]] = [int(min((d[0] + d[1]) / 2, top)) if d else 0 for d in line]
        if sold < MIN_SLOW:
            continue
        v = judge(past, r[f["mkt"]]) if rate >= MIN_RATE else None
        flip = market_flip(past, r[f["mkt"]], r[f["qty"]] or 0, sold) if sold >= MIN_SOLD else None
        # When both rules apply, use the one that allows the higher buying price.
        if flip and v and v[0] >= MIN_PRICE and flip / (1 + FLIP_ROI) > min(v[0], MAX_OVER_SALES * (r[f["avg_sale"]] or 10 ** 9)) / (1 + ROI):
            v = None
        if not v or v[0] < MIN_PRICE:
            if flip:
                item = {"id": r[f["id"]], "name": r[f["name"]], "low": r[f["minp"]], "mkt": r[f["mkt"]], "units": r[f["qty"]],
                        "sold": sold, "rate": rate, "resale": flip, "strong": True, "kind": KIND_FLIP,
                        "daily": [(d[0], d[1]) for d in past if d][-10:]}
                prices[item["id"]] = item
                if item["low"] and item["low"] <= int(flip * (1 - CUT) / (1 + FLIP_ROI)):
                    item["margin"] = flip * (1 - CUT) / item["low"] - 1
                    deals.append(item)
            continue
        if r[f["avg_sale"]]:
            v = (int(min(v[0], MAX_OVER_SALES * r[f["avg_sale"]])), v[1])
        item = {"id": r[f["id"]], "name": r[f["name"]], "low": r[f["minp"]], "mkt": r[f["mkt"]], "units": r[f["qty"]],
                "sold": sold, "rate": rate, "resale": v[0], "strong": v[1],
                "daily": [(d[0], d[1]) for d in past if d][-10:]}
        prices[item["id"]] = item
        names[item["id"]] = item["name"]
        if item["low"] and (item["strong"] or item["low"] < WEAK_MAX) and item["low"] <= int(v[0] * (1 - CUT) / (1 + ROI)):
            item["margin"] = v[0] * (1 - CUT) / item["low"] - 1
            deals.append(item)
    # The last 7 days of every item, for tooltips: lowest and highest daily market price, and the change in percent
    # (the last two days against the two days a week ago).
    seven = [i for i, d in enumerate(history["days"]) if today - 7 * DAY <= d < today]
    week = {}
    for i in rowmap:
        days = history["items"].get(str(i))
        mk = [days[k][1] for k in seven if days and k < len(days) and days[k] and days[k][1]]
        if len(mk) >= 4:
            first, last = sum(mk[:2]) / 2, sum(mk[-2:]) / 2
            week[i] = (min(mk), max(mk), int(round((last / first - 1) * 100)))
    convert = conversions(rowmap, typical, prices, deals)
    deals.sort(key=lambda d: (not d["strong"], -d["margin"] * d["low"] * min(d["sold"], 2000)))
    return {"prices": prices, "deals": deals[:60], "usual": usual, "now": now, "hist": hist, "names": names,
            "convert": convert, "rows": rowmap, "typical": typical, "week": week}


def market_flip(past, now_mkt, listed, sold):
    """Typical price to resell at, for a market flip, or None. past: daily [lowest, market, median, quantity]."""
    past = [d for d in past if d][-14:]
    if len(past) < 7 or not now_mkt:
        return None
    resale = min(d[1] for d in past[-3:])
    if resale < MIN_PRICE or now_mkt < FLIP_TREND * statistics.median(d[1] for d in past):
        return None
    if listed > FLIP_SUPPLY * sold:
        return None  # too many listed: yours would wait in line
    return int(resale)


def conversions(rowmap, typical, prices, deals):
    """Essence trades: buy the side that is cheap, convert, sell the other side. Tested: 3 of 3 trades won."""
    out = {}
    for lesser, greater in ESSENCES:
        for buy, sell, nin, nout in ((lesser, greater, 3, 1), (greater, lesser, 1, 3)):
            b, s = rowmap.get(buy), rowmap.get(sell)
            value = typical.get(sell)
            if not b or not s or not b[0] or not value or s[4] < 20:
                continue
            each = int(value * nout / nin)  # what one bought unit is worth once converted
            if prices.get(buy) and prices[buy]["resale"] >= each:
                continue
            item = {"id": buy, "name": b[6], "low": b[0], "mkt": b[2], "units": b[1], "sold": min(b[4], s[4] * nin / nout),
                    "rate": 1, "resale": each, "strong": True, "kind": KIND_CONVERT, "daily": []}
            prices[buy] = item
            out[buy] = (sell, nin, nout)
            if b[0] <= int(each * (1 - CUT) / (1 + ROI)):
                item["margin"] = each * (1 - CUT) / b[0] - 1
                deals[:] = [d for d in deals if d["id"] != buy] + [item]
    return out


def crafts(wow, found, limit=60):
    """Profit of each recipe your characters know, from TSM's saved recipes. Materials at today's lowest price."""
    files = list(Path(wow).glob("WTF/Account/*/SavedVariables/TradeSkillMaster.lua")) if wow else []
    if not files:
        return []
    try:
        db = parse_lua(max(files, key=lambda p: p.stat().st_mtime).read_text(encoding="utf-8", errors="replace")).get("TradeSkillMasterDB") or {}
    except (IndexError, KeyError, ValueError):
        return []
    rows, typical, out, seen = found.get("rows", {}), found.get("typical", {}), [], set()
    for key, table in db.items():
        if not str(key).endswith("@internalData@crafts") or not isinstance(table, dict):
            continue
        for spell, r in table.items():
            if not isinstance(r, dict) or spell in seen:
                continue
            m = re.match(r"i:(\d+)", str(r.get("itemString", "")))
            item = int(m[1]) if m else 0
            o = rows.get(item)
            if not item or not o or not o[4]:
                continue
            gear = o[5] in GEAR
            sell = min(o[2] or 0, o[3] or 10 ** 9) if gear else (typical.get(item) or o[2])
            if not sell:
                continue
            cost, est, mats = 0, False, []
            for mk, q in (r.get("mats") or {}).items():
                mm = re.match(r"i:(\d+)", str(mk))
                if not mm:
                    cost = None
                    break
                mid, q = int(mm[1]), int(q)
                mr = rows.get(mid)
                price = mr[0] if mr and mr[0] and mr[1] >= q else None
                if mid in VENDOR and (price is None or VENDOR[mid] < price):
                    price, est = VENDOR[mid], True
                if price is None:
                    cost = None
                    break
                cost += price * q
                mats.append("%d:%d" % (mid, q))
            if cost is None:
                continue
            n = int(r.get("numResult") or 1)
            profit = int(sell * n * (1 - CUT) - cost)
            if profit <= 0 or o[4] < 3:
                continue
            seen.add(spell)
            who = ";".join(sorted(str(p) for p in (r.get("players") or {})))
            out.append((profit, item, n, int(cost), int(o[4]), 1 if est else 0, who, ",".join(sorted(mats)), str(r.get("profession", ""))))
    out.sort(reverse=True)
    return out[:limit]


def fetch(region, ruleset, faction):
    house_set, house = find_house(get_json("%s/houses?region=%s" % (PRICES, region.lower())), ruleset, faction)
    items = get_json("%s/items?region=%s&set=%s&faction=%s" % (PRICES, region.lower(), house_set, faction.lower()))
    history = get_json("%s/history?region=%s&house=%d" % (PRICES, region.lower(), house))
    found = analyse(items, history)
    return {"market": "%s-%s-%s" % (region, ruleset, faction), "time": items["ts"], **found}


# ---------------------------------------------------------------- files
def default_wow():
    for root in (os.environ.get("ProgramFiles(x86)"), r"C:\Program Files (x86)", r"D:", r"E:"):
        if root:
            p = Path(root + os.sep) / "World of Warcraft" / "_forever_"
            if p.is_dir():
                return str(p)
    return ""


def newest_save(wow):
    files = list(Path(wow).glob("WTF/Account/*/SavedVariables/GoldScout.lua")) if wow else []
    return max(files, key=lambda p: p.stat().st_mtime) if files else None


def parse_lua(text):
    """Reads the plain tables WoW saves. Returns {variable name: value}."""
    token = re.compile(r'\s*(?:--[^\n]*\n\s*)*("(?:[^"\\]|\\.)*"|[{}\[\]=,;]|[^\s{}\[\]=,;"]+)', re.S)
    toks = [m.group(1) for m in token.finditer(text)]
    pos = 0
    named = {"n": "\n", "r": "\r", "t": "\t"}

    def string(s):
        return re.sub(r"\\(\d{1,3}|.)", lambda m: chr(int(m[1])) if m[1].isdigit() else named.get(m[1], m[1]), s[1:-1], flags=re.S)

    def value():
        nonlocal pos
        t = toks[pos]
        pos += 1
        if t != "{":
            if t[0] == '"':
                return string(t)
            return {"true": True, "false": False, "nil": None}[t] if t in ("true", "false", "nil") else float(t) if not re.fullmatch(r"-?\d+", t) else int(t)
        out, n = {}, 1
        while toks[pos] != "}":
            if toks[pos] == "[":
                pos += 1
                k = value()
                pos += 2  # ] and =
                out[k] = value()
            else:
                out[n] = value()
                n += 1
            if toks[pos] in ",;":
                pos += 1
        pos += 1
        return out

    result = {}
    while pos < len(toks):
        name = toks[pos]
        pos += 2
        result[name] = value()
    return result


def read_addon(wow):
    """What the addon saved: market name, gold, results. {} when there is nothing yet."""
    path = newest_save(wow)
    if not path:
        return {}
    try:
        return parse_lua(path.read_text(encoding="utf-8", errors="replace")).get("GoldScoutDB") or {}
    except (IndexError, KeyError, ValueError):
        return {}  # the game was still writing it


def clean(text, n=90):
    return re.sub(r"\s+", " ", re.sub(r"[^A-Za-z0-9 .,;:%()'/+-]", " ", text)).strip()[:n]


def write_plan(wow, found, review, source):
    addon = Path(wow) / "Interface" / "AddOns" / "GoldScout"
    if not addon.is_dir():
        raise RuntimeError("The GoldScout addon was not found in %s\\Interface\\AddOns." % wow)
    made = crafts(wow, found)
    names = dict(found.get("names", {}))
    rows = found.get("rows", {})
    for c in made:  # names of crafted items and their materials, so the Craft tab never shows "Item 1234"
        for i in [c[1]] + [int(m.split(":")[0]) for m in c[7].split(",") if m]:
            if i not in names and i in rows:
                names[i] = rows[i][6]
    out = ["-- Written by the GoldScout app. Data by Umbral Market, umbralmarket.com/forever", "GoldScoutPlan = {",
           'market = "%s", time = %d, source = "%s",' % (clean(found["market"]), found["time"], clean(source)), "prices = {"]
    out += ["[%d]={%d,%d,%d,%d}," % (i, p["resale"], p["sold"], p["strong"], p.get("kind", 0)) for i, p in found["prices"].items()]
    out.append("}, usual = {")
    out += ["[%d]=%d," % (i, u) for i, u in found.get("usual", {}).items() if i not in found["prices"]]
    out.append("}, now = {")
    out += ["[%d]={%d,%d}," % (i, p, n) for i, (p, n) in found.get("now", {}).items()]
    out.append("}, tip = {")  # every item, gear too, for tooltips: lowest, market price, sold a day
    week = found.get("week", {})
    out += ["[%d]={%d,%d,%d,%d,%d,%d}," % ((i, r[0] or 0, r[2] or 0, int(r[4] or 0)) + week.get(i, (0, 0, 0))) for i, r in rows.items() if r[0] or r[2]]
    out.append("}, names = {")
    out += ['[%d]="%s",' % (i, clean(n, 60)) for i, n in names.items()]
    out.append("}, hist = {")
    out += ['[%d]="%s",' % (i, ",".join(map(str, h))) for i, h in found.get("hist", {}).items()]
    out.append("}, convert = {")
    out += ["[%d]={%d,%d,%d}," % (i, s, a, b) for i, (s, a, b) in found.get("convert", {}).items()]
    out.append("}, crafts = {")
    out += ['{%d,%d,%d,%d,%d,%d,"%s","%s","%s"},' % (it, n, pr, co, so, es, clean(who, 200), mats, clean(prof, 20))
            for pr, it, n, co, so, es, who, mats, prof in made]
    out.append("}, deals = {")
    out += ["[%d]={%d,%d}," % (d["id"], d["low"], d["units"]) for d in found["deals"]]
    out.append("}, plan = {")
    out += ['[%d]={%d,"%s"},' % (i, q, clean(w)) for i, (q, w) in review.get("buy", {}).items()]
    out.append("}, skip = {")
    out += ['[%d]="%s",' % (i, clean(w)) for i, w in review.get("skip", {}).items()]
    out.append("} }\n")
    tmp = addon / "Plan.lua.tmp"
    tmp.write_text("\n".join(out), encoding="utf-8")
    os.replace(tmp, addon / "Plan.lua")


# ---------------------------------------------------------------- AI
def my_results(addon, names):
    m = (addon.get("markets") or {}).get(addon.get("market")) or {}
    names, lines = {**{i: n for n, i in (m.get("names") or {}).items()}, **names}, []
    for i, r in (m.get("stats") or {}).items():
        lines.append("%s: bought %d for %d, sold %d for %d" % (names.get(i, "item %s" % i), r.get("bought", 0), r.get("paid", 0), r.get("sold", 0), r.get("got", 0)))
    return lines[:40]


def report(found, addon):
    out = ["You are reviewing a list of possible purchases on the World of Warcraft: Forever auction house.",
           "A tested rule already picked these trade goods because their lowest listing is far below the usual price.",
           "Your job is to remove bad ones and limit risky ones. You cannot raise a price limit.", "",
           "Skip an item when: daily prices are falling or jump around; the item is tied to content players have outleveled or finished; "
           "shopkeepers in the game sell it without limit for less than the resale price; "
           "or my own results show it does not sell. Keep it when prices are steady and many players use it.", "",
           "All prices are in copper for one unit. 10000 copper = 1 gold."]
    if addon.get("gold"):
        out.append("My gold: %d copper." % addon["gold"])
    mine = my_results(addon, {i: p["name"] for i, p in found["prices"].items()})
    if mine:
        out += ["", "My own past trades:"] + mine
    out += ["", "Reply with one code block. Write exactly one line for every item in the list, in one of these forms:",
            "BUY itemID maxUnits - reason in under 12 words", "SKIP itemID - reason in under 12 words",
            "Example: BUY 2589 200 - steady price, tailors always need it", "",
            "itemID; name; lowest now; expected resale price; units sold per day; share of listings that sell; units listed; "
            "rest of market normal?; daily lowest/market prices, oldest first"]
    for d in found["deals"]:
        out.append("%d; %s; %d; %d; %d; %d%%; %d; %s; %s" % (
            d["id"], clean(d["name"], 60), d["low"], d["resale"], d["sold"], d["rate"] * 100, d["units"],
            "yes" if d["strong"] else "no, it is lower too", " ".join("%d/%d" % x for x in d["daily"])))
    return "\n".join(out)


def read_review(answer, deals):
    """Only exact lines about listed items count. The AI can never add an item or raise a price."""
    known, review = {d["id"] for d in deals}, {"buy": {}, "skip": {}}
    for m in re.finditer(r"^[ \t]*(?:BUY[ \t]+(\d{1,9})[ \t]+(\d{1,7})|SKIP[ \t]+(\d{1,9}))[ \t]*-[ \t]*(.+)$", answer, re.M):
        i = int(m[1] or m[3])
        if i in known:
            review["buy"].pop(i, None)
            review["skip"].pop(i, None)
            if m[1] and int(m[2]) > 0:
                review["buy"][i] = (int(m[2]), clean(m[4]))
            else:
                review["skip"][i] = clean(m[4])
    if known and not (review["buy"] or review["skip"]):
        raise RuntimeError("The answer had no lines in the right form, so the AI review was not used.")
    return review


def post(url, body, headers, timeout):
    req = urllib.request.Request(url, json.dumps(body).encode(), {"content-type": "application/json", **headers})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        try:
            detail = json.load(e)
            detail = detail.get("error", detail)
            detail = detail.get("message", detail) if isinstance(detail, dict) else detail
        except Exception:
            detail = e.reason
        raise RuntimeError("The AI service answered with error %d: %s" % (e.code, detail)) from None
    except (urllib.error.URLError, TimeoutError, OSError) as e:
        raise RuntimeError("Could not reach the AI service: %s" % getattr(e, "reason", e)) from None


def ask_claude(key, model, report, url=CLAUDE_URL):
    d = post(url, {"model": model, "max_tokens": 8000, "messages": [{"role": "user", "content": report}]},
             {"x-api-key": key, "anthropic-version": "2023-06-01"}, 180)
    text = "".join(b.get("text", "") for b in d.get("content", []) if b.get("type") == "text")
    if d.get("stop_reason") != "end_turn":
        raise RuntimeError("Claude's answer was not complete (%s). It was not used." % d.get("stop_reason"))
    u = d.get("usage", {})
    return text, "%s tokens sent, %s received" % (u.get("input_tokens", "?"), u.get("output_tokens", "?"))


def ask_ollama(model, report, url=OLLAMA_URL):
    d = post(url + "/api/chat", {"model": model, "stream": False, "options": {"num_ctx": 24576},
                                 "messages": [{"role": "user", "content": report}]}, {}, 600)
    return d["message"]["content"], "free, ran on this computer"


def ollama_models(url=OLLAMA_URL):
    try:
        with urllib.request.urlopen(url + "/api/tags", timeout=2) as r:
            return [m["name"] for m in json.load(r).get("models", [])]
    except Exception:
        return []


# ---------------------------------------------------------------- settings
def _dpapi(data, protect):
    """Encrypts with the Windows account, so only this Windows user can read the key."""
    class Blob(ctypes.Structure):
        _fields_ = [("size", ctypes.c_uint32), ("data", ctypes.POINTER(ctypes.c_char))]
    buf = ctypes.create_string_buffer(data, len(data))
    src, out = Blob(len(data), ctypes.cast(buf, ctypes.POINTER(ctypes.c_char))), Blob()
    fn = ctypes.windll.crypt32.CryptProtectData if protect else ctypes.windll.crypt32.CryptUnprotectData
    if not fn(ctypes.byref(src), None, None, None, None, 1, ctypes.byref(out)):
        raise OSError("Windows could not encrypt or decrypt the key")
    try:
        return ctypes.string_at(out.data, out.size)
    finally:
        ctypes.windll.kernel32.LocalFree.argtypes = [ctypes.c_void_p]
        ctypes.windll.kernel32.LocalFree(out.data)


def load_config():
    try:
        c = json.loads(CONFIG.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        c = {}
    c["key"] = os.environ.get("ANTHROPIC_API_KEY", "")
    if c.get("sealed") and sys.platform == "win32":
        try:
            c["key"] = _dpapi(base64.b64decode(c["sealed"]), False).decode()
        except (OSError, ValueError):
            pass
    if c.get("ai") not in (RULES, CLAUDE, OLLAMA):
        c["ai"] = RULES
    return c


def save_config(c):
    out = {k: c[k] for k in ("wow", "ai", "model", "market") if c.get(k)}
    if c.get("key") and sys.platform == "win32":
        try:
            out["sealed"] = base64.b64encode(_dpapi(c["key"].encode(), True)).decode()
        except OSError:
            pass  # the key is then kept only until the app closes
    CONFIG.parent.mkdir(parents=True, exist_ok=True)
    CONFIG.write_text(json.dumps(out), encoding="utf-8")


def split_market(text):
    m = re.fullmatch(r"(US|EU)-(Normal|PvP|RP|PvPRP)-(Horde|Alliance)", text or "")
    return m.groups() if m else None


def coins(c):
    c = int(c)
    parts = [(c // 10000, "g"), (c // 100 % 100, "s"), (c % 100, "c")]
    return " ".join("%d%s" % p for p in parts if p[0]) or "0c"


# ---------------------------------------------------------------- window
def main():
    import tkinter as tk
    from tkinter import filedialog, ttk

    cfg = load_config()
    BG, PANEL, INK, DIM, GOLD, GREEN = "#141210", "#1f1c19", "#ebe4d8", "#9a9488", "#e8b94a", "#86d186"
    if sys.platform == "win32":
        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(1)
        except (AttributeError, OSError):
            pass
    root = tk.Tk()
    root.title("GoldScout %s" % VERSION)
    root.geometry("940x680")
    root.minsize(820, 560)
    root.configure(bg=BG)
    font = ("Segoe UI", 10)
    style = ttk.Style(root)
    style.theme_use("clam")
    style.configure(".", background=BG, foreground=INK, fieldbackground=PANEL, bordercolor="#4a402a",
                    lightcolor=PANEL, darkcolor=PANEL, arrowcolor=GOLD, font=font)
    style.configure("Dim.TLabel", foreground=DIM)
    style.configure("Link.TLabel", foreground=GOLD)
    style.configure("Head.TLabel", foreground=GOLD, font=("Segoe UI Semibold", 18))
    style.configure("Status.TLabel", font=("Segoe UI", 11))
    style.configure("TButton", background="#2c2721", padding=(12, 6))
    style.configure("Go.TButton", background=GOLD, foreground="#1a1408", font=("Segoe UI Semibold", 10))
    style.map("TButton", background=[("disabled", "#211e1a"), ("active", "#3a3329")], foreground=[("disabled", "#6b655b")])
    style.map("Go.TButton", background=[("disabled", "#5d4f2b"), ("active", "#f3cb68")], foreground=[("disabled", "#1a1408")])
    style.map("TCombobox", fieldbackground=[("readonly", PANEL)], foreground=[("readonly", INK)])
    style.configure("Treeview", background=PANEL, fieldbackground=PANEL, foreground=INK, rowheight=26, borderwidth=0)
    style.configure("Treeview.Heading", background="#2c2721", foreground=DIM, relief="flat", padding=(6, 5))
    style.map("Treeview", background=[("selected", "#4a3c1c")], foreground=[("selected", INK)])
    style.map("Treeview.Heading", background=[("active", "#2c2721")])
    style.configure("Vertical.TScrollbar", background="#3a3329", troughcolor=PANEL, bordercolor=PANEL)
    root.option_add("*TCombobox*Listbox.background", PANEL)
    root.option_add("*TCombobox*Listbox.foreground", INK)

    wrap = ttk.Frame(root, padding=18)
    wrap.pack(fill="both", expand=True)
    for c in (1, 3):
        wrap.columnconfigure(c, weight=1)
    top = ttk.Frame(wrap)
    top.grid(row=0, column=0, columnspan=5, sticky="ew", pady=(0, 10))
    ttk.Label(top, text="GoldScout", style="Head.TLabel").pack(side="left")
    ttk.Label(top, text="  version " + VERSION, style="Dim.TLabel").pack(side="left", anchor="s", pady=(0, 4))
    credit = ttk.Label(top, text="Data by Umbral Market", style="Link.TLabel", cursor="hand2")
    credit.pack(side="right")
    credit.bind("<Button-1>", lambda e: webbrowser.open(CREDIT_URL))

    wow, ai = tk.StringVar(value=cfg.get("wow") or default_wow()), tk.StringVar(value=cfg["ai"])
    model, key = tk.StringVar(value=cfg.get("model", "")), tk.StringVar(value=cfg["key"])
    market = tk.StringVar(value=cfg.get("market") or "US-Normal-Horde")

    def field(row, col, text, widget, span=1):
        ttk.Label(wrap, text=text, style="Dim.TLabel").grid(row=row, column=col, sticky="w", padx=(0 if col == 0 else 16, 10), pady=4)
        widget.grid(row=row, column=col + 1, columnspan=span, sticky="ew", pady=4)

    field(1, 0, "Game folder", ttk.Entry(wrap, textvariable=wow), 3)

    def browse():
        d = filedialog.askdirectory(title="Choose the _forever_ folder inside World of Warcraft")
        if d:
            wow.set(d)
    ttk.Button(wrap, text="Browse", command=browse).grid(row=1, column=4, padx=(8, 0))
    markets = ["%s-%s-%s" % (r, k, f) for r in ("US", "EU") for k in RULESETS.values() for f in ("Horde", "Alliance")]
    field(2, 0, "Auction house", ttk.Combobox(wrap, textvariable=market, state="readonly", values=markets))
    field(2, 2, "AI review", ttk.Combobox(wrap, textvariable=ai, state="readonly", values=[RULES, CLAUDE, OLLAMA]))
    model_box, key_box = ttk.Combobox(wrap, textvariable=model, state="readonly"), ttk.Entry(wrap, textvariable=key, show="•")
    field(3, 0, "AI model", model_box)
    field(3, 2, "Claude API key", key_box)

    def ai_changed(*_):
        names = CLAUDE_MODELS if ai.get() == CLAUDE else ollama_models() if ai.get() == OLLAMA else []
        model_box.configure(values=names, state="readonly" if names else "disabled")
        if model.get() not in names:
            model.set(names[0] if names else "")
        key_box.configure(state="normal" if ai.get() == CLAUDE else "disabled")
    ai.trace_add("write", ai_changed)
    ai_changed()

    bar = ttk.Frame(wrap)
    bar.grid(row=4, column=0, columnspan=5, sticky="ew", pady=(12, 8))
    b_prices = ttk.Button(bar, text="Get prices", style="Go.TButton")
    b_ai = ttk.Button(bar, text="Ask the AI")
    b_copy = ttk.Button(bar, text="Copy for Claude chat")
    b_paste = ttk.Button(bar, text="Use copied answer")
    for i, b in enumerate((b_prices, b_ai, b_copy, b_paste)):
        b.pack(side="left", padx=(0 if i == 0 else 8, 0))
    status = ttk.Label(wrap, style="Status.TLabel", wraplength=890, justify="left")
    status.grid(row=5, column=0, columnspan=5, sticky="w", pady=(2, 10))

    box = ttk.Frame(wrap)
    box.grid(row=6, column=0, columnspan=5, sticky="nsew")
    wrap.rowconfigure(6, weight=1)
    cols = (("type", "Type", 78, "w"), ("name", "Item", 190, "w"), ("low", "Lowest", 80, "e"), ("resale", "Resale", 80, "e"), ("margin", "Margin", 66, "e"),
            ("sold", "Sold a day", 96, "e"), ("note", "Review", 330, "w"))
    tree = ttk.Treeview(box, columns=[c[0] for c in cols], show="headings", selectmode="browse")
    for c, text, width, anchor in cols:
        tree.heading(c, text=text, anchor=anchor)
        tree.column(c, width=width, anchor=anchor, stretch=c == "note")
    bars = ttk.Scrollbar(box, command=tree.yview)
    tree.configure(yscrollcommand=bars.set)
    bars.pack(side="right", fill="y")
    tree.pack(side="left", fill="both", expand=True)
    tree.tag_configure("strong", foreground=GREEN)
    tree.tag_configure("skip", foreground="#6b655b")
    tree.tag_configure("flip", foreground="#7fd4e8")
    tree.tag_configure("convert", foreground="#c9a0f0")

    st = {"busy": False, "found": None, "review": {}, "source": "rules", "next": 0.0, "asked": False, "save": None}
    results = queue.Queue()

    def fill():
        tree.delete(*tree.get_children())
        for d in (st["found"] or {}).get("deals", []):
            buy, skip = st["review"].get("buy", {}).get(d["id"]), st["review"].get("skip", {}).get(d["id"])
            kind = d.get("kind", 0)
            note = "Skip: " + skip if skip else "Buy up to %d: %s" % buy if buy else kind_note(d) or ("Rest of the market is at its normal price" if d["strong"] else "Rest of the market is lower too")
            tag = "skip" if skip else "flip" if kind == KIND_FLIP else "convert" if kind == KIND_CONVERT else "strong" if d["strong"] else ""
            tree.insert("", "end", tags=(tag,) if tag else (),
                        values=(KIND_LABEL.get(kind, "Deal"), d["name"], coins(d["low"]), coins(d["resale"]), "%d%%" % (d["margin"] * 100), "{:,.0f}".format(d["sold"]), note))

    def kind_note(d):
        """Plain words for flips and essence trades."""
        if d.get("kind") == KIND_FLIP:
            return "Below its usual price: buy, sell at Resale"
        if d.get("kind") == KIND_CONVERT:
            c = (st["found"] or {}).get("convert", {}).get(d["id"])
            name = (st["found"] or {}).get("rows", {}).get(c[0], [None] * 7)[6] if c else None
            if c and name:
                return ("Combine 3 into 1 %s" if c[1] == 3 else "Split into 3 %s") % name
            return "Essence trade: convert, then sell"
        return ""

    def buttons():
        have = bool(st["found"] and st["found"]["deals"])
        for b, on in ((b_prices, True), (b_ai, have and ai.get() != RULES), (b_copy, have), (b_paste, have)):
            b.state(["!disabled" if on and not st["busy"] else "disabled"])

    def run(text, job):
        """Runs job in the background; job returns a function that updates the window."""
        st["busy"] = True
        buttons()
        status.configure(text=text)

        def work():
            try:
                results.put(job())
            except Exception as e:  # always shown to the user
                msg = str(e) or type(e).__name__
                results.put(lambda: status.configure(text=msg))
        threading.Thread(target=work, daemon=True).start()

    def save(review, source):
        """Keeps the AI's verdicts only for items that are still on the list."""
        ids = {d["id"] for d in st["found"]["deals"]}
        st["review"] = {k: {i: v for i, v in review.get(k, {}).items() if i in ids} for k in ("buy", "skip")}
        st["source"] = source
        write_plan(wow.get().strip(), st["found"], st["review"], source)
        fill()

    def get_prices():
        where = split_market(market.get())
        st["next"] = time.time() + HOUR

        def job():
            found = fetch(*where)

            def done():
                st["found"] = found
                save(st["review"], st["source"])
                n = len(found["deals"]) - len(st["review"].get("skip", {}))
                status.configure(text="%d deals saved, from prices at %s. In the game, type /reload to load them." % (n, time.strftime("%H:%M", time.localtime(found["time"]))))
                # The AI is asked by itself once each time the app starts, so it cannot run up a bill.
                if not st["asked"] and found["deals"] and (ai.get() == OLLAMA or ai.get() == CLAUDE and key.get().strip()) and model.get():
                    st["ask"] = True
            return done
        run("Downloading prices for %s..." % market.get(), job)

    def ask():
        st["asked"] = True
        kind, name, secret, found = ai.get(), model.get(), key.get().strip(), st["found"]
        if kind == CLAUDE and not secret:
            return status.configure(text="Enter your Claude API key first, or use Copy for Claude chat, which needs no key.")
        if not name:
            return status.configure(text="No Ollama model was found. Start Ollama and install a model, or choose another AI.")
        folder = wow.get().strip()

        def job():
            text = report(found, read_addon(folder))
            answer, cost = ask_claude(secret, name, text) if kind == CLAUDE else ask_ollama(name, text)
            review = read_review(answer, found["deals"])

            def done():
                save(review, "reviewed by " + name)
                status.configure(text="The AI kept %d and skipped %d (%s). In the game, type /reload." % (len(review["buy"]), len(review["skip"]), cost))
            return done
        run("Asking %s to review %d deals..." % (name, len(found["deals"])), job)

    def copy():
        root.clipboard_clear()
        root.clipboard_append(report(st["found"], read_addon(wow.get().strip())))
        status.configure(text="Copied. Paste it into a Claude chat. Then copy Claude's whole answer and press Use copied answer.")

    def paste():
        try:
            review = read_review(root.clipboard_get(), st["found"]["deals"])
            save(review, "reviewed by AI")
            status.configure(text="The AI kept %d and skipped %d. In the game, type /reload." % (len(review["buy"]), len(review["skip"])))
        except (tk.TclError, RuntimeError, OSError) as e:
            status.configure(text=str(e) if isinstance(e, (RuntimeError, OSError)) else "Nothing is copied yet.")

    b_prices.configure(command=get_prices)
    b_ai.configure(command=ask)
    b_copy.configure(command=copy)
    b_paste.configure(command=paste)

    def tick():
        try:
            done = results.get_nowait()
            st["busy"] = False
            try:
                done()
            except (RuntimeError, OSError) as e:
                status.configure(text=str(e))
        except queue.Empty:
            pass
        # The addon knows which auction house the character uses. Follow it.
        path = newest_save(wow.get().strip())
        try:
            stamp = path.stat().st_mtime if path else None
        except OSError:
            stamp = st["save"]
        if stamp != st["save"] and not st["busy"]:
            st["save"] = stamp
            real = read_addon(wow.get().strip()).get("market")
            if split_market(real) and real != market.get():
                market.set(real)
        if not st["busy"]:
            if st.pop("ask", False):
                ask()
            elif time.time() >= st["next"]:
                get_prices()
            buttons()
        root.after(1000, tick)

    def market_changed(*_):
        st.update(found=None, review={}, source="rules", next=0.0)
        fill()
    market.trace_add("write", market_changed)

    def closing():
        cfg.update(wow=wow.get().strip(), ai=ai.get(), model=model.get(), key=key.get().strip(), market=market.get())
        save_config(cfg)
        root.destroy()
    root.protocol("WM_DELETE_WINDOW", closing)
    root.after(200, tick)
    root.mainloop()


if __name__ == "__main__":
    main()
