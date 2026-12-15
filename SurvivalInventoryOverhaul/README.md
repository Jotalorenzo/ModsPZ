# Survival Inventory Overhaul

Original Build 42.20 tile inventory overhaul for single-player and multiplayer.

## Enable

1. Install and enable Unified Carry Weight Framework (`UnifiedCarryWeightFramework`).
2. Disable Inventory Tetris (`INVENTORY_TETRIS`). The two inventory renderers are mutually exclusive.
3. Disable Equipment UI (`EQUIPMENT_UI`); Survival Inventory Overhaul now supplies its own equipment panel.
4. Enable Survival Inventory Overhaul from the main-menu Mods screen and in the save's mod list.
5. Start a new save. The mod is designed for new saves first. In multiplayer, the server and every player must use the same mod version and sandbox settings.

## Included in version 0.7.48

- Rotatable pickups use their alternate orientation when it is the only way to fit the remaining grid cells, even when automatic pickup rotation is disabled.
- Locked-item use actions and their automatic return-to-bag transfers no longer trigger false lock warnings.
- Safe modded items without an explicit compatibility definition stack to five automatically; native and registered rules retain priority.
- Vanilla and automatically detected modded seeds stack to 25 in every inventory type.
- Logs and similarly tall rotatable objects use a required horizontal orientation when their authored orientation cannot physically exist in the destination grid. This does not re-enable preference-based automatic pickup rotation.
- Formatted UI translations are now passed through Project Zomboid correctly, eliminating the equipment-panel warning flood that could rapidly enlarge `console.txt`.
- Grid coordinates are stored only on their owning container; redundant item-level coordinate writes were removed to reduce persistence and multiplayer churn.

- Forage-generated food and materials stack up to five per tile in the player's main inventory, with unsafe or meaningfully different states kept separate.
- Corpses receive a protected, item-aware seven-column grid large enough for generated clothing and equipment, preventing corpse loot from spilling onto the ground during reconciliation.
- Physical world containers use complete seven-tile rows with a one-row minimum; player, wearable, virtual and 10x10 floor grids keep their specialized layouts.
- Layered paper-doll slots have a `current/total >` control: click to reveal the next worn layer, or Shift-click to go backward, then interact with that displayed item normally.
- Identical dropped items can share floor tile stacks except branches, which remain individual outside wood/log storage; differing condition, contents, fluids, food and poison states remain safely separated.
- Large floor and world-container grids now scroll as one layer: cells, icons, overlays and hit detection remain aligned at every scrollbar position.
- Wilderness QoL marks every unknown forageable type with a gold `?` badge, and identified/unidentified specimens cannot share an SIO stack.
- Medical supplies stack by sensible type/size limits in medicine cabinets, pharmacy storage and portable first-aid kits; unrelated tools and container items remain individual.
- Edible forage stacks by physical size and freshness stage in coolers, fridges, freezers, pantries and other food storage, while poison/cooking/freezing states remain separate.
- Rags occupy 1x2 and stack in both the unified player grid and material crates; every crate stack is capped at five items.
- Dedicated log storage holds up to 25 identical logs per tile, while ordinary crates hold no more than five per stack.
- Cigarettes remain stackable, while material storage applies sensible stacks to raw supplies such as twigs, branches, firewood and logs.
- Loose manufactured and rolled cigarettes always stack to 20 in player, bag, world, crate and floor storage.
- Propane lanterns use 1x2, shoes use 1x1, and jeans use 1x2 footprints.
- Dragging from the player grid opens and holds the nearby-container pane so items can be dropped directly into visible storage.
- Weapons and tools can be attached by dropping them onto the vanilla hotbar, compatible Quick Access cells, or directly onto the paper doll's BACK and WAIST/BELT areas.
- Food cupboards stack compatible foods up to five per tile.
- Branches remain individual except in recognized log/wood racks and compatible storage explicitly tagged with the `wood` or `logs` profile.
- Locked items can optionally be repositioned by directly dragging one locked item/stack within its current grid; selection-box and multi-item drags always exclude locked entries.
- Container-owned coordinates are authoritative, and equipment capacity changes preserve existing positions before considering a repack. Locked anchors block capacity removal if their cells would disappear.
- Locked items remain usable; only movement, rotation, organization, transfer and equipment changes are blocked.
- Physical world containers derive tile capacity from their original storage size, then round upward only as needed to form complete seven-tile rows.
- World storage uses role-aware stacks, and only vehicle containers retain a weight limit.
- Mushrooms stack up to 10 per tile in food-related storage and remain one-per-tile everywhere else.
- Transfer All and Loot All ignore locked items completely while continuing to transfer every eligible item.
- Quick Slots correctly smoke rolled cigarettes and other Food-based smokables through the vanilla Smoke action.

- One unified 7-column player grid with 15 base tiles.
- Persistent rectangular item shapes, manual placement and `R` rotation.
- `Shift+R` instantly Compact-organizes the hovered inventory, or the player inventory when an aggregate view is under the pointer.
- Logs and bundled log stacks use shorter four-cell footprints, reducing their bulk by roughly one quarter within the integer tile grid.
- Pocket fire-starting items use one tile, while the long BBQ lighter uses a slim rotatable 1x2 footprint.
- Safe state-aware stacks and automatic splitting when states diverge.
- Tight automatic placement plus Compact, Category, Weight and Name organization.
- Worn gear costs no bulk. Worn bags add tiles and multiplicative carry efficiency.
- Organized increases the complete unified player grid by 30%; Disorganized reduces it by 30%. World containers, the floor grid and carry weight remain unchanged.
- Organized and Disorganized trait descriptions are overridden in English and Russian so character creation accurately explains their SIO behavior.
- Vanilla carry-capacity values and Strength traits remain authoritative; equipped storage modifies them only through gear efficiency. Tile bulk remains the hard pickup limit.
- Safe bag equip/removal with displaced-item packing and floor fallback instead of trapping worn gear.
- Items being fetched for immediate wear or hand equipment are temporarily bulk-free until the equip action completes or is cancelled.
- Bulk-only world containers and a 100-tile visible floor grid.
- Adaptive, viewport-culled aggregate grids for Safehouse Inventory and Proximity Inventory, without artificial bulk limits.
- Exact pixel-clamped scrolling for floor and other large grids, while mouse-wheel steps remain one visual tile.
- Vanilla timed transfers, tooltips and item context actions.
- Vanilla poison-skull overlays for known poisonous food, including Wilderness QoL identification without revealing unknown poison rolls.
- Wilderness QoL question-mark sprite badges for all forageable food types that the current survivor has not identified.
- Safe floor fallback for direct crafting, foraging and scripted item creation overflow.
- Public item-shape, container-grid and carry-equipment registries.
- Original equipment, held-item and quick-access panel; Equipment UI is no longer required.
- Worn, held and attached items can be dragged from the equipment panel into compatible belt/back slots, visible containers or the floor.
- Practical pocket capacity for cargo pants, jeans, jackets, uniforms, coveralls and similar clothing.
- Green gear tooltips show only the extra storage bulk provided while worn.
- Same-size item swapping, translucent drag silhouettes and press-responsive double-click detection.
- Smooth `R` rotation of both footprint and item icon.
- Rotated icons use the renderer's required screen-space transform and remain visible in left-, center- and right-positioned inventory panels.
- Marquee selection and multi-item context actions, including vanilla filtered actions such as Rip All and Dismantle All.
- Paper-doll equipment interface with persistent empty slots and bidirectional drag/drop.
- Belt, holster and back quick-access cells accept compatible inventory drops; attached items can be dragged back to the player grid or between attachment cells.
- Nine persistent action Quick Slots can be assigned from a carried item's context menu and remapped in the vanilla Key Bindings screen; defaults are `Shift+1` through `Shift+9`.
- The linked paper doll counts as part of an unpinned inventory for auto-collapse, so clicking or hovering it no longer closes the inventory.
- Condition percentages only for durable equipment; drainable/fluid items use an unlabeled usage bar.
- Pack Mule trait (4 points): 25% more maximum carry capacity and no additional bulk slots.
- Fixed-size cells in every inventory, synchronized tile-aligned scrolling for cells and sprites, and bottom-appended capacity cells.
- Ctrl+right-click item locks that survive saves and prevent movement, organization, transfer and equipment changes.
- Secondary-hand bags supply their storage bulk and carry-efficiency bonuses.
- Smart sizing for unknown/modded items with a configurable 1x1 or 2x2 fallback.
- Double-click container popups and double-click stack gathering.
- Shift+left-click/hover quick move, Alt+left-click/hover quick equip, and Ctrl+left-click/hover quick consume.
- Ctrl-drag separates one item from a stack; `R` rotates the footprint and sprite together clockwise.
- Selected items can be dragged onto loot-container tabs or the floor tab; hovering opens that inventory and releasing transfers the selection.
- Newly picked-up items do not auto-rotate by default; the behavior can be enabled in sandbox settings without reorganizing existing items.
- Small (35 px), Medium (53 px) and Big (70 px) visual tile presets; Medium is the default and does not alter item bulk.
- Vanilla Mod Options integration for local visual/interface preferences; shared gameplay and capacity rules remain in Sandbox Options.
- Complete English and Russian localization for the inventory grid, equipment panel, Auto Loot, context actions, notifications, tooltips, Mod Options, sandbox settings and Pack Mule trait.
- Fixed-size paper doll with inventory-header Gear button and its own hide control.
- Refined equipment presentation with a larger silhouette, clean independent slots, compact status chips and no persistent instruction footer.
- Sequential Ctrl+drag food consumption: selected foods are queued and eaten in hover order.
- Optional Auto Loot panel with a master toggle, independently toggled category presets, and custom exact-item lists populated from the item context menu.
- Optional compatibility with Proximity Inventory: its external Nearby tab is rendered as a reference-only tile grid without a competing built-in proximity system.
- Optional compatibility with Safehouse Inventory: zone tabs use reference-only tile rendering and return deposits to Safehouse Inventory's routing logic.
- Search every inventory, container, aggregate tab and popup with the Search button or `Ctrl+F`; filtering never moves or repacks items.
- Key rings use a key-only 15-tile grid, automatically collect loose keys and safely recover old overflow without deleting items.
- Quick Store walks to suitable containers and queues ordinary timed transfers, preferring an existing exact item type and then matching Smarter Storage labels.
- Quick Store can route into Safehouse Inventory's loaded, accessible real zone containers without transferring into its synthetic view.
- Auto Loot can be disabled globally in sandbox settings and toggled per player.
- Optional semi-transparent category backgrounds: food green, fluids blue, weapons/tools purple and clothing/armor brown.
- Multiplayer synchronization for positions, rotations, split stacks and locks, with server reconciliation, stale-edit correction and safe overflow recovery.
- Compatibility API for complete item rules, partial stack rules, carry equipment, container grids, family providers and conditional mod adapters.
- Item `modData` and Build 42 script-tag metadata for shapes, stacks, rotation, categories, pockets, reductions and container grids.
- Load-order-resilient managed hooks for inventory panes, transfers, wearing and carrier removal.
- Indexed persistence for world objects that expose more than one inventory container.
- Change-aware layout persistence that avoids redundant item `modData` writes, UI invalidations and multiplayer layout messages.
- Network-safe carrier redistribution through vanilla transfer transactions in multiplayer.

## Scope and known limits

Version 0.7 targets Build 42.20 with mouse and keyboard in single-player and multiplayer. Controller support remains deferred. Multiplayer uses vanilla synchronized item transfers while SIO sends only validated layout metadata; all clients and the server should use matching versions and sandbox settings. Content mods are automatically inferred and can use the documented compatibility API in `COMPATIBILITY.md`; complete inventory-grid replacements remain mutually exclusive. The game itself and Unified Carry Weight Framework may cap the displayed maximum carry weight at 50 unless that framework's cap option is disabled; tile admission still ignores weight as intended. Organized and Disorganized use vanilla's 30% capacity design and affect only the player's complete unified grid. World containers and the floor grid keep fixed capacity.

The compatibility bridges for Proximity Inventory, Safehouse Inventory and Smarter Storage require those mods' current Build 42 APIs or persistent metadata. They are isolated behind active-mod detection, but should still be tested again after a dependency receives an update.

Legacy visual Sandbox Options remain readable as first-run migration defaults for existing saves. Once local Mod Options are loaded, the local Mod Options values take precedence.

Ctrl+left-click is reserved for quick consume and Ctrl-drag for stack splitting, so lock toggling uses Ctrl+right-click. Locked items remain usable but cannot be moved, rotated, transferred, equipped, unequipped or reorganized until unlocked.

Automated checks live in `tests/grid_model_test.lua` and are not copied into the playable mod folder.
