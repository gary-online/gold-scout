# GoldScout

A free auction house addon for **WoW Forever**, with a small desktop app that brings in fresh prices.
GoldScout finds underpriced items, tells you what to sell and where, keeps shopping lists, and tracks
your profit. **Every buy, post and cancel takes one key press or click from you. GoldScout never acts by itself.**

Free forever. Open source under GPL-3.0.

## What it does

| Tab | What it is for |
|---|---|
| **Today** | Start here. First steps for new users, then every way to make gold right now, best first. |
| **Buy** | Deals at the live price: market flips, vendor flips, disenchant flips and essence trades. Every deal type was tested on past prices before it was added. |
| **Sell** | Posts your items at the live price, or at your break-even if the market is lower. It never sells at a loss unless you choose that in Settings. |
| **Posted** | Your auctions, who undercut you, and whether cancelling is worth losing the deposit. |
| **Bags** | Mark items SELL or KEEP. |
| **Shop** | Shopping lists. Search any item on the auction house, keep lists, and buy what is missing (your bags and mail are counted). Imports Auctionator shopping lists and TSM groups. |
| **Results** | Profit per item, farmed sales, deposits and gold per day. It learns from your results and avoids items that lost money. |
| **Market** | Prices and price history of popular items. |
| **Farm** | Ways to make gold at your level, and a farming timer for gold per hour. |
| **Craft** | Recipes you know that make a profit at today's prices. |
| **Enchant** | For enchanters: an alert when a player in chat asks for an enchant you know, with the cost of the materials and a whisper ready to send. You send it yourself. |
| **Settings** | Spending limits, profit targets, auction length and more. |

Item tooltips show the lowest price, the usual price, units sold a day, what you paid, the vendor and
disenchant values, and the best thing to do with the item.

## Install

### 1. The addon
1. Download this repo (green **Code** button, then **Download ZIP**) and unzip it.
2. Copy the folder `addon/GoldScout` into your game's addon folder:
   `World of Warcraft\_forever_\Interface\AddOns\`
3. Start the game (or type `/reload`), and turn on GoldScout in the AddOns list at character select.
4. Type `/gs` or click the GoldScout button above the auction house window.

### 2. The desktop app (for fresh prices)
1. Download **GoldScout.exe** from the newest [release](../../releases). You do not need Python.
   (No release yet? The first one is coming soon. Until then, use the Python version below.)
2. Double-click it. The file is not signed, so Windows may show a "protected your PC" warning.
   If you would rather not run it, use the Python version below: it is the same program.
3. Set **Game folder** to your `_forever_` folder, choose your auction house, and press **Get prices**.
4. In the game, type `/reload` to load the new prices.

**With Python instead:** install Python 3 from [python.org](https://www.python.org/downloads/), copy the `app`
folder to your PC, and double-click **Start GoldScout.bat**. No extra packages are needed.

## Bind a key
Esc > Options > Keybindings > AddOns > GoldScout. One press of that key does the action shown on the big button.

## Rules GoldScout follows
- One press buys, posts or cancels one thing. Nothing happens without you.
- It never sells below your break-even unless you turn on "Sell at a loss after" in Settings.
- It caps how much of your gold goes into one item and one item type, and it stops buying an item whose price is crashing.
- Shopping lists never pay more than 1.5 times an item's usual price unless you click to buy anyway.

## Price data
Prices come from [Umbral Market](https://umbralmarket.com/forever) and from your own auction house scans.
**Data by Umbral Market.** Please keep this credit if you change or share GoldScout.

## For developers
- Source is in `src/`. `python tools/build.py` builds `addon/GoldScout` (some files are merged so updates only need `/reload`).
- `tests/run.sh` runs the addon tests (needs `lua5.1`).
- Plans are in [ROADMAP.md](ROADMAP.md). What is finished, what is not checked, and what comes next: [HANDOFF.md](HANDOFF.md).

## License
GPL-3.0. See [LICENSE](LICENSE). You may use, change and share GoldScout for free. If you share a changed
version, share its source code under the same license.
