# Handoff notes

For anyone, person or AI session, who continues the work. Last updated: Dec 22, 2026, version **5.2.2**.

## Where things stand
- 5.2.2 is finished, pushed, and installed on the owner's PC.
- **Confirmed in game:** 5.x loads without new errors, enchants are read, and a real chat line gave an enchant popup.
- **Everything else from 5.0 on has only been tested in the simulator.** The owner will check it next time.
- There is no release or tag. The first release comes after the rename (see Order of work).

## First thing to do next time
Ask the owner to do this check, then fix what he finds. Do not start the ledger before that.
1. `/reload` (or log in), so 5.2.2 is loaded. If pictures are missing, close WoW completely and start it again.
2. `/gs`: does the new window open, with pictures and icons, and no cut-off text?
3. Drag the bottom right corner. Does it resize, and is the size kept after `/reload`?
4. Auction house: buy one deal and post one item.
5. Settings (gear) > **GoldScout instead of TSM** > On, then `/reload`. At the mailbox, does GoldScout open instead of TradeSkillMaster?
6. Mailbox: press **Collect all**. Is the amount right?
7. Savings: create a goal, put gold in, take some out. Is the bar on the screen? Do not let GoldScout buy with saved gold.
8. Enchant requests: Crafting > Enchant requests > Show an example. Does the X close it? Show it again and press Reply. Does the whisper open for a name with two words?
9. `/reload` at the end, so the game writes its saved data. Then read `GoldScoutDB.errors` in `SavedVariables/GoldScout.lua`.

Also not checked: recipe trading (4.1), the Today page in game, and "Get prices" inside GoldScout.exe.

## Rules from the owner (do not break these)
- Every buy, post, cancel and chat message needs a press by the player. No automation around that.
- Never hold items back from selling. Never sell at a loss unless the player turns that on.
- Saved gold is never used to buy, unless the player changes the option.
- Make choices into settings. Do not fix one behavior for everyone.
- Free forever, GPL-3.0. Own code and own artwork. Read other addons to learn, do not copy them.
- "Data by Umbral Market" must stay visible.
- Explain things literally and briefly, with the reason. Ask before big changes, and ask questions with choices.
- Keep notes of what works, what does not, and mistakes. Push often.
- This repo is public: no character names, account names, folder paths of the owner, or real price dumps.

## Order of work
1. Fix what the game check finds.
2. **Ledger:** every sale and purchase, with import of TradeSkillMaster's history (`TradeSkillMasterDB`, CSV strings for sales and buys).
3. The rest of `ROADMAP.md`, stage by stage.
4. Rename: the owner picks a name ("Merchant Master" was one idea). Check that no other WoW addon uses it. Rename the folder, saved data (copy it over), key binding and app.
5. First release: push a tag `v...`. The workflow then publishes the exe and the addon zip.

## How the code is put together
| File in `src/` | What it does |
|---|---|
| Core.lua | Buying, selling, scanning, results, events. State is in `ns.S`, saved data in `GoldScoutDB` |
| Market.lua | Buying rules (pure math) |
| Earn, Tooltip, Shop, Today, Enchant, Savings, Mail | Merged into Core.lua by the build, each in its own `do ... end`. They can use Core's locals |
| MarketTab, EnchantTab, SavingsTab | Pages with their own layout. Merged into UI.lua |
| UI.lua | The window: tabs, side menu (`GROUPS`), item cards (`CARDS`), settings, resizing, scaling |
| Plan.lua | Blank here. The desktop app writes prices into it. **Never overwrite a user's copy** |
| Art/ | Our pictures. Made by `tools/art/`. New files there need a full game restart |

- Build: `python3 tools/build.py` writes `addon/GoldScout`.
- Test: `tests/run.sh` (needs `lua5.1`). `sim.lua` and `simd.lua` imitate the game and **fail if the addon buys or posts without a press**. `draw2.lua` also keeps real positions and sizes.
- See the pages without the game: `cd tests && lua5.1 pages.lua && python3 draw.py 860 680 today buy sell market` writes pictures to `/tmp/shots` (needs Pillow and the DejaVu font).
- The desktop app tests are not in the repo, because they use private data.
- To install: copy `addon/GoldScout` into the game's AddOns folder, without `Plan.lua`. Check that the installed files are the last ones we made before replacing them.

## Things about this game client that cost us time
- Interface 16001, Lua 5.1, the newer auction house functions (`C_AuctionHouse`).
- Item tooltips are filled the older way (`OnTooltipSetItem`).
- Items that do not stack: the listed quantity is the number of auctions. One purchase is one item.
- Character names have two words: `UnitName("player")` returns two values. `x and UnitName("player")` keeps only the first.
- `GetMoney()` can be 0 during `PLAYER_LOGOUT`.
- Saved data is written only on `/reload` or logout, and overwrites the file. Never edit it while the game runs.
- `SearchForItemKeys` needs a sort order as its second argument.
- Tie both ends of a line of text to the same edge (TOPLEFT and TOPRIGHT), not to RIGHT, or the game may change its height.
- TradeSkillMaster keeps its choice of window in `g@ @mailingUIContext@showDefault` and `g@ @auctionUIContext@showDefault`.
