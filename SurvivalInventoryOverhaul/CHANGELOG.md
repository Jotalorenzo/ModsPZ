# Changelog

## Version 0.7.48 — changes since Workshop version 0.7.5

### Inventory and equipment

- Player inventories and world containers are now seven tiles wide.
- Added inventory search, `Shift+R` quick sorting, nine assignable Quick Slots and Quick Store.
- Improved dragging between the inventory, equipment panel, belt/back attachments, containers and the floor.
- Key rings now hold 15 tiles and automatically collect loose keys.
- Added a button for viewing clothing hidden underneath another clothing layer.
- Locked items are skipped by sorting and bulk transfers but can still be used.
- Added a one-time in-game guide with controls, features and update notes.
- Added SIO shortcuts to the rotating loading-screen tips, one shortcut per tip.
- Rewrote the in-game controls guide with complete instructions and clearer overflow recovery wording.

### Storage and stacking

- World containers use their normal vanilla capacity, rounded to complete rows. Only vehicle storage keeps a weight limit.
- Corpses receive enough space for their clothing instead of dropping overflow on the ground.
- Added sensible stacking for food, forage, medicine, materials and dropped items. Different conditions, poison states and contents remain separate.
- Seeds stack to 25, cigarettes to 20, player forage to 5, log-storage logs to 25 and crate items to a maximum of 5.
- Safe modded supplies without a compatibility rule stack to 5 automatically.

### Balance and compatibility

- Pack Mule now gives 25% more carry capacity without adding Strength or bulk slots.
- Organized and Disorganized change only the unified player grid by +30% or -30%. World containers keep fixed capacity.
- Added Russian translation and Mod Options support.
- Added support for Proximity Inventory, Safehouse Inventory and Smarter Storage.
- Wilderness QoL unknown foods show a question mark. Identified poisonous food keeps the vanilla skull icon.

### Fixes

- Rotatable items now turn automatically when their other orientation is the only shape that fits the remaining empty tiles.
- Using a locked item no longer shows a false lock warning when vanilla returns it to its original bag.
- Save overflow now remains accessible in temporary red recovery tiles; the floor is only a last-resort fallback.
- Fixed broken scrolling and misplaced item sprites in large inventories.
- Fixed severe lag with large storage-mod inventories and equipped bags.
- Fixed logs and other tall items sometimes being impossible to carry.
- Fixed inventory positions changing unnecessarily after equipping or removing gear.
- Fixed repeated translation warnings rapidly increasing `console.txt` size.
