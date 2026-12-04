# Road to KSA: Rukhsa — approved art intake
Owner-approved visual designs, 4 December 2026. Claude leads integration. Godot 4.7.2, Compatibility/GLES3, Android + PC. This package stages files only; no repository or gameplay code changes.

| File | PNG dimensions | Integration status |
|---|---|---|
| app-icon-1024.png | 1024 × 1024 | Existing approved export, unchanged; RGB, no alpha |
| menu-bg-2400x1080.png | 2400 × 1080 | Existing approved export, unchanged; static menu fallback |
| palace-concept.png | 1774 × 887 | Approved architectural reference, not a 3D asset |
| alhabib-shop-concept.png | 1774 × 887 | Approved four-service-poster version; architectural reference |
| wall-sand-1024.png | 1024 × 1024 | Approved appearance; resized; façade reference, not certified seamless |
| shopfronts-1024.png | 1024 × 1024 | Approved appearance; resized; single-storey/ground-level façade placement, not vertical repeat |
| paving-1024.png | 1024 × 1024 | Approved appearance; resized; seam correction or fresh generation needed before repeat |

## Integration
- Preserve the approved icon and menu files. Menu text/buttons remain separate Godot UI; retain dark left area, title Road to KSA: Rukhsa, By Hisan Enterprises, #0b2216. Check aspect ratios and phone safe areas. Icon is opaque; check platform mask and small-size legibility.
- Palace: correct owner-approved Arabic is قصر حسان المامو (حسان, not حسن or حصن). Cream sandstone, central gold dome, two towers, east garage, front Diwan max 15 cars, forgiveness area and separate general meeting area. Rear reserved for camels, horses, shooting range and other activities. Do not lock estate dimensions: historical 280 × 585 m versus real-map reservation 260 × 260 m. Pavilion, fountain placement and decorative geometry are visual proposals, not final geometry. No fines inside grounds. Grand Mamu Gate uses horizontally sliding leaves, not swing doors; historical clear opening 14 m, leaves 7.2 × 3.6 m each, pillars 3 × 3 × 9 m. Entry recorded Mamu calls, exit horn; preserve existing logic. Dedicated gate elevations and rear layout remain pending. Forgiveness action reduces fines by 500 SAR per activation per handover, not impound fee; verify current implementation.
- Press: prototype 20 × 14 × 9 m, glass 16 × 3.4 m, black sign 19 × 4.75 m, orange trim, 7 m roadside pylon (not depicted; pending). Use authorized textures/alhabib-logo.png for exact Bengali logo and gray subtitle; AI lettering is reference only. Verify Arabic and English text. Approved poster includes Digital Printing, Signage & Banners, Design & Branding, Copy & Document Services; last service was added by generator and should be confirmed before final signage. No invented contact details. Interior is illustrative only.
- Textures: all RGB 1K, color only (no normal/roughness maps). Wall and shopfront have baked shadows; shopfront has pavement and upper windows. Use as non-repeating façade panels only after checking UVs, or regenerate flat textures. Paving has misaligned grout at repeat boundaries; retain existing pavement material until replacement is validated. Existing pavement scale 2.2 m is a reference, not a measured scale for this image.
- QA: decoded all seven PNGs and checked dimensions. Mean absolute RGB difference across opposite edges (horizontal/vertical, 0–255): wall 12.09/11.22; shopfront 12.59/57.10; paving 12.20/51.14. Edge statistics are diagnostic, not proof of seamlessness. None certified seamless; no visual changes made beyond resizing. Owner's no-edit rule preserved for texture content. 
- For Android, use shared materials, mipmaps for world textures, appropriate GPU compression after visual testing; keep concept art out of runtime exports. Do not change protected HUD/touch zones or world.gd, main.gd, signs.gd as part of this intake. No Godot import, APK or performance testing performed. Existing assets should not be overwritten without Claude's review.

Source: supplied Rukhsah_Art_Handover.pdf and owner approvals/corrections in art chat. Repository not re-audited. No licence clearance for generated details beyond supplied project instructions; check before distribution.

## v0.85–v0.95 pack (4 Dec 2026)
- `asphalt-city-2048.png` — Worn urban road asphalt (2048 × 2048).
- `asphalt-highway-2048.png` — Desert highway asphalt (2048 × 2048).
- `sand-desert-2048.png` — Desert roadside ground (2048 × 2048).
- `garage-floor-epoxy-2048.png` — Luxury garage epoxy floor (2048 × 2048).
- `facade-jeddah-day-1024.png` — Daytime residential facade (1024 × 1024).
- `facade-jeddah-night-1024.png` — Night residential facade with four of nine lit windows (1024 × 1024).
- `palm-sprites-2048.png` — Four isolated distant date palm billboards (2048 × 1024).
- `loading-1-corniche.png` — Corniche golden-hour loading art (1920 × 1080).
- `loading-2-highway.png` — Desert highway sunrise loading art (1920 × 1080).
- `loading-3-tahlia-night.png` — Tahlia night loading art (1920 × 1080).

Claude review: all 10 accepted. On import: drop the duplicated last pixel row/column (edges are identical, not wrapping), build a night emission mask from the lit windows, tone down sand saturation in the material, city asphalt shows faint blotch repetition — break it up with a detail/noise layer.
- `silhouette-suv-1024.png` — locked garage slot (Big SUV, coming after v1.0); transparent background and windows, cropped + centred to 1024 × 512 by Claude (4 Dec 2026).
- `silhouette-hatch-1024.png` — locked garage slot (Small hatchback, coming after v1.0); transparent, cropped + centred to 1024 × 512 by Claude (4 Dec 2026).
