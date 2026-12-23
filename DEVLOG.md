# GoldScout work log

Newest first. "In game" means a player checked it in WoW Forever. "Simulator" means only the automatic tests ran.

## 4.2.0 - Dec 22, 2026: enchant requests
**Plan:** learn known enchants, watch chat, match, alert, prepare a whisper, test, install, check in game.

| Part | State |
|---|---|
| Reading enchants from the Enchanting window | Simulator. Uses the same game functions as other Forever addons |
| Reading chat | Simulator: 49 made-up lines, 23 real requests and 26 that must stay silent |
| Alerts, quiet times, all switches | Simulator |
| Whisper with macros and item links | Simulator. Opening the chat box for a two-word name needs a check in game |
| Never sends chat by itself | Simulator: the test fails if the addon ever sends |

**What went wrong while building it**
- A price ("5g") was read as a +5 bonus. Prices no longer count as bonuses.
- The game can report an empty text box while loading, which would have erased a saved whisper. Only typed changes are saved now.
- Ignoring the last request closed the popup while an older one was waiting.

**Known limits:** English chat only. The chat lines were written by us, so real chat will show wording we did not think of.

## 4.1.0 - Dec 22, 2026: Today tab, better tooltips, recipe trading
| Part | State |
|---|---|
| Item tooltips | **Works in game** (4.0 showed nothing: the client fills tooltips the older way) |
| Addon loads without new errors | **Works in game** |
| Vendor flip profit fixed (counted 30 identical auctions as 30 items) | Simulator |
| Buying and posting recipes | Simulator |
| Today tab, deal explanations, alerts | Simulator |
| One-click app | Opens on a Windows test computer. "Get prices" in it is not checked yet |

**Deal rules, tested on a week of prices they had never seen**
- Slow sellers (5 to 50 a day, no gear, at least 30% of listings sell): 11 trades, 10 made money. A small test.
- The market flip rule lost money on slow sellers, so it is not used there.

## Lessons
- Items that do not stack: the listed quantity is the number of auctions, and one purchase is one item.
- Read the other addon's code before comparing features.
- Use the game's own vendor price, not a website number without a unit.
- Define every name above the place that uses it, and let the simulator fail on missing arguments.
