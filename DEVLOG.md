# GoldScout work log

Newest first. "In game" means a player checked it in WoW Forever. "Simulator" means only the automatic tests ran.

## 5.2.2 - Dec 22, 2026: first check in the game
**Confirmed in game:** 5.x loads without new errors. GoldScout read the player's enchants (51 known). A real chat line ("LF enchanter") gave a popup.

| Change | State |
|---|---|
| Popup: an X at the top right, and "Ignore" is now "Close" | Simulator. "Ignore" sounded like the game's ignore list |
| An empty saved whisper goes back to the normal text | Simulator |
| Gold is no longer saved as 0 on logout | Simulator |

**Bugs found in the saved data of that session**
- The saved whisper was empty, so Reply would have opened a blank whisper. Cause not known: cleared by hand, or by the game. An empty text is now never used.
- The game can say the player has 0 gold while logging out.

## 5.2.1 - Dec 22, 2026: GoldScout instead of TSM
| Part | State |
|---|---|
| Setting "GoldScout instead of TSM" (off by default) | Simulator. Sets TradeSkillMaster's own switch between its windows and the game's, for the auction house and mail only, and puts it back when turned off |
| Settings list scrolls when the window is small | Simulator |
| Tests are now in `tests/`, with made-up prices | They run on every upload |

## 5.2.0 - Dec 22, 2026: mailbox
**Plan:** one press collects the mail; choose the kinds; keep bag slots free; count sales in Results and Savings; stop safely in every bad case.

| Part | State |
|---|---|
| Collect all, stop, take one mail | Simulator with slow and lost answers |
| Full bags: gold is still collected, items stay | Simulator |
| More than 50 mails | Simulator: waits for the game to send the rest |
| Never takes mail that costs gold or mail from Blizzard | Simulator: the test fails if it tries |
| Buttons on the mail window | Drawn outside the game. Needs a look in game |

**Old bug found and fixed:** two sales that looked exactly the same, taken within 3 seconds, counted as one in Results. The number of mails left now tells them apart.

**What went wrong while building it**
- The result line was replaced right away by the next mailbox update. It now stays.

**Known limits:** when TradeSkillMaster replaces the mail window, the buttons on that window may not show. Use Auctions > Mailbox in GoldScout then.

## 5.1.0 - Dec 22, 2026: savings goals
**Plan:** several goals at once; gold goes in by hand, from sales or from income; saved gold is protected; a bar on the screen; a popup when a goal is reached; every choice is an option.

| Part | State |
|---|---|
| Goals, put in, take out, order, history, time left | Simulator |
| Percent of each sale and of all income | Simulator. Mail that is not a sale is not income: it can be gold from your other character |
| GoldScout never buys with saved gold (or warns, or only tracks) | Simulator: checked on deals, shopping lists, flips and single items |
| Gold of several characters | Simulator. Each character must log in once |
| Bar on the screen, minimap button, popup, guild message | Simulator. GoldScout never sends the message itself |

**What went wrong while building it**
- Two-word character names lost the second word in the savings code. The tests caught it.

**Known limits:** saved gold is a record, not a lock. The game does not let an addon stop you from spending it. Auction deposits can still use saved gold.

## 5.0.0 - Dec 22, 2026: new window
**Plan:** our own artwork, big icon tabs, a side menu, item cards, resizable, scales with the screen; keep every old function; test; draw every page and look at it; install.

| Part | State |
|---|---|
| Header, logo, icons and rounded frames | Drawn from the real files outside the game. Needs a look in game |
| Tabs, side menu, all 12 pages | Simulator |
| Item cards with real icons and quality colors | Simulator |
| Filter buttons on Buy (Flips, Recipes, Vendor, Disenchant) | Simulator. A hidden deal is never in the buying list |
| Drag the corner to resize; place and size are remembered | Simulator: nothing sticks out at the smallest, normal and largest size |
| Same share of the screen at any resolution or UI scale | Simulator: 768, 1080, 1440 and 2160 high |
| Savings tab | Not built yet. Next |

**What went wrong while building it**
- The first filter version broke the live price check of the whole list. The tests caught it.
- The help stopped opening on the first use. The tests caught it.
- Cards were first tied to a middle point of the list, which the game could have used to change their height. Every line now uses the same edge.

**New picture files need one full restart of the game.** Later updates need only /reload, unless pictures are added.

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
