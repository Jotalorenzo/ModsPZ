# Survival Inventory Overhaul 0.7.48 release audit

Target: Project Zomboid 42.20.2 / mod target 42.20  
Audit date: 2026-08-12

## Results

- Parsed all 31 playable Lua files successfully.
- Parsed all four English and Russian JSON translation files successfully.
- Verified exact English/Russian key parity for 134 UI entries and 35 Sandbox entries, including ten localized loading-screen shortcut tips and matching formatting placeholders.
- Passed the deterministic grid, rotation, floor-stack safety, scroll-geometry, locking, packing, metadata, network-payload, pending-equip, settings, Mod Options, search, key-ring and organization-trait model suites.
- Reviewed the latest in-game compatibility report: 5,092 vanilla item scripts instantiated, 0 failures, 43 explicit definitions, 3,833 high-confidence inferred definitions and 1,216 low-confidence fallback definitions.
- Checked the mod's timed-action signatures against the installed 42.20.2 vanilla Lua files.
- Verified SHA-256 parity for all 44 release files across the source, active-mod and Workshop-content copies.
- Verified the Workshop preview as a 512x512 PNG (147,470 bytes) and excluded tests, templates and development media from the downloadable package.
- Condensed and validated the permanent Workshop description to 4,610 submitted UTF-8 bytes, including Project Zomboid's appended Workshop/Mod ID footer, below Steam's 8,000-byte limit. The separate first-update change note is 2,612 bytes.

## Release changes verified during this audit

- Allowed a rotatable incoming item to use its perpendicular orientation only when its normal orientation cannot fit the current free-cell pattern.
- Authorized vanilla's automatic return-to-container action for locked item-use transactions, preventing false lock warnings without allowing manual transfers.
- Added a state-safe five-item fallback for unpatched modded supplies, including non-`Base` modules and `Base` items loaded from mod script paths, while preserving native/explicit rules and durable-item exclusions.
- Added a universal 25-item seed rule across player, bag, vehicle, world and floor grids, including category-independent detection for modded seeds.
- Added a geometry-only required-rotation fallback and matching cross-container drag preview, restoring log transfer into the exact 15-tile, seven-column default player grid while leaving automatic pickup rotation disabled by default.
- Eliminated repeated `%`-format translation warnings from the equipment panel and routed every formatted SIO translation through a tested safe formatter.
- Removed redundant item-level position writes; authoritative layout coordinates now remain solely in their player, bag, world-container or floor state table.
- Added five-item cupboard food stacks and restricted branch stacks to recognized wood/log storage.
- Added optional single-item locked dragging, excluded locks from selection drags, and stabilized container/equipment layout persistence.
- Added compact propane-lantern, footwear and jeans footprints plus universal 20-item loose-cigarette stacks.
- Kept both inventory pages open during player-grid drags and mapped paper-doll BACK/WAIST drops to compatible vanilla attachment slots.
- Removed the 2x world-storage capacity multiplier while retaining seven-column complete-row normalization.
- Added 25-log stacks to dedicated log storage and enforced a five-item maximum for every ordinary crate stack.
- Standardized the unified player grid at seven columns and added automatic reconciliation for existing five-column save layouts.
- Replaced unavailable Build 42.20.2 static text calls with native-scroll-compensated header rendering.
- Added five-item main-inventory stacks for all forage-generated items with freshness and safety-state separation.
- Added explicit vanilla/compatible corpse detection and protected item-aware corpse grids that prevent generated clothing overflow recovery to the floor.
- Normalized every physical world-storage grid to complete seven-cell rows after capacity modifiers, including a seven-cell minimum.
- Added persistent per-slot paper-doll layer cycling with forward/backward controls and selected-layer interactions.
- Enabled floor-wide stacking for identical dropped items with strict state separation and filled nested-container protection, with the later intentional exception for loose branches outside wood/log storage.
- Unified large-grid drawing under Project Zomboid's native scroll transform, including rotated icons, fixed headers, hit testing and viewport culling.
- Expanded Wilderness QoL unknown-food badges from mushrooms to all eligible unknown forage types and separated known/unknown identification states in SIO stack keys.
- Added size-aware stacks for all recognized medical supplies in medical furniture and portable first-aid kits, including state-safe medical liquids and instruments while excluding unrelated tools and nested containers.
- Added size-aware edible-forage stacks to detected food storage, using freshness-stage grouping while preserving poison, cooking, freezing and item-type separation.
- Added 1x2 rags with ten-item player stacks and five-item crate stacks, preserved cigarette stacks, and introduced conservative type-aware storage for raw fuel, wood, metal, stone, clay, rope and fabric supplies.
- Allowed vanilla item-use actions to perform narrowly tagged temporary transfers for locked items without weakening manual transfer or equipment locks.
- Restored vanilla-derived physical world-container capacity, retained role-aware material/food/medical stacking and kept weight limits only for vehicle storage.
- Added container-aware mushroom stacks: up to ten state-compatible mushrooms per tile in food storage, and one per tile elsewhere.
- Added non-duplicating Wilderness QoL unknown-mushroom sprite badges to the tile renderer.
- Replaced row-rounded scroll extents with exact content-edge clamping to prevent large-grid overscroll and detached-looking icons.
- Restored vanilla known-poison skull rendering and Wilderness QoL identified-poison compatibility without hidden-state leakage.
- Replaced oversized virtual-container canvases with adaptive packing and viewport-culling for large Safehouse/Proximity aggregates.
- Added ordered equipment-to-attachment and equipment-to-container drag transactions using vanilla detach, unequip and transfer actions.
- Corrected the vanilla lighter family with explicit compact footprints, including a rotatable 1x2 BBQ lighter.
- Added non-destructive live search to every tile-grid panel and popup.
- Replaced vanilla key-ring capacity conversion with a 15-tile, key-only rule.
- Added timed automatic key transfer and authoritative key-ring overflow recovery without direct multiplayer client mutation.
- Added Quick Store routing by exact full type and Smarter Storage metadata.
- Added Safehouse Inventory real-container discovery without depositing into synthetic aggregate tabs.
- Preserved vanilla walking and timed transfer actions for Quick Store and key automation.
- Reproduced Build 42.20.2's exact Organized/Disorganized capacity multipliers across the complete unified player grid while leaving world containers fixed for every survivor.
- Added non-destructive temporary red recovery rows for over-capacity save contents, with the floor retained only as an unrepresentable-shape fallback.
- Added a localized, once-per-save-and-version controls/update guide with a persistent "never show again" Mod Options preference.
- Added ten localized SIO shortcut entries to Build 42.20.2's native rotating loading-screen quick-tip registry.
- Added local-only vanilla Mod Options without moving shared gameplay rules out of Sandbox Options.
- Aligned wheel scrolling and scroll limits to complete tile rows at every visual tile size.
- Added full Russian coverage and removed remaining visible hardcoded English from the equipment, Auto Loot, lock, overflow and tooltip interfaces.
- Overrode the outdated vanilla Organized and Disorganized descriptions in English and Russian with the mod's exact grid behavior.
- Reduced log footprints to four cells long and verified explicit single/bundled log definitions.
- Extended vanilla unpinned-inventory hit handling across the linked paper-doll window without disabling ordinary auto-collapse.
- Unified the scrolling viewport, tile-row clamping and icon coordinates across player, loot, popup and compatibility grids.
- Added immediate Compact organization through `Shift+R`, with aggregate views safely redirected to the player grid.
- Connected paper-doll quick-access cells to vanilla hotbar compatibility and timed attach/detach actions, with safe replacement packing.
- Added nine saved action slots, native remappable bindings and vanilla contextual-use dispatch from carried-item assignments.
- Corrected the textured-quad coordinate space so item sprites remain aligned and visible regardless of a panel's absolute screen position.

## Known limits

- Controller controls remain deferred.
- Inventory Tetris and other complete grid replacements are incompatible by design.
- Proximity Inventory and Safehouse Inventory support is conditional on those mods retaining their current external APIs.
- Smarter Storage fallback routing depends on its current `SmarterStorage_Name` preset metadata (with known rename-mod aliases as fallbacks).
- Quick Store deliberately skips favourites, locked/equipped items, inventory containers, keys and key rings. Containers without an existing exact type or matching label are not used.
- The compatibility audit can prove that every vanilla script item can be classified, but the 1,216 low-confidence fallback shapes are heuristic rather than individually hand-curated.
- Automated and static checks do not replace a dedicated-server soak test with several simultaneous players. Matching mod versions and sandbox settings remain required on the server and every client.
- The mod is designed for Build 42.20 and new saves first. Back up existing saves before changing inventory overhauls.
