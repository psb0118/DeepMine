# Deep Mine growth restructure design

Status: implemented and verified (2027-01-02). This document links the four unfinished core growth items to the current code and fixes save-compatibility rules before code changes. Implementation files, test counts, and build hash are listed at the end.

## Goals and constraints

- Change the growth structure without invalidating existing saves.
- Keep `DeepMine_PlayerData_V2`, `DATA_VERSION = 4`, the 11 existing RemoteEvents, and existing economy formulas where a new rule does not require a change.
- New save fields are optional and get safe defaults when missing. Old saves load with no migration step.
- Roblox server, Roblox client, web preview and tests must use the same rules and text.

## Current code map

| Area | Current code |
| --- | --- |
| Pickaxe data | `Config.PICKAXE_UPGRADES`, `Config.PICKAXE_TIERS`, `Config.maxPickaxePower`, `DataService.sanitize` (`PickaxePower`) |
| Pickaxe upgrade | `Main.upgradePickaxe`, `Client` station panel, `web/core.js upgradePickaxe` |
| Rebirth | `Main.rebirth`, `Main` RebirthPad prompt, `Client` status/shop/preview UI, `web/core.js rebirth` |
| Mine unlock | `Config.MINE_AREAS[].Required`, `Config.mineUnlockedAtRebirth`, `Config.nextLockedMine` |
| Shop | `Config.REBIRTH_SHOP`, `Client` shop panel, `web/ui.js` shop panel |
| Save | `DataService.defaults/sanitize`, `web/core.js sanitize`, `Config.DEFAULT_DATA` |

## 1. Pickaxe 20 tiers

- Keep `PickaxePower` as the single saved value and damage value. No new required pickaxe index field.
- Keep the existing five early tiers and their costs unchanged: tier 1–5 have power 1, 2, 3, 5, 8. Add 15 tiers with power 9–23, for 20 named tiers total.
- An existing save keeps its exact power and maps to the matching tier (for example old max power 8 is now tier 5/20). Old saves do not lose damage or progress.
- `Config.PICKAXE_TIERS` holds all 20 names in Korean and English. `Config.pickaxeTierForPower(power)` and `Config.pickaxeTierPower(tier)` are shared by HUD, preview, and rebirth checks.
- `Config.PICKAXE_UPGRADES` keeps the current first four costs (450 / 1,350 / 4,800 / 12,000) and adds 15 higher costs for tiers 6–20.
- The `PickaxeMax` achievement goal changes from power 8 to the new maximum power 23. Saves that already unlocked it stay unlocked. Existing progress below 23 continues from the saved power value.

| Tier | Power | Cost to reach |
| --- | --- | --- |
| 1 | 1 | starter |
| 2 | 2 | 450 |
| 3 | 3 | 1,350 |
| 4 | 5 | 4,800 |
| 5 | 8 | 12,000 |
| 6–20 | 9–23 | 20,000 / 32,000 / 50,000 / 76,000 / 115,000 / 170,000 / 250,000 / 360,000 / 520,000 / 740,000 / 1,050,000 / 1,500,000 / 2,100,000 / 2,900,000 / 4,000,000 |

## 2. Mine-specific minimum rebirth tier

- Each mine in `Config.MINE_AREAS` gets `RebirthMinTier`: Main Mine 5, Deep Mine 10, Lava Mine 15, Frost Mine 20.
- The active requirement is the highest `RebirthMinTier` among mines unlocked at the player's current `Rebirths` count. Main applies at 0, Deep at 1–2, Lava at 3–4, Frost at 5+.
- `Config.rebirthRequirementMine(rebirths)`, `Config.rebirthMinTier(rebirths)`, and `Config.rebirthMinPower(rebirths)` are shared by server, client, and web preview.
- The RebirthPad stays in the lobby. "Per mine" means the requirement grows with the deepest mine the player has unlocked, so each mine milestone also raises the pickaxe tier needed for the next rebirth.
- First rebirth is unchanged: Main requires tier 5 (power 8), which was the old maximum. Later rebirths require tier 10 (power 13), tier 15 (power 18), then tier 20 (power 23).
- `Config.rebirthStartingPower` is unchanged (2 / 3 / 5 by rebirth count). Rebirth messages and the quest hint name the required tier and power.

## 3. Special ability selection

- Add one optional save field `SpecialAbility` (default `""`). Valid values are the three ability Ids below. Invalid values become `""` in `sanitize`.
- Abilities unlock after the first rebirth (`Rebirths >= 1`). The player selects one active ability for free in the rebirth shop panel and can switch at any time. The choice stays through rebirth.
- No new RemoteEvent: `StateRequest` accepts action `"Ability"` with an ability Id. The server validates the Id and unlock condition.

| Id | Korean / English | Effect |
| --- | --- | --- |
| `Prospector` | 광부의 눈 / Prospector's Eye | Ore value +10% |
| `Lucky` | 행운의 손 / Lucky Hands | Extra ore chance +8%p |
| `Swift` | 신속한 손 / Quick Hands | Mining interval -10% and walk speed +1 |

- `Config.abilityFor(data)` returns the active ability only when it is unlocked. `Config.valueMultiplier(data)` adds the value bonus; luck and cooldown call sites add the other effects with the same rounding as shop bonuses.
- The shop panel gets an ability section below the existing 9 shop rows. Its height stays below the achievements panel height, so the existing HUD scale calculation does not change.

## 4. Rebirth reset preview

- Triggering the RebirthPad no longer resets immediately. The server sends the normal state with an extra `RebirthPreview` table, built by `Config.rebirthPreview(data)`.
- The client opens a preview panel. It shows current → next rebirth, ore value before → after, rebirth coin reward, what resets (coins, bag capacity and ores, pickaxe power/tier), what stays (shop, special ability, collection, achievements, mine unlocks), and the requirement check.
- Confirm fires `StateRequest("RebirthConfirm")`; the server validates the same requirement in `rebirth(player)` and performs the reset. Cancel fires `StateRequest("RebirthCancel")` and only clears the preview. No coins, ores, or progress change before confirm.
- Requirement is pickaxe tier for the deepest unlocked mine plus the existing coin cost. If a condition is missing, the preview still opens, explains what is missing, and disables confirm.
- Web preview mirrors this flow: pad click opens the preview panel using `core.getRebirthPreview()`, and the confirm button calls `core.rebirth()`.

## Save compatibility summary

| Field | Type | Missing/invalid handling | Reset by rebirth |
| --- | --- | --- | --- |
| `PickaxePower` | number 1–100 | default 1; old values 1/2/3/5/8 keep their tier | becomes `rebirthStartingPower` |
| `SpecialAbility` | string | default `""`; unknown Id → `""`; locked Id ignored by `abilityFor` | kept |
| `BagCapacity` | number | unchanged | reset to 30 |
| `Coins`, `Ores` | number/table | unchanged | reset to 0 / empty |
| `Rebirths`, `RebirthCoins`, `RebirthShop` | number/table | unchanged | rebirth +1, reward added, shop kept |

`DATA_VERSION` stays 4 because all new data is optional and old data remains valid without conversion. The 11 RemoteEvents stay unchanged.

## Implementation order

1. Shared config and sanitize rules (Lua + web).
2. Server actions: requirement check, preview request/confirm/cancel, ability selection.
3. Roblox HUD: pickaxe tier names, ability section, rebirth preview panel, quest hint.
4. Web preview: same texts and states, ability buttons, preview panel.
5. Tests: config/save compatibility, 20 tiers, per-mine requirement, abilities, preview, English text, parity, sims; rebuild and verify CI.

## Out of scope

- Adding new RemoteEvents or DataStore names.
- Changing paid products, rebirth coin cost formula, or ore values.
- Adding more than one active special ability or ability upgrade levels.

## Implementation record (2027-01-02)

- Code: `src/GameConfig.lua`, `web/config.js` (20 tiers, `RebirthMinTier`, abilities, `valueMultiplier`, `rebirthPreview`); `src/DataService.lua`, `web/core.js` (`SpecialAbility` defaults/sanitize/state/effects, preview and ability APIs); `src/Main.lua` (`miningCooldownFor`, luck/walk speed, `previewRebirth`, `chooseAbility`, rebirth guard, `StateRequest` actions); `src/Client.lua`, `web/ui.js`, `web/style.css`, `web/world3d.js` (ability rows, preview panel, quest hint, speed/cooldown).
- Tests: `tests/tests.lua`, `tests/web_test.js`, `tests/parity_test.js`, `tests/ui_parity_test.js`, `tests/mocks.lua`, `tests/playtest_sim.js`, `tests/progression_curve_sim.js`, `tests/run.lua`.
- Compatibility: merged with origin main features (pets, ore traits, exploration, hotbar, early balance); `DATA_VERSION = 4` and the 11 RemoteEvents are unchanged; `SpecialAbility` is optional with default `""`; early pickaxe costs follow origin main 450/1,350.
- Verification: Luau `PASSED: 6441 FAILED: 0`; web 1270, parity 1084, UI parity 1392, 3D 1013, save code 65, release 43, playtest sim 9, progression sim 19, graphics runtime 98, mock API and tutorial layout checks passed.
- Build: `python3 build.py` twice produced 554380 bytes, sha256 `6e807f305be12c26fe7df4b11111ee55cd556e1c7751f133a7becb981d33d151`, 20652 Hangul characters, 5 scripts, 11 RemoteEvents.
- Studio, phone, and web screens were not viewed directly; the Studio checks are listed in `CHECKLIST.md` under `2027-01-02`.
