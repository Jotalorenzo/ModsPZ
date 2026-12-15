# Survival Inventory Overhaul compatibility API

API version: 1. Target: Project Zomboid Build 42.20.

Content mods do not need to depend on SIO. Unknown items are classified automatically. Use this API only when an item needs a deliberate size, stack, pocket, carrier, or container rule.

## Lua registration

Run registrations from shared Lua after requiring the core module:

```lua
local SIO = require("SIO/SIO_Core")

SIO.registerItemShape("MyMod.LongTool", {
    width = 1,
    height = 4,
    stackLimit = 1,
    rotatable = true,
    category = "Tool",
})

SIO.registerStackRule("MyMod.SmallComponent", 20)
SIO.registerCarryEquipment("MyMod.FieldPack", 25, 8)
SIO.registerContainerGrid("myCustomContainerType", 48, 8)

-- Optional fourth argument rejects items before tile admission.
SIO.registerContainerGrid("myKeyOnlyContainer", 15, 5, function(container, item)
    return item:getCategory() == "Key"
end)
```

Providers are useful for an item family:

```lua
SIO.registerItemRuleProvider("MyMod-items", 100, function(item)
    if string.sub(item:getFullType(), 1, 6) == "MyMod." and item:getDisplayCategory() == "Machine Part" then
        return { width = 2, height = 2, stackLimit = 4, category = "Tool" }
    end
end)
```

Adapters load only when their target Mod ID is active:

```lua
SIO.registerCompatibilityAdapter("SomeOtherModID", function(API)
    API.registerItemShape("OtherMod.SpecialCase", 3, 2, 1, true)
end)
```

## Item metadata

Runtime item metadata can be placed in `modData`:

```lua
item:getModData().SIOCompatibility = {
    width = 2,
    height = 3,
    stackLimit = 5,
    rotatable = true,
    category = "Tool",
    bonusTiles = 6,
    reductionPercent = 3,
    containerTiles = 40,
    containerWidth = 8,
}
```

Flat aliases such as `SIOWidth`, `SIOHeight`, `SIOStackLimit`, `SIOBonusTiles`, `SIOReductionPercent`, `SIOContainerTiles`, and `SIOContainerWidth` are also recognized.

The unified player inventory and physical world containers use seven columns. Physical world containers begin with their original/registered tile capacity—there is no global capacity multiplier—then normalize to complete rows after trait modifiers. Player capacity may end in a partial bottom row because worn gear adds individual tiles. Registered or metadata widths still apply to portable inventory-item containers, while the floor retains its dedicated 10-column layout.

World-container storage roles can be overridden through the container's own `modData`:

```lua
container:getModData().SIOStorageProfile = "material" -- material, food, medical, wood, logs, or general
container:getModData().SIOFoodStorage = true          -- explicit food-storage marker
```

Storage profiles control which otherwise stack-compatible items may share a tile. The `logs` profile allows stacks of 25 identical `Base.Log` items; both `wood` and `logs` allow five-branch stacks. Ordinary crate-type world storage caps every other compatible stack at five, while ordinary crates do not stack branches. Profiles never make tools, weapons, clothing, moveables, electronics, fluid containers or inventory containers stackable.

## Script tags

Build 42 item tags are recognized after normalization. Replace `mymod` with the declaring module namespace:

```text
Tags = mymod:uti_tile_2x3;mymod:uti_stack_5;mymod:uti_category_tool,
```

Supported tags:

- `uti_tile_2x3`
- `uti_stack_5`
- `uti_no_rotate`
- `uti_category_tool`
- `uti_pockets_6`
- `uti_reduction_3`
- `uti_container_40x8` — 40 tiles, 8 columns

Explicit Lua registrations take precedence over metadata. Metadata takes precedence over automatic inference.

Inventory Tetris and other complete inventory-grid replacements remain mutually exclusive. Equipment UI is treated as a soft conflict: its panel is hidden while SIO is active.

## Aggregate inventory mods

- **Proximity Inventory** (`ProximityInventory` and `proximity-inventory-b42`) is supported when active. Its Nearby tab is rendered as a reference-only tile grid; Survival Inventory Overhaul does not create a competing nearby tab.
- **Safehouse Inventory** (`SafehouseInventory`) is supported when active. Zone tabs are reference-only tile grids, takes use each item's real source container, and deposits are forwarded to Safehouse Inventory's own routing code.
- **Smarter Storage** (`SmarterStorage`) labels are recognized by Quick Store. Exact full-item-type matches are preferred; compatible labels are used as the fallback. Smarter Storage continues to own label editing, colors and synchronization.
- Aggregate proxy containers are ignored by auto-loot to prevent the same underlying item being queued twice.
