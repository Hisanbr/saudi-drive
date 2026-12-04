# Rukhsah Architecture & Construction — consolidated review package
Status: eight stages drafted; NOT deployment-ready. Source: Rukhsah_Art_Handover.pdf and owner amendments. No repository or Godot execution performed.

## Authoritative file order
Use estate-base-revised.json for base placement; gate-construction.json, palace-construction.json, diwan-majlis-construction.json, forgiveness-construction.json, garage-revised.json and alhabib-construction.json for detailed geometry. rear-zoning.json is reservation metadata only. Original placement.json, garage-construction.json, garage-service-amendment.json and original masterplan/garage drawings are historical references, not additional objects. Stage08 PDF page 2 supersedes garage interior drawing. Namespace IDs by component. Never instantiate both placeholders and detailed objects.

## Coordinate contract
Estate southwest origin, metres, Godot x east, y up, z south. Historical prototype offset (500,0,-195) only. For center_xz + ground_y, center y = ground_y + height/2; center_m and center_xyz are already centers except explicitly base-referenced domes. Add component estate origin to gate, palace and garage centered local geometry. Al-Habib independent local frame, +Z frontage; road anchor and rotation pending. Do not auto-scale estate to real map.

## Cross-check and blockers
- Original estate 280 x 585 versus real reservation 260 x 260: owner/Claude must resolve. No live map anchor confirmed.
- Diwan detailed file has exactly 15 bays (8+7), outside tent. Base parking placeholders removed. Cross-access crosses parking aisle; palms near cross-access may obstruct driving. Verify swept paths and relocate obstructing props before build.
- Palace hall/central block intentionally overlap; union or omit hidden faces. Porch access and garage approach need connection checks.
- Gate clear width 14 m, 7.2 m leaves, horizontal movement. Existing solid pillar envelopes intersect leaf travel; pockets or separate tracks must be resolved before enabling collision. Preserve audio and triggers; rear Arabic verify from source. Front Arabic: قصر حسان المامو.
- Forgiveness bay within forecourt; validate access and existing interaction. No new fine logic.
- Garage revised layout has wash and paint bays, five optional display pads. Old preview and selection wall removed. Amendment converted from southwest coordinates to centered frame. Cross aisle and display pad edges overlap slightly; these are noncolliding markings, trim markings and test maneuvering before implementation. Wash/dirt/payment mechanics not approved. Existing switching retained.
- Al-Habib logo must come from authorized source texture, pylon parcel and road clearance unverified. No new interior.
- Rear zones are proposals, no detailed shooting range, animal or activity mechanics. Rear access corridor connects conceptually to west access; validate connection.
- Perimeter wall continuity, terrain, collisions, material UVs and performance remain untested. Original art textures not certified seamless.

## Modular construction guide
Reuse box wall segments and caps, square pillars, low-poly cylinders, hemispheres and cones, flat window/ornament panels, canopy meshes, parking markings and shared sign materials. Use primitive collision only where solid; no whole-volume collider for open pavilion or garage. Gate leaves need independent moving collision. Avoid colliders for paint markings and decorative lights. Batch static geometry by material/chunk; instance repeated palms/columns where appropriate. Use existing sign atlas, shared 1K textures and simple emissive lights; avoid real-time reflections and shadow-casting decorative lights on mobile. Treat mesh budgets as proposals until profiling. Do not change world.gd, main.gd or signs.gd on ChatGPT's behalf; Claude owns integration and scheduling. Preserve gameplay and existing tuning. Validate on both maps, Android and PC before acceptance.
