# STATUS: Parzelle's Addon (updated 2026-12-07)

**What it is:** the WoW Forever-only, do-everything Mage companion for Parzelle Starfall (High Order Skyborne, Alliance). It follows the final structure, window design, README and website style of Andric's Addon v0.2.2.

**Repo:** `ninepointlabs/parzelles-addon` (public; topics `wow-addon`, `world-of-warcraft`). Local checkout: `/home/tim/Projects/parzelles-addon`.
**Branching:** Tim decided on 2026-11-10 (8:11 AM CT) to commit straight to `main`, like Andric's later changes, with no PR. `feature/initial-addon` was fast-forwarded into `main`.
**Previous release:** `v0.1.1` (2026-11-10, at Tim's request), https://github.com/ninepointlabs/parzelles-addon/releases/tag/v0.1.1. Tag `v0.1.1` is on `cfd36e3`.
- It adds the Arcane Intellect buff button and the food & water Hand out button on a shared mage bar with the Conjure button (Tim's 10:19 AM CT brief, `designer-briefs/parzelle-buff-and-share.md`). The Conjure and travel-bar buttons now cast via `/cast` macrotext (see Features).
- Before tagging, `omaforge clients` reported Forever `1.60.1.70888` / Interface `16001`. The build moved from 70862, but the Interface didn't, so the `.toc` files were left alone.
- The release workflow (run 42856517256) passed. Its assets are `ParzellesAddon-v0.1.1.zip` (188 KB; TOC `## Version: v0.1.1`, Interface 16001; no `docs/`, `research/`, `tools/` or `tests/`) and `release.json` (flavor `forever`, interface 16001). `omaforge search parzelle` still finds it.
- **Install / update:** `omaforge install -c forever github:ninepointlabs/parzelles-addon`, or `omaforge update -c forever` if v0.1.0 is installed.
- Previous: `v0.1.0` on `1bed857` (first release; topics `wow-addon`, `world-of-warcraft` set then).

**Website:** https://parzelles-addon.myazerothlife.com, live since 2026-11-10 (Tim's Pages brief, `designer-briefs/parzelle-pages-readme.md`). GitHub Pages is on, serving `main` `/docs`, with custom domain `parzelles-addon.myazerothlife.com`. DNS already pointed at GitHub. The certificate is approved and HTTPS is enforced, the same as Andric's site. No GoatCounter: Andric's site has none.

**Current release: `v0.2.4` (2026-12-07, released at Tim's request), https://github.com/ninepointlabs/parzelles-addon/releases/tag/v0.2.4.** Tag on `00a7b67`; Forever 1.60.1.71309 / Interface 16001 (no `.toc` change); release run 47931533516 passed; zip 196 KB. Change: new **Refresh** button on the mage bar (`UI/RefreshButton.lua`, cell 2; Buff moves to 3, Hand out to 4): left-click eat, right-click drink, middle-click / key both (`/use bag slot` lines; both = two lines in one macrotext). Picks = `Consumables.BestFor("food"/"water")` (Quick Bar's pick; never buff food). Split icon with the picked items' own icons; a half dims when you have none; `F n · W n` underneath. `char.refresh = { enabled = true, key = nil }`; `/parzelle refresh [key|debug]`; Settings › Mage buttons. Tests 46/46. Unconfirmed in game: eating and drinking from one macro press on Forever.

**Previous release: `v0.2.3` (2026-12-07, released at Tim's request), https://github.com/ninepointlabs/parzelles-addon/releases/tag/v0.2.3.** Tag on `9bef10f`; Forever 1.60.1.71309 / Interface 16001 (no `.toc` change); release run 47930292151 passed; zip 193 KB. Change: the Conjure button makes both: **left-click food, right-click water**, Shift+click mana gem (falls back to the plain click if no gem spell), key binding and middle-click = whatever you're shortest on (gem → water → food; the override binding now clicks `MiddleButton`). No plain `type`/`macrotext` (no stale fallback). Custom split icon from Blizzard's own icon textures (no new art files): food centre-crop on the left half, water on the right, 2 px divider; a half is bright while below its target and dimmed when stocked; a 14 px gem badge when out of mana gems; accent border when anything's needed. Tests 45/45. Unconfirmed in game: middle-click / `MiddleButton` override binding on Forever, and how the half crops look.

**Previous release: `v0.2.2` (2026-12-07, released at Tim's request), https://github.com/ninepointlabs/parzelles-addon/releases/tag/v0.2.2.** Tag on `21020a8`; Forever 1.60.1.71309 / Interface 16001 (no `.toc` change); release run 47926310153 passed; zip 192 KB. Change, from Tim after testing v0.2.1: ordinary trades stay empty. **Refreshments trade** on player right-click menus (`Menu.ModifyMenu` tags `MENU_UNIT_PLAYER/TARGET/FOCUS/PARTY/RAID_PLAYER/RAID/FRIEND/CHAT_ROSTER/GUILD`, same hook as The Terminal List) opens a trade with that player that fills with their class amounts. Chat names are matched to target, focus, mouseover or group; not shown on yourself, NPCs, enemies or unmatched names. `share.autoFill` ("Also fill ordinary trades") defaults off; schema 3 switches a saved `true` off once. Unconfirmed in game: that Forever's menus carry the entry, and that `InitiateTrade` from a menu click works. Tests 45/45.

**Previous release: `v0.2.1` (2026-12-07, released at Tim's request), https://github.com/ninepointlabs/parzelles-addon/releases/tag/v0.2.1.** Tag on `dd7dcef`; Forever 1.60.1.71309 / Interface 16001 (no `.toc` change); release run 47924973007 passed; zip 191 KB. Change, from Tim after testing v0.2.0: every trade window fills itself with the partner's class amounts when it opens, whoever opened it (`share.autoFill`, on). The old group-only / anyone gating (`autoOffer`, `autoOfferAnyone`) is gone. The Hand out button is now optional and off by default (`share.button`, new key, so existing characters get `false`); `/parzelle share toggle` and Settings › Supplies turn it on. Tests 45/45.

**Previous release: `v0.2.0` (2026-12-07, released at Tim's request after the push; Tim tests it via OmaForge), https://github.com/ninepointlabs/parzelles-addon/releases/tag/v0.2.0.** Tag `v0.2.0` is on `b3c8b54`. Before tagging, `omaforge clients` reported Forever `1.60.1.71309` / Interface `16001`, so the `.toc` files were left alone. Release workflow run 47902112167 passed; assets `ParzellesAddon-v0.2.0.zip` (192 KB; TOC `## Version: v0.2.0`, no `docs/`, `content/`, `research/`, `tools/` or `tests/`) and `release.json` (flavor `forever`, interface 16001). Update with `omaforge update -c forever`. Brief: Tim's 12:55 PM CT `designer-briefs/parzelles-addon-buffs-consumables.md`, buff scope approved 1:07 PM CT. What changed:
- **Buff button** replaces the Arcane Intellect button (`Modules/Buffs.lua`, `UI/BuffButton.lua`). Pocket Buffs-style behaviour, reimplemented from scratch (Pocket Buffs is All Rights Reserved; none of its code or art used). One next action: my watched buffs missing or under the warning time (60 s; 30/60/120) → buff food (XP food first while leveling) and weapon oil/lure (out of combat, not mounted) → others out of combat (group nearest first, target, friendly nameplates). Armor family (Ice/Frost/Mage, one at a time, choice or Auto), Ice Barrier for Frost (waits for its cooldown), Amplify/Dampen watched but off (group only), Mana Shield/Fire Ward/Frost Ward not on it, no other classes. Rank that lands (≤ 10 above target level, cast as "Spell(Rank N)"), Intellect skipped for no-mana classes, PvP-flagged skipped unless I am, "Intellect" (scroll) counts as covered, Brilliance only if known + Arcane Powder + `brillianceMin` party members. Shift-click / refused cast (not out of mana) = skip 2 min. Sound when my buff drops, Camp Benefits ding (both on). Hidden when idle unless the bar is unlocked or `/parzelle buff test`. Keeps v0.1's `intellect.*` keys (enabled, key, brilliance, brillianceMin), so an existing key keeps working.
- **Mage bar** is locked by default now: Move bar / Done (`/parzelle bar move|done`).
- **Consumables** (`Modules/Consumables.lua`, `UI/QuickBar.lua`, `UI/SupplyControl.lua`): ForeverConsumables (Loyftwa, CurseForge 1715128, All Rights Reserved) behaviour reimplemented, no code, art or libraries copied. Bag scanner (known classic IDs + tooltip rules; no raw meat, trade goods or Hearthstone), Quick Bar (10 categories, secure `/use bag slot`, counts, cooldowns, horizontal/vertical, collapse, lock, keep-empty, smart stacks, buff food profile Auto/Tank/DPS/Healer/Fishing + favorites; on by default), supply control (Conjure Water / Conjure Food, badges, scale, lock; off by default). Conjure button: right-click water, Shift+right-click food; left click unchanged (gem → water → food against unchanged targets).
- **Hand out** class rules (Priest 60/20; Mage/Warlock/Druid/Paladin/Shaman 40/20; Hunter 20/40; Warrior/Rogue 0/40), partner class from the trade unit or by name (target, mouseover, focus, group, guild, friends, `classCache`; "First Last" vs first word), flat `share.water/food` fallback, "Fill the trade window automatically" (on), chat for class + amounts, short stock and unknown class. Settings › **Supplies** (new tab).
- **Reminders**: one source of truth. Intellect/armor/Ice Barrier aren't popped up while the buff button watches them.
- **Learn the Mage removed:** `UI/Panels/Learn.lua`, `Modules/Learn.lua`, `Data/Learn.lua` (171 KB), the Learn tab, `/parzelle learn`, lesson toasts and first-spell hints, `docs/img/learn.webp`. Rotation priorities, CC/Mana notes and leveling tips moved to `content/play.json` → `Data/Play.lua` (51 KB); `content/learn.json` deleted (in history at `v0.1.1`). Leveling › Path now lists all the spec's leveling tips.
- **SavedVariables schema 2** (`DB.Migrate`): additive only; `char.learn` kept; `window.tab = "learn"` → `"home"`. New keys: `buffs`, `supply`, `quickBar`, `mageBar.locked`, `share.autoFill/useClassRules/classRules`, account `classCache`. Nothing imported from PocketBuffsDB or ForeverConsumablesDB.
- Tests: 45/45 (`lua5.1 tests/run.lua`), including migration, buff queue priority, class rules, consumables, Quick Bar and "Learn is gone".
- **Disable Pocket Buffs and ForeverConsumables** in game while using this (two buff bars, two trade fills otherwise).
- Website: the Learn quest became "A Well-Stocked Pack"; meta descriptions, the mage-bar copy and tips updated. The Home and mage-bar screenshots are still v0.1 (Home shows a "new lessons" row): fresh shots needed.

**Not done (not authorized):** no email or social posts, and no more tags or releases until Admin says so. v0.1.0 and v0.1.1 went out without Tim's OK. Before any future tag, re-run `omaforge clients` and bump `## Interface` in both `.toc` files to match.

**Tim's decisions (2026-11-10, 8:11 AM CT):**
1. Keep the name Parzelle's Addon, the slash commands `/parzelle` and `/mage`, and the repo `ninepointlabs/parzelles-addon`.
2. Commit straight to `main`, with no tag or release until Tim asks. Tim then asked for v0.1.0 and the topics the same morning.
3. Leveling focus is Frost (the picker recommends it). TBC-only rows such as Water Elemental and the Shattrath portals stay out.
4. The Conjure button makes whatever she's lowest on: mana gem first, then water, then food. This is the built behaviour: gem if she has none, otherwise water below its target, otherwise food.

## What works (verified headlessly, 2026-11-10)

| Check | Result |
|---|---|
| `lua5.1 tests/run.lua` | **37/37 pass**. A strict WoW mock loads every TOC file. It renders all 8 screens and every sub-tab for Arcane, Fire and Frost at levels 8, 24 and 60, plus a level-8 character with no talents and no spec. |
| `python3 tools/mage-changes-poller/tests/test_poller.py` | **4/4 pass** |
| `python3 tools/build_data.py --check` | up to date |
| `python3 tools/ivcalc.py` | all 22 build links decode. Every level-60 build totals exactly 51 points; Wowhead's Frost "Leveling 1-33" is a 24-point build by design. |
| Lua syntax | every `.lua` file loads |
| CI | `.github/workflows/test.yml` runs on PRs; `release.yml` uses the BigWigs packager to build the zip and `release.json` on `v*` tags (not triggered) |

**What the tests cover:**
- Spec picker and the "no talents yet" path (it recommends Frost as the safest leveling spec).
- A/B profiles and dual-spec auto-switch.
- Stat parsing with per-spec school damage, weights, upgrade compare, tooltips and bag highlights.
- Faction-filtered training, and Skyborne class quests (Boughs in the Wind).
- Every rotation step's condition and spell name, plus the level-8 "known spells only" rule.
- Conjure classification, stock counts and pick order; the conjure button's secure attributes, key binding and combat freeze; Super/Meta refused.
- Portals: own faction only, the secure travel bar, and the hearth tip.
- Arcane Intellect button: next player missing it, Warriors/Rogues skipped, out-of-range reason, Brilliance only when known and 3+ need it, combat freeze, strangers by `/targetexact`, key binding.
- Hand out: the trade plan (best usable rank by required level, split stacks, slot limit, no water for non-mana classes), queue order (unserved, then lowest mana), one click → `InitiateTrade`, the trade fills on `TRADE_SHOW`, a completed trade marks the person done, strangers get nothing automatically, too-far handling, the opt-in whisper/party line, and the menu.
- Polymorph timer, early-break warning and hidden-aura fallback.
- Fight summary, reminders, What's new, lessons, the map pin, Settings › About (Parzelle Starfall), slash commands and events.
- A check that no "Priest" or "Andric" text appears anywhere in the window.

## Features (v0.1.0 on the branch)

- **Window:** same as Andric's v0.2.x. 7 grouped screens since v0.2.0: Home · Play (Rotation, Gear) · Progress (Leveling, Talents) · What's new · Settings (v0.1 had an 8th, Learn the Mage). It keeps the search box, the "Sources & notes" popups, and the spec pill plus A/B profile in the header.
  - Rotation sub-tabs: Solo · Dungeon · Raid · **Crowd control** · **Mana**.
  - Leveling sub-tabs: Path · Zones & dungeons · Trainer · Class quests · Riding & gold · **Portals & teleports**.
  - Settings sub-tabs: General · **Mage buttons** · **Supplies** (v0.2.0) · Tooltips & bags · Reminders · About the data · About.
  - Palette per spec: Arcane violet/blue, Fire ember orange/gold, Frost ice blue/white.
- **Conjure button** (`UI/ConjureButton.lua`, `Modules/Conjure.lua`):
  - It's a secure action button running its own `/cast <spell>` line (`type=macro` + `macrotext`), so you get your highest known rank. v0.1.0 used `type=spell`, which is what failed to cast for Andric on Forever (his v0.1.4 → v0.1.5 fix); switched to match his working button. Not a player macro, no `/click`.
  - Order: mana gem if you have none, then water below its target, then food. Default targets are 20/20/1, set in Settings.
  - It's re-aimed out of combat only and shows stock counts.
  - Key: Settings › Mage buttons › Set key, applied with `SetOverrideBindingClick`. No key is bound by default, Super/Meta combos are refused, and there are no macros, no `/click` and no `Bindings.xml`.
  - It nudges you on Home and after login when stock is low.
- **Mage bar** (`UI/MageBar.lua`): Conjure · Arcane Intellect · Hand out side by side, one drag strip, position in `mageBar.point` (takes over v0.1.0's `conjure.point`). Layout changes only out of combat. `/parzelle bar` resets it.
- **Arcane Intellect button** (v0.1; `UI/IntellectButton.lua`, replaced by the buff button `UI/BuffButton.lua` in v0.2.0), ported from Andric's Fortitude button:
  - Same order (you, group nearest first, target, friendly nameplates), same `/cast [@unit,help,nodead]` macrotext, `/targetexact` for strangers, re-aimed out of combat only, the same per-press diagnostics and `debug`.
  - Mage changes: skips Warriors and Rogues (class, not current power type). Uses **Arcane Brilliance** only if the spellbook has it and 3+ party members need the buff (party only, not raid); a setting turns this off.
  - Key: Settings › Mage buttons › Set key or `/parzelle buff key`; none by default.
- **Hand out button** (`UI/ShareButton.lua`, `Modules/Share.lua`):
  - Left-click: `InitiateTrade` with your target (a friendly player) or the next unserved group member, lowest mana first. Right-click: a menu of the group with mana %, "Tell the group" (only if turned on), "Start over" and Settings.
  - On `TRADE_SHOW` it fills the trade: the best rank each person can use (item required level vs `UnitLevel("NPC")`), default 20 water + 20 food, food only for Warriors and Rogues, splitting stacks as needed, max 6 slots. You press Trade.
  - Auto-offer: on for group members who open a trade with her, off for strangers. Strangers can still be filled with the "Add food & water" button under the trade window, which also covers any refused auto-fill.
  - A completed trade marks the person done for 15 minutes (`TRADE_ACCEPT_UPDATE` 1/1 or `ERR_TRADE_COMPLETE`, then `TRADE_CLOSED`).
  - Optional chat line, off by default: "Tell the group" in the menu, plus a whisper when you click someone who's too far. Only ever sent from a click.
- **Portals & teleports:**
  - Your faction only; the other faction's spells are never listed.
  - Each entry shows "Known", "Train it" or "Unlock at N", plus reagent counts flagged "not confirmed for Forever" and a hearthstone tip.
  - Clicking is done on a separate **travel bar** of secure buttons (now `/cast` macrotext, same reason as the Conjure button). It is its own top-level frame, so the main window never holds protected frames and stays closable in combat.
- **CC tracker** (`Modules/CC.lua`):
  - Shows your Polymorph target and time left on the on-screen helper, and warns if it breaks early.
  - Lists Frost Nova, Counterspell and Cone of Cold cooldowns.
  - Uses `UNIT_SPELLCAST_SENT`/`SUCCEEDED` plus aura reads on target, focus, mouseover and nameplates, with no combat log. Hidden values show as "timer hidden".
- **Rotation:**
  - Solo, Dungeon and Raid priorities per spec, with new conditions: `frozen_or_proc`, `stacks_below`/`stacks_at_least`, `target_frozen` and `manual`.
  - Shows only known spells; spells you can train show "Train it"; talents appear only once taken.
  - Post-fight chat summary with Mage mana tips. Advice only.
- **Other screens:**
  - Gear: per-spec school damage weights; Mages use cloth, staves, daggers, 1h swords and wands.
  - Talents: builds drawn on Forever's real trees, from Icy Veins and Wowhead.
  - (v0.1 only) Learn the Mage: 49 spells, 36 talents, 25 mechanics, 44 lessons. Removed in v0.2.0.
  - Reminders: Arcane Intellect, armor, Ice Barrier (Frost), conjured stock, reagents and wand, plus a Dampen/Amplify Magic tip.
  - What's new: change poller in `tools/mage-changes-poller`, with an example systemd timer that is **not enabled**.
- **Slash:** `/parzelle` (alias `/mage`). Includes `spec arcane|fire|frost`, `profile A|B`, `portals`, `cc`, `mana`, `conjure [key|debug]`, `buff [key|debug|test]`, `share [menu|reset|toggle]`, `bar [move|done]`, `supplies`, `quickbar [reset]`, `scan` and `about`. (`learn` removed in v0.2.0.)

## Install / test in game on TUF

```sh
cd ~/Projects/parzelles-addon
tools/install-dev.sh            # copies to …/_forever_/Interface/AddOns/ParzellesAddon
python3 tools/build_data.py     # regenerate Data/*.lua (--check fails if stale)
lua5.1 tests/run.lua            # headless tests
```

In game, `/reload` and then `/parzelle`. You can check the client with `/run print(GetBuildInfo()) print(WOW_PROJECT_ID)`.

## Client check

| | Value |
|---|---|
| `omaforge clients` on TUF (2026-11-10) | Forever `1.60.1.70862`, Interface `16001`, path `~/Games/battlenet/drive_c/Program Files (x86)/World of Warcraft/_forever_` |
| `.toc` Interface used | `16001` (matches), in `ParzellesAddon_Forever.toc` and the identical `ParzellesAddon.toc` |
| Runtime guard | runs only when `WOW_PROJECT_ID == 18` (`WOW_PROJECT_CAMELOT`) and prints a message otherwise |

Re-run `omaforge clients` before any tag.

## Research

- `research/` holds `NOTES.md`, `sources.md`, the fetch helpers, `data.json`, `item_sources.json`, `talents_mage.json` (70862) and `talents_mage_70755.json` (needed for older Icy Veins links).
  - `data.json` is merged from two extraction passes; every record has `source_url` and `checked`.
  - Contents: 49 spells including 13 teleports/portals, 44 quests all with IDs, 22 builds, 28 gear rows, 9 wands, 31 conflicts and 26 gaps.
- **`research/raw/` (11 MB) is gitignored**, the same decision as Andric's Addon: the pages are third-party copyrighted HTML. They stay on TUF only.
- **Icy Veins build links:** each character after `#tc-` is one talent point, given by that talent's `urlId` in the calculator data for the link's version. `tools/fetch_talents.py` now stores `url_id`, and `tools/ivcalc.py` decodes and validates the links. Prerequisite arrows (e.g. Arcane Power needs Presence of Mind) aren't in the tree data, so they aren't validated.
- **Teleport: Dalaran (Tim, 2026-11-10: keep, flag unconfirmed):** its facts (Alliance, level 50, Rune of Teleportation) come from one db.icy-veins page. A research agent fetched that page once with a full browser user-agent to get past a Cloudflare challenge. The records in `data.json` carry `unconfirmed` and a `flag`, and Leveling › Portals & teleports shows the flag next to the spell.

### Gaps the addon flags instead of filling (full list in Settings › About the data)

- Portal/teleport reagents (Rune of Teleportation/Portals) aren't confirmed for Forever (only Dalaran's is), and the reagents have no item IDs.
- Forever's conjured water and food names and item IDs are unknown, so the addon recognises conjured items from their tooltip text ("Conjured Item" plus what they restore). Mana gem item IDs are missing except Mana Ruby 8008.
- Flamestrike's learn levels, the trained ranks of Ice Barrier, Blast Wave and Ice Lance, and the Detect Magic and Arcane Brilliance levels.
- Aura IDs for procs (Missile Barrage, Clearcasting, Heating Up, …). The helper matches these by name.
- Per-rank training costs; only the ~206–207g total for 1–60 is known (foreverguide.net summary).
- Leveling gear past 30, pre-raid and raid best-in-slot (the BiS pages are empty placeholders; raids open Dec 9), enchants, and the Destroy Morphaz reward IDs.
- Skyborne riding: trainer and vendor Genn Fairweather is now sourced from Wowhead. Thendal Village and Shen'dar Village don't appear in any source; Valanaar does.

### Conflicts shown in game (31; main ones)

- Arcane Blast duration: 8 s (deep dive) vs 18 s (launch, which the addon uses). Its cast time is also uncertain.
- Mana gems: Conjure Mana Agate/Jade/Citrine/Ruby vs "Conjure Mana Gem" vs the spell "Mana Gems" (1318827).
- Level 40 vs 50 for Teleport: Dalaran, Portal: Darnassus and Portal: Thunder Bluff.
- Intellect per 1% crit: 54 vs 59.5/60.
- Combustion charges: 3 vs 4.
- Several spell IDs: Ice Lance, Precision, Arcane Wrath, Ice Barrier, Conjure Water.
- The low-rank proc penalty: `NOTES.md` says it applies, but the launch notes removed it except for Blizzard. The addon follows the launch notes.
- Wowhead's `frost/leveling-tips` page is TBC content, and the Mage `/overview` pages are modern retail. Nothing was imported from either.

## Decisions and assumptions

- **Name and identity** follow the brief's defaults: Parzelle's Addon, `ParzellesAddon`, `ParzellesAddonDB`/`ParzellesAddonCharDB`, `/parzelle` + `/mage`, `X-Website` set to the GitHub URL until the site is live. Commits use `179739321+ninepointlabs@users.noreply.github.com`. No Ace3; Blizzard API only.
- **No talents yet (level < 10):** you can still pick a spec, and the advice follows it. Frost is marked "recommended for leveling" and Arcane is mentioned as viable.
- **Gear weights** use the same rule as Andric's: (n − rank + 1)/n from each spec's stat priority, with 10 points per 1% hit/crit (an addon assumption you can change). Spell damage counts all schools plus your own; other schools are shown but not weighted. Healing power doesn't count for a Mage.
- **Travel bar instead of in-window cast buttons:** this keeps protected frames out of the main window, which has to stay closable in combat.
- **Rotation thresholds** come from the sources: Evocation at ~5% mana (Icy Veins), wand when the target is below 15% (Icy Veins Fire). Pyroblast fires at 3 Heating Up stacks. Raid rotations are flagged as pre-raid guidance.
- **Skyborne race token:** the client race string isn't researched, so anything containing "Skyborne" maps to Skyborne.
- **Website (`docs/`):** same OmaForge-style CSS/JS; art is linked, not copied. Sections: hero, Conjure button spotlight with a demo, quest log, "The Mage Who Started It All", loot window and tavern FAQ.
  - Other players' names must be pixelated when screenshots are added.
  - `docs/` is excluded from the zip, and `docs/CNAME` = `parzelles-addon.myazerothlife.com`. Tim chose the hyphenated domain on 2026-11-10 (was `parzellesaddon`); every link in the site, README, STATUS and the addon's About page uses it. The `.toc` `X-Website` stays the GitHub repo, the same as Andric's.
  - Real screenshots since 2026-11-10 (Tim's 10:09–10:48 AM shots, copied as webp to `docs/img/`; originals untouched): Parzelle's portrait (hero + "The Mage Who Started It All"), Home, Rotation, Leveling path, Talents, Learn, What's new, and the mage bar with the Arcane Intellect tooltip. Still placeholders: Gear (the shot showed Staff of Orgrimmar to an Alliance character, fixed in `b526bfb`; needs a fresh shot), the helper with a Polymorph timer, Portals & travel bar.
  - Flavour names (Innkeeper "Emberwick", item names) are invented for the site.
- **autonomix-cli** isn't listed, because this addon ships no Linux executables.

## API limits for buff & share (checked against wow-ui-source@forever, 2026-11-10)

- `InitiateTrade`, `C_Container.PickupContainerItem` and `SplitContainerItem`, and `CheckInteractDistance`: not restricted (`SecretArguments = "AllowedWhenUntainted"` only).
- `ClickTradeButton`: not in the generated API docs, so its restrictions are unknown. The automatic fill runs from a timer after `TRADE_SHOW`, not from a click. If Forever refuses it, the addon prints a line and the "Add food & water" button under the trade window does the same fill from a click.
- `AcceptTrade` is `C_SecureTransfer.AcceptTrade`, `HasRestrictions = true`: the final Trade click stays the player's. The addon never calls it.
- `SendChatMessage` has `HasRestrictions = true`: the party/whisper line is click-only and off by default.
- Trade range is `CheckInteractDistance(unit, 2)` (about 11 yards); out of range, nothing opens.
- **Arcane Brilliance:** no Forever source mentions it. It appears only in Wowhead's TBC 61–70 trainer table (rank 2 at 70) and as a recorded research gap. It's used only if the spellbook has it, by name.
- **Ritual of Refreshment:** same TBC table only (level 70). Not added.

## Still to check in game

0. **v0.2.0 (disable Pocket Buffs and ForeverConsumables first):**
   - Buff button: missing armor / Intellect / (Frost) Ice Barrier drive it; group next; a nameplate stranger; no offer to a PvP-flagged stranger while unflagged; Shift-click skip; frozen in combat; a lower rank cast as "Arcane Intellect(Rank 2)" on a low-level player actually casts.
   - Does `shift-type1 = "stop"` really do nothing on Forever (it's a stock SecureActionButton type in Blizzard's UI source)?
   - Buff food and weapon oil: does `/use bag slot` + `/use 16` apply an oil on Forever? Are Well Fed / weapon enchant times readable (`GetWeaponEnchantInfo`), or secret?
   - Is the Camp Benefits buff named exactly "Camp Benefits"? (From the brief; not in the research.)
   - Quick Bar: potion / water / food used from bags without a taint message; hidden when disabled; categories right for Forever items (`/parzelle scan`).
   - Trade with a Priest vs a Warrior: different amounts. Does `UnitClass("NPC")` give the partner's class on Forever, or does the name matching kick in? Accept Trade stays your click; announce stays off.
   - Learn tab, `/parzelle learn` and lesson toasts gone; every other tab renders.

1. **Conjure button:**
   - Does the `/cast` macrotext cast the highest rank on Forever (as it does for Andric's Fortitude)?
   - Does the override key binding work?
   - Does the tooltip classifier recognise Forever's conjured water, food and gems? `/parzelle conjure debug` shows counts and spells.
2. **Travel bar:** does a click cast each teleport/portal?
3. **Arcane Intellect button:** casts on self, party and a stranger (`/targetexact`); Warriors/Rogues skipped; the key binding works.
4. **Hand out:** does a click open the trade? Does the automatic fill work after `TRADE_SHOW`, or does the game refuse `ClickTradeButton` without a click (then the "Add food & water" button must be used)? Does the required-level rank pick give a low-level friend the right water? Does "done" get marked after a completed trade?
5. **Polymorph tracker:** are aura `expirationTime` values readable on Forever, or secret?
6. **Rotation stacks:** is the Arcane Blast stack a buff or a debuff (a recorded conflict)? The engine checks both. Also check the Heating Up stack count.
7. **Race token** for High Order Skyborne (`/run print(UnitRace("player"))`) and the Skyborne class quests' IDs (93791, 93797) being marked done.
8. **Dual spec at 40,** the window layout, bag overlays, map pins, and Lua errors (`/console scriptErrors 1`).
