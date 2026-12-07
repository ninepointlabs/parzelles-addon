# content/play.json

Hand-written content for the **Rotation** tab (including its Crowd control and Mana sub-tabs) and the leveling tips on **Leveling › Path**. `tools/build_data.py` turns it into `Data/Play.lua`.

(v0.2.0 removed the in-addon Learn the Mage guide. Its lessons, spell and talent write-ups, first-spell hints, roles and common mistakes were dropped from the addon along with `content/learn.json`; they're in git history, last at tag `v0.1.1`.)

Rules (the weekly recheck must keep to them):

- Only facts from `research/data.json` or the archived pages behind it. Every entry lists `sources`.
- Anything not stated by a source, stated by only one third-party site, or conflicting between sources gets `"unconfirmed": true` and a short `"flag"`. The addon shows the flag in-game.
- Don't invent numbers (costs, coefficients, cooldowns, durations).
- Spell names must match `data.json` names exactly (`spells_by_level[].name` without " (talent)", `teleports_portals[].name`).
- Never import TBC-era rows (Water Elemental, Molten Armor, Shattrath, levels above 60): Forever's cap is 60.

## Sections

`rotation`, `mechanics`, `leveling` (per spec: the first tip is the Path card, the rest are listed under it).

`mechanics[]` entries carry `"topic": "mana"` (shown on Rotation › Mana) or `"topic": "cc"` (Rotation › Crowd control).

`rotation.<Arcane|Fire|Frost>.<solo|dungeon|raid>` = `{ summary, kind: "damage", priority: [{spell, when, note}], tips, unconfirmed, flag, sources }`.

`when` must be one the engine (`Modules/Rotation.lua`) understands:
`always`, `manual` (listed for reading, never suggested by the on-screen helper, e.g. AoE or situational spells), `buff_missing`, `debuff_missing`, `ready`, `out_of_combat`, `in_combat`, `target_frozen`, `mana_above:N`, `mana_below:N`, `target_hp_below:N`, `proc:<Buff name>`, `frozen_or_proc:<Buff name>`, `stacks_below:<Aura>:N`, `stacks_at_least:<Aura>:N`. `spell: "Wand"` means "use your wand". `tests/run.lua` fails if a step uses anything else or names a spell the research doesn't know.

After editing: `python3 tools/build_data.py && lua5.1 tests/run.lua`.
