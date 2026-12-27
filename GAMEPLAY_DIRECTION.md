# Deep Mine gameplay direction

## Product direction

Deep Mine should become an exploration-and-progression mining adventure. It is not intended to become a combat game. Action is a supporting accent: short, readable moments of pressure during mining or exploration, not a separate combat loop.

## Preserve the current foundation

The following systems remain part of the game and must not be removed or silently rebalanced while new systems are added:

- Mining, selling, pickaxe upgrades, bag upgrades, and rebirth.
- Mine unlock requirements and ore rarity/value progression.
- First-visit rewards, hidden treasure rooms, ore collection/discovery, and mine-specific goals.
- Daily goals, achievements, quests, offline rewards, and the rebirth shop.
- The Ancient Core boss-ore event and existing mining feedback/effects.
- PC/mobile input, localization, autosave, and monetization boundaries.

## Design pillars

1. **Explore:** Each mine should have memorable routes, optional side spaces, environmental landmarks, and secrets worth finding. New areas should offer discovery, not just higher-value ore.
2. **Progress with choices:** Upgrades should create understandable playstyle choices (for example, reach, movement, value, or utility) without making any existing save invalid. Avoid changing the live rebirth economy until real R2-R10 playtest data is available.
3. **Light action, not combat-first:** Keep action attached to mining and exploration. Examples for future design are timed mining windows, environmental hazards with clear safe routes, or a short weak-point phase for the existing Ancient Core. Avoid adding a general weapon/combat progression system.
4. **Clear feedback:** Every objective should tell the player what to do, where to go, why it matters, and what was earned. HUD elements must adapt to viewport size and avoid covering one another.
5. **Respect player time:** Optional secrets and side objectives should add variety without blocking the main progression path or requiring purchases.

## Implementation order

### Phase 1 — usability and stability
- Fix the tutorial banner overlap on wide, medium, and narrow viewports.
- Check that the status panel, bag panel, quick actions, tutorial, feedback toast, and mobile controls do not cover one another.
- Preserve existing IDs, remotes, save fields, and gameplay rules.

### Phase 2 — exploration loop
- Audit existing mine layouts, hidden rooms, treasure triggers, and mine goals.
- Add optional exploration objectives to existing spaces before adding new currencies or permanent stat bonuses.
- Make discoveries visually distinct and record them through the existing collection/discovery data where possible.

### Phase 3 — progression choices
- Review existing rebirth-shop effects and upgrade paths for meaningful trade-offs.
- Add new choices only where they create different decisions, not merely larger numbers.
- Validate all economy changes with simulations and real playtests first.

### Phase 4 — light action moments
- Improve the Ancient Core into a short mining challenge with readable tells and a clear reward.
- Consider optional environmental challenges that can be bypassed safely.
- Keep the core loop focused on mining, discovery, and growth.

## Acceptance criteria

- Existing saves load without migration or lost progress.
- Existing remotes, UI IDs, and purchase/receipt handling remain compatible.
- New content does not change rebirth prices or paid benefits without separate approval and measured evidence.
- UI is checked at representative PC and mobile aspect ratios.
- Automated tests and build-freshness checks pass; Roblox Studio playtesting is reported separately.
