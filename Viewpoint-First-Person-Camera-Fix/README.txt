UPDATE 0.6.7

Preserves the depth order of protected near-camera surfaces. Overlapping gun faces no longer all tie at depth zero when depth clamp keeps them visible. The correction applies to local first-person opaque/glass models, retains the AO correction and keeps automatic activation with no Delete-menu page. Fully restart the game after updating.

UPDATE 0.6.6

Removed the Delete-menu settings page and master toggle. All fixes now activate automatically whenever this mod is enabled in the game's mod list. Existing saved toggle values are ignored. Rendering code is identical to the working 0.6.5 release. Fully restart the game after updating.

UPDATE 0.6.5

Refines the near-camera Ground Truth AO correction. Reciprocal distance encoding retains much finer precision in the existing half-float buffer. Protected near surfaces also use one-sided normal reconstruction at the viewport border. This targets residual moving edge shading without changing FOV, ADS placement, clipping protection or ordinary surface AO. Full restart required.

UPDATE 0.6.4

Corrects a reproduced near-camera ambient-occlusion artifact: geometry protected by depth clamp can have its hardware depth flattened to the near plane. The native Ground Truth AO depth pass now receives the real distance for those protected local first-person fragments. This reduces false dark bands without changing FOV, ADS placement, the world-camera near plane or clipping protection. Other players and reflections keep their original depth path. Full restart required.

UPDATE 0.6.3

ADS: the clearance offset automatically yields to Centered ADS Framework during aim entry, steady aim and lowering. Head/hair hiding and depth protection remain active; the first-person base FOV ceiling remains 115.

BACKPACKS: clips rear geometry against the wearer's posed torso while keeping front/shoulder straps. This works per fragment even when bag and straps share a mesh, without backpack names or mod-specific profiles. Third person, remote players, shadows and Project Reflections retain the full backpack. It uses the normal humanoid rig; unusual custom player rigs may need compatibility. A spatial cutoff preserves the portions of a strap in front of the torso plane. Fully restart after updating.

UPDATE 0.6.2

Recognizes whole hair and beard models through the game's hair creation system, including modded styles that use that system. Those meshes are hidden in your own first-person view regardless of their bone weights. Neck scarves remain visible. Third person, other players and Project Reflections retain the hair and beard. Fully restart the game after updating.

UPDATE 0.6.1

Fixes the player body being sliced away as the camera turns, including in third person. The multiplayer ownership marker in 0.6.0 accidentally reused Viewpoint's north-wall clipping flag. The corrected marker preserves all original wall flags. Fully restart the game after updating.

Viewpoint: First Person Camera Fix
Keep your first-person view clear without stripping the gear from your character.

This add-on for Project Viewpoint reduces weapon clipping near the camera and hides your own head, hair, face equipment and the rear of your worn backpack in first person. Your neck and neck accessories stay visible, and Project Reflections can still draw your full character.

What it does

- Reduces near-camera weapon clipping with depth protection and a small, bounded visual clearance offset.
- Hides your own head, hair, hats, helmets, masks, balaclavas, goggles and other registered head/face equipment in first person.
- Keeps your neck, neck scarves, necklaces and other neck accessories visible.
- Checks how an item is currently worn: a shemagh in a neck/scarf slot stays visible; in a face-mask slot it is hidden. The supplying mod must expose that distinction through its slot or item metadata.
- Hides the rear of your worn backpack in first person while retaining front/shoulder straps. Reflections retain the complete backpack.
- Preserves Project Reflections' full-character rendering path and the original shadow palettes.
- Caps first-person base FOV at 115 degrees vertical. Lower values still work; third-person FOV is unchanged.

The visual offset does not move your actual player or change weapon stats. It yields to Centered ADS Framework during aim entry, steady aim and lowering, preserving the framework's solved weapon and sight position. Other ADS systems may need compatibility work.

Required

- Project Zomboid Build 42.22 - developed against 42.22.2.
- Project Viewpoint (https://steamcommunity.com/sharedfiles/filedetails/?id=3809306528) 0.1.7. Other Viewpoint branches are not supported by this release.
- ZombieBuddy (https://steamcommunity.com/sharedfiles/filedetails/?id=3619862853) 2.3.0 or newer, installed and configured according to its own instructions.

Project Reflections, weapon packs and clothing packs are optional, not dependencies.

Install and use

- Subscribe to this mod and both required items. Complete ZombieBuddy's setup; subscribing alone is not its full installation.
- Enable ZombieBuddy, Viewpoint and this mod. Approve this mod's Java JAR when prompted, including after updates.
- Restart the game completely after changing versions.
- The fix runs automatically when the mod is enabled. There is no Delete-menu page or adjustable toggle.

The visibility fixes and 115-degree first-person base FOV cap run automatically while the mod is loaded. Disable the mod and restart to turn them off.

Multiplayer, co-op and dedicated servers
The rendering code runs on each player's client. It identifies the local character separately from remote players, including passengers sharing the same vehicle. Other players keep their heads and equipment; your local hiding and visual offset are not sent across the network. No custom network messages are added.

Each player using this fix needs the mod, Viewpoint and ZombieBuddy installed and enabled on their own PC, and must approve the Java mod locally. A server cannot approve client JARs for players. For a managed server, list the mod and dependencies in the server mod/Workshop lists so clients receive them. ZombieBuddy skips this mod's client-only JAR on the server.

Test status: local/remote ownership, passenger isolation, shader behavior and the loader's server-skip path have been checked in isolated tests. A real two-client hosted/dedicated-server session has not yet been verified. Local split-screen cameras are not supported.

Compatibility
Explicit compatibility implementation

- Project Reflections (https://steamcommunity.com/sharedfiles/filedetails/?id=3835034413): optional. Built around the supplied Stable 1.1.15 renderer for Viewpoint 0.1.7, loaded as ProjectReflectionsNightly. Its full-character palette bypasses first-person hiding. Other reflection branches/versions need their own check.
- Vanilla and modded headwear, face equipment, scarves and backpacks: recognized through worn slots, clothing coverage and attachments. Custom items with missing or unusual metadata may need a patch; universal clothing-mod compatibility is not claimed.

Used alongside the local development setup; not a blanket compatibility guarantee

- Project Viewpoint QOL (https://steamcommunity.com/sharedfiles/filedetails/?id=3811256204): its normal first-person FOV controls remain subject to the 115-degree base cap.
- Viewpoint Immersive Camera Motion / Bodycam (https://steamcommunity.com/sharedfiles/filedetails/?id=3818432217): camera motion can still bring gear close to the eye.
- Viewpoint Advanced Movement - 0.1.7 Fix and [TCM8] Much Idle: animation changes can alter the visible pose.
- MERCY's PVs Weapon Systems Overhaul: its M4A1/StockMOE setup was used during development. This does not certify every weapon or attachment.
- Viewpoint Centered ADS Framework 0.5.5: automatic read-only compatibility disables the clearance offset while its local ADS pose is active, including transitions. Installed engine state checks pass; live optic appearance still needs confirmation.

Unlisted mods are untested. The full assessed list and setup notes follow below.

Unsupported combinations and potential conflicts

- Build 41, Build 42.21, Viewpoint 0.1.6.x and other unreviewed Viewpoint branches.
- Older/manual copies of this same camera fix enabled alongside the Workshop copy. Use one copy only.
- Mods that replace the same model shaders, camera projection, head/gear visibility or model draw filtering may conflict. This is a potential conflict category, not a claim that every such mod is incompatible.
- Mods that require a first-person base FOV above 115 conflict with this mod's fixed cap.
- Local split-screen with independent first-person cameras is unsupported.

No named third-party mod has been proven universally incompatible in release testing. Do not treat the potential-conflict list as a tested blacklist.

Known limits and reporting issues
This cannot create missing mesh faces or repair broken models. Open mesh ends, unusual clothing metadata, custom render passes and optic overlays may still need attention. Existing-save upgrades and multiplayer need a full restart after the Java JAR changes.

If something disappears incorrectly, include the item name and full item type, how it is worn, game/Viewpoint versions, relevant camera or ADS mods, and console.txt lines beginning [Viewpoint: First Person Camera Fix]. For multiplayer, say whether the character is yours, another player, or a vehicle passenger.

Mod ID: Viewpoint-First-Person-Camera-Fix


FULL COMPATIBILITY NOTES

Required
- Project Zomboid 42.22; developed against 42.22.2.
- Project Viewpoint 0.1.7, Workshop 3809306528.
- ZombieBuddy >=2.3.0, Workshop 3619862853; complete its installation and local JAR approval.

Explicit compatibility implementation
- Project Reflections: the supplied Stable 1.1.15 renderer for Viewpoint 0.1.7,
  locally loaded as ProjectReflectionsNightly (Workshop 3835034413). The full
  palette path preserves head/face/backpack geometry. Real mirror appearance
  with every accessory is not certified; other branches require review.
- Vanilla/modded headwear and clothing using worn slots, attachment bones or
  body-coverage metadata. No exhaustive guarantee for arbitrary custom metadata.
- Neck scarves/shemaghs: actual worn slot overrides item defaults. Neck mode
  stays visible even on a head-weighted mesh; face mode is hidden locally.

Used together in the local development stack; not fully certified combinations
- Project Viewpoint QOL (3811256204; ProjectViewpointQOL): FOV controls are subject
  to the 115-degree base cap. Other QOL features not exhaustively checked.
- Viewpoint Immersive Camera Motion / Bodycam (3818432217; ViewpointBodycam,
  local version 0.1.20): camera offsets can affect apparent model clearance.
- Viewpoint Advanced Movement - 0.1.7 Fix (ViewpointAdvancedMovement017Fix):
  local compatibility branch, not every original/older movement release.
- [TCM8] Much Idle (TCM8, local 2.1.1): pose changes can change clearance needs.
- MERCY's PVs Weapon Systems Overhaul (MERCYsPVsWSO, local 1.7.2): M4A1/StockMOE
  was used in the recorded development setup; not every weapon is certified.
- Viewpoint Centered ADS Framework (CenteredADSFramework, local 0.5.5): the
  clearance offset yields during local ADS entry, steady aim and lowering.
  Nineteen checks against the installed engine pass. Live optics still need
  confirmation; the framework files and FOV calculation are not modified.
- TextureFix (Viewpoint) (3842155294; vpfix): present in the stack, not separately
  certified with this release.
- Visceral Compatibility Patch (3837482518; VisceralCompatibilityPatch): present
  in the stack and also injects model-shader source. Joint shader compatibility
  with every pack/version is not certified.
- Viewpoint Model Selector Personal (ViewpointModelSelectorPersonal): local custom
  model swaps were present; model-specific behavior needs individual testing.
- TacHold Shoulder Carry (TacHoldShoulderCarry): present in the stack. The local
  copy had separate missing-animation XML errors before this release. That is
  not proof of a conflict with this mod; resolve those errors when testing poses.

Known unsupported / mutually exclusive
- Build 41, Build 42.21 and unsupported/unreviewed game branches.
- Project Viewpoint 0.1.6.x or other non-0.1.7 renderer branches.
- Multiple copies/older releases of this same fix enabled together.
- A configuration requiring a first-person base FOV >115 while this fix is loaded.
- Local split-screen requiring independent first-person cameras.

Potential conflicts, not a proven third-party blacklist
- Replacement model vertex/colour/glass shaders that cannot accept this insertion.
- Mods rewriting head visibility, model draw flags, camera projection or FOV after
  this mod's hook, including alternate render passes that bypass normal drawing.
- Other ADS/PiP/weapon-position systems when the render-only offset differs from their
  own pose/muzzle/reticle calculations.

No named third-party mod is claimed universally incompatible based on current
release testing. Unlisted mods are untested. This list covers assessed relevant
mods, not every Workshop item or the user's unrelated inventory/map/vehicle mods.

Evidence: installed mod metadata, source/binary inspection, development logs and
recordings, plus isolated ownership/loader tests and hidden OpenGL tests. A named
mod appearing in the stack is weaker evidence than a dedicated compatibility test.


MULTIPLAYER SETUP

MULTIPLAYER SETUP - Viewpoint: First Person Camera Fix 0.6.7

Every participating player
1. Install ZombieBuddy and complete its one-time setup.
2. Subscribe/enable Project Viewpoint 0.1.7 and this mod on that PC.
3. Approve the Java JAR locally, including again after updates when prompted.
4. Restart the game completely. Use matching versions while testing.
5. The fixes run automatically on each client. There is no in-game settings page.

Host / dedicated server
The camera code is in media/java/client and does not run on the dedicated server.
For a managed server, add all three mod/Workshop IDs to the existing server lists
so clients download them. APPEND; do not replace the server's other mod entries.

Mods: ZombieBuddy;Viewpoint;Viewpoint-First-Person-Camera-Fix
WorkshopItems: 3619862853;3809306528;<THIS_MOD_WORKSHOP_ID_AFTER_FIRST_UPLOAD>

The final Workshop ID does not exist until the first upload. Replace that token
with the assigned number; never submit the placeholder as a real item ID.
Follow ZombieBuddy/Viewpoint's own server setup instructions where applicable.
No port, packet or authentication changes are needed for this camera effect.
A server cannot approve the JAR on behalf of a client.

What is isolated
The owner marker is set only when the render subject is the local IsoPlayer.
Other players and same-vehicle passengers do not receive the local head/gear mask,
visual offset or depth policy. Full reflection/shadow palettes remain intact.
The local player marker lives only in client draw data; no network messages added.

Release validation
Ownership cases, remote spectator identity, passenger SELF-flag isolation, actual
ZombieBuddy advice weaving and actual loader server-skip logic under a simulated
server role were checked offline. GPU fixtures verify remote passenger head and
clearance isolation. These are not a live network session.

REMAINING TWO-CLIENT CHECKLIST
- Host co-op: two clients join, respawn, reconnect and change headgear/backpacks.
- Each sees only their own first-person head/face/backpack hidden; others stay full.
- Both ride in the same vehicle and see the other occupant's full head/equipment.
- Check shemagh neck/face modes, running, crouching, third person and reflections.
- Check automatic activation and first-person FOV <=115 on each client.
- Repeat on a dedicated server with current approved dependencies.
- Check console.txt on both clients and the server for errors.

Current scope: one local Viewpoint first-person camera per network client.
Local split-screen is not supported. A live two-client co-op/dedicated-server run
has not yet been performed, so full live multiplayer certification is pending.
