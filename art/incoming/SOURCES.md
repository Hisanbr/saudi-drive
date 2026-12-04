# Facade and gate revision

- wall-sand-1024.png: procedural flat sandstone masonry, palette and style based on generated Saudi facade concept. Periodic surface variation; exact opposite border pixels.
- shopfronts-1024x512.png: procedural orthographic one-storey storefront, based on generated concept; flat stone, dark glass and geometric lattice. No baked cast shadows, sky or pavement. Exact left/right border pixels.
- gate-mamu-monogram-1024.png: extracted ornate M from ChatGPT-generated four-panel concept; neutral checkerboard removed using chroma mask, centered and resized to 1024 square RGBA.
- gate-mamu-monogram-flat-1024.png: same extracted silhouette, uniform gold RGB (197,151,62), alpha preserved.

Replace prior wall and shopfront assets (old shopfronts-1024.png is superseded; update references only during Claude integration). Monograms replace national emblem artwork only. No code included. PNG dimensions and required border equality verified; engine mipmaps, UV mapping and appearance not tested. Monogram is raster, not vector.

## SHA-256
- gate-mamu-monogram-1024.png: b30d38431009e0dec8cf92bbf4bb519ea2a6703e6ace1a0e469d83bb2303ee8a
- gate-mamu-monogram-flat-1024.png: 39a244922c8413ca93ceeab7d73d846fc8c84ee6a521b57d2e3ea8b87ca50409
- shopfronts-1024x512.png: 5b48487d9c1649c6112ff2fd032988359bf018911ee751d5772957f4308fedbb
- wall-sand-1024.png: 9ef2fe5e36d2a01eec5703813b995e7187cca7e2e07b4cdc2b5d1592dd091cdd

## v0.85–v0.95 pack (4 Dec 2026)
- `asphalt-city-2048.png`: a_seamless_top_down_texture_of_dark_grey_worn_asph.png; Lanczos upscale and cosine opposite-edge blending. SHA-256: `f15875a37a652efb47ec95d40f68a8954fb30900896d623a88228a433b52b3ae`.
- `asphalt-highway-2048.png`: a_seamless_top_down_texture_of_asphalt_road_surfac.png; Lanczos upscale and cosine opposite-edge blending. SHA-256: `007df64941bce1c56fa0b026febbc562303c76ed26185f6189ac988a5921e7a1`.
- `sand-desert-2048.png`: a_seamless_top_down_desert_sand_ground_texture_be.png; Lanczos upscale and cosine opposite-edge blending. SHA-256: `663e1089361fa1901dc3b9b017ed9516392a1991f57507852a6ad23cfecd55d3`.
- `garage-floor-epoxy-2048.png`: a_seamless_dark_charcoal_garage_epoxy_floor_textur.png; Lanczos upscale and cosine opposite-edge blending. SHA-256: `6a2e8df19ee200db945a685fa2f66e800b574008e73a575ad3b30322c98d6d77`.
- `facade-jeddah-day-1024.png`: a_seamless_flat_facade_of_a_modern_beige_cream_apa.png; Mild recess lightening, resize, edge blend; residual architectural shading. SHA-256: `523b3588e0c2e3889b6930bfc2547fcde78bdac062a91cea0fc2a85d01ca2698`.
- `facade-jeddah-night-1024.png`: a_seamless_flat_facade_of_a_modern_beige_cream_apa.png + same_facade_as_day_but_at_night_beige_gray_build.png; Day geometry darkened; warm glass patches from night reference; edge blend; not a separate emission mask. SHA-256: `7ec26d5cc1d36b3fa1f52282377dbfd178a47e2a23fa6ca13a1061931192601a`.
- `palm-sprites-2048.png`: png_image_with_transparent_checkerboard_backgroun.png; RGBA fringe suppression, equal 512px slots, aligned bases. SHA-256: `4eb0dfc8dfb744210de6964f20b3806bf44dc579593a30231fc5ffcdda3682b4`.
- `loading-1-corniche.png`: a_cinematic_realistic_scene_a_seaside_city_road.png; Localized badge/sign inpainting, 16:9 resize, forest-green overlay; fictional scene. SHA-256: `59a9adcd20c40beedf360eff794f01494c391c372fa3b060844e2a7e945cdabf`.
- `loading-2-highway.png`: imagegen.png; Localized badge/sign inpainting, 16:9 resize, forest-green overlay; fictional scene. SHA-256: `ecf345307ac9cc11e6e63ad495ea1c9d1af74aa80586fcce5ba6657f28773196`.
- `loading-3-tahlia-night.png`: a_night_urban_street_scene_jeddah_like_shopping.png; Localized badge/sign inpainting, 16:9 resize, forest-green overlay; fictional scene. SHA-256: `51aeabe51a32dc5abef1f7a62b7b38468a1dfd69de328e0c09ca938567b451e2`.
