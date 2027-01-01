# Deep Mine UI & World Redesign

## Goal
Bring the in-game presentation closer to a polished Roblox mining simulator while preserving the existing progression, monetization, quests, saves, and mining loop.

## Current baseline (main: 68036f9274148470a9b670075ad8d3ec2f46161e)
- HUD has persistent Sell, Pickaxe, and Bag quick actions. On desktop they are visible; on touch they are in the collapsible menu.
- These quick actions teleport players from the mine to lobby pads, or directly execute the action while in a mine.
- Lobby stations already use ProximityPrompt (E on keyboard / Roblox prompt UI on touch), but are represented by neon pads and large boards rather than NPCs and shop counters.
- The Guide button is already hidden, although guide/tutorial state and related systems still exist.
- Special Shop is a client panel opened from the menu; monetization offers and ownership flows must be preserved.
- Bag upgrades already exist in Config.BAG_UPGRADES and server upgradeBag; capacity starts at 30 and is upgraded through the existing economy. Do not create a duplicate bag progression system.

## Target experience
### HUD
- Keep the always-visible HUD focused on essential status: coins, bag capacity/contents, current mine/progression, and compact active objective information.
- Remove redundant persistent Sell/Pickaxe/Bag quick-action buttons only after equivalent NPC interactions are live and verified.
- Remove the Guide shortcut from the menu. Preserve quest/tutorial progression data and onboarding logic until a replacement has been validated.
- Keep daily rewards, collection, settings, achievements, mine goals, and daily/weekly goals accessible through a compact, organized menu rather than a crowded button grid.
- Keep Special Shop accessible without a permanent screen button once its in-world NPC interaction is implemented. Preserve all product IDs, purchase prompts, pass ownership, and skin cycling.

### World stations and NPCs
- Replace the neon-pad/large-board presentation for Sales, Pickaxe, Bag, and Rebirth with themed, readable shop stalls and NPC-style characters.
- Each station must retain a server-authoritative ProximityPrompt with server-side distance validation.
- Sales NPC: open/confirm sale and show bag contents/value before selling; never silently discard ores.
- Pickaxe NPC: show current tier, next upgrade, cost, and effect; preserve existing server validation and upgrade table.
- Bag NPC: show current capacity, next capacity, cost, and effect; extend existing bag upgrade progression rather than duplicate it.
- Rebirth station: preserve hold interaction and all reset/reward rules.
- Special Shop NPC: open existing Special Shop UI through a client event; never bypass MarketplaceService purchase flows or ownership checks.
- Mine gates remain clearly identifiable and retain unlock requirements and teleport behavior.

### Bag progression
- Keep existing saved BagCapacity and Config.BAG_UPGRADES compatible.
- Improve the presentation first: capacity progress, current/next capacity, price, and a clear full-bag warning.
- Consider additional capacity tiers only after reviewing the economy/progression curve and migration compatibility. No existing player's capacity may be reduced.

## Implementation sequence
1. **Audit and interaction contract**: map all station prompts, remotes, quest targets, mobile prompts, and monetization paths. Add regression checks before moving UI controls.
2. **Station visual pass**: create themed NPC/stall visuals while retaining current ProximityPrompt behavior and exact server validation.
3. **Interaction panels**: connect Sales/Pickaxe/Bag NPCs to clear contextual panels; retain server-side purchase/sale authority.
4. **Special Shop NPC**: connect an in-world NPC to the existing Special Shop panel and remove the permanent menu shortcut only after parity tests pass.
5. **HUD cleanup (done 2026-12-30)**: removed the redundant Sell/Pickaxe/Bag quick-action buttons and the menu toggle. The remaining five menu buttons form a two-row grid, and Guide stays in the upper-right HUD outside the menu. The web preview mirrors the two-row menu. (Menu layout and Guide placement were superseded by step 8.)
6. **Bag progression polish (done 2026-12-30)**: the HUD status panel now shows a bag capacity progress bar, current/next capacity with price, a max-capacity label, and a red full-bag warning. The web preview mirrors the same values and colors. Existing saved BagCapacity data and BAG_UPGRADES tiers are unchanged; additional tiers were not added. (The capacity widgets moved into the right-side bag panel in step 8.)
7. **World polish and QA (done 2027-01-01)**: added shop architecture and props to all five vendor stalls (counter trim, station displays, hanging lantern, arch sign), gate arches with crest lights for Deep/Lava/Frost, corrected gate board faces and offsets, a lobby walkway network with spawn arch and `로비 안내` directory board, moved `MineBeacon` to the main mine entrance, and added matching entry portals and floor runner lines to all four mines. The web 3D preview mirrors the stalls, gate arches, paths, back-wall `DEEP MINE` sign, colored lantern lamps, mine wall ribs, floor guide lines, and raised labels. In portrait web previews (432×659), the camera widens its lens so both shop rows fit on screen and labels stay inside 8px edges, below the top HUD cards, and stacked when they overlap; the 1280×720 desktop camera is unchanged. Existing features, DataService schema, RemoteEvents, game pass IDs, server distance checks, ProximityPrompt flows, sale confirmation, PBR/sky IDs, and tests were preserved; browser checks covered the lobby, all four mines, and 432×659 touch layout. Studio/device rendering remains on the checklist.
8. **Stage 2 HUD/UI redesign (done 2027-01-01)**: reorganized the HUD into a 190px left status panel, a top-center `Objective` card (desktop y8, compact y206) that now owns the quest labels and progress bar, a right bag panel that always shows capacity, next upgrade, progress bar, and sale total even when collapsed (86px collapsed, rows at y62, expanded height follows row count), a neutral 2x3 menu grid at bottom-left on desktop, and the Guide button inside the Objective header. Added a five-slot hotbar dock with key pills, equipped/selected colors, and an Inventory button; the inventory popup now uses the shared `makePopupPanel` chrome. All popups share the title accent bar and rounded surface. Compact layout triggers below 980 virtual width; tall compact layouts (virtual height >=760) lift the hotbar by 152 physical pixels and move the toast, world prompt, and first-touch hint clear of it. The web preview mirrors the structure, popup chrome, compact/lifted classes, and `--hotbar-bottom` variable. Existing server validation, ProximityPrompt flows, sale confirmation, progression, DataService schema, RemoteEvents, game pass IDs, PBR IDs, and skybox IDs are unchanged.

## Non-negotiable compatibility checks
- Preserve player data and existing DataService schema.
- Preserve all ore IDs, rewards, sell totals, bag capacity, pickaxe power, rebirth shop, quests, achievements, daily/weekly goals, treasures, exploration events, and game passes.
- Keep all important actions server-authoritative and validate proximity on the server.
- Test keyboard, gamepad/touch prompt behavior, narrow mobile screens, respawn, rejoin, and remote spam.
- Do not claim Studio/device validation unless it has actually been performed.
