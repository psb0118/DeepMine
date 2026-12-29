# Graphics improvement — Stage 2

## Implemented
- Added adaptive global shadow settings for Low, Medium, and High graphics profiles.
- Added a subtle cave atmosphere using a profile-scaled Atmosphere effect.
- Added low-intensity Bloom and ColorCorrection effects for depth and material readability.
- Reuses named Lighting effects instead of creating duplicates on each profile update.
- Keeps the existing adaptive FPS sampler and pickaxe particle/light scaling.
- Keeps the server mining, economy, progression, and save systems unchanged.

## Profile behavior
- Low: shadows off; weakest atmosphere, bloom, and color grading.
- Medium: shadows on with moderate post-processing.
- High: shadows on with stronger, still restrained post-processing.

## Verification boundary
Automated checks verify source structure, Luau compilation, web regression tests, and generated place-file freshness. Actual appearance, shadow quality, and frame rate still require Roblox Studio and physical mobile-device playtests.