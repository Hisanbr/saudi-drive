# Saudi Drive: Zero Fine — handover

Read this first in any new chat working on the game. Live site: https://hisanbr.github.io/saudi-drive/
(GitHub Pages, branch `main`, root). Owner plans to take the game far (open world based on **Jeddah**).

## What it is
A 3D (three.js r160) browser driving game to practise Saudi road signs and traffic rules. One mission:
drive the route, obey every rule, finish with SAR 0. Wrong actions pop a fine (SAR range, English + Arabic),
red flash + vibration. Installable as an app (manifest + service worker), works offline.

## Files (repository root is the source of truth)
| File | What it holds | Edit when |
|---|---|---|
| `js/level.js` | The map: pieces (road/curve/junction/roundabout) + events (signs, limits, zones, crossings, camel, truck, cones, finish). Format documented at the top. | changing the route or situations |
| `js/rules.js` | `FINES` (SAR min/max, English, Arabic, sign), `SPEED_TABLE`, `MISTAKES` (no-fine errors) | changing amounts or wording |
| `js/signs.js` | 104 sign SVGs + names (generated from the signs guide) + `speedSvg()` | adding sign drawings |
| `js/game.js` | Engine: route builder, world, agents, physics, rules engine, HUD, touch layer, camera, auto-quality, test mode + autopilot | anything about behaviour |
| `css/game.css` | HUD, toasts, touch controls, menus | look of the interface |
| `index.html` | DOM for HUD/menus/controls | new buttons or panels |
| `sw.js` | Offline cache. **Bump `VERSION` on every release** or installed apps keep old files | every release |
| `js/three.module.min.js` | three.js 0.160.0 bundled locally (no CDN dependency) | never, unless upgrading three |

There is also a private Claude-artifact copy of the game (slug `79978eed-978c-498b-b84b-e0a34bb1ea5e`).
It uses the same js/css, but its `index.html` loads three.js from
`https://cdnjs.cloudflare.com/ajax/libs/three.js/0.160.0/three.module.min.js` and has no manifest / service-worker lines.
Keeping it in sync is optional; the website is the main version.

## Engine notes (game.js)
- Coordinates: 2D (x, y) ground plane, heading `a` (0 = north, + clockwise). `F(a)` forward, `RT(a)` right. Three.js uses (x, h, -y).
- `buildRoute()` turns level pieces into the **driving line** `R[]` (samples ~1 m) with s, tangent, lane limits `dmin/dmax`, speed limit, kind (`road`/`jn`/`ring`). Everything (rules, GPS, autopilot, agents) is measured as (s, d) along this single line. **This is the thing to replace for open world** (road graph instead of one line).
- Physics: fixed timestep 1/90 s (`STEP`), arcade tuning (accel 5.2, brake 17, coast drag 1.3, steering gain `STEER_GAIN`).
- Touch: one full-screen `#touchLayer` picks the nearest control with a generous margin; fingers can slide between hold buttons; taps (gear, signals) need a direct touch. Steering: on-screen wheel (default) or buttons. Swipe on empty screen = look left/right. Layout editor (move/size/visibility) saved in localStorage `sdz.settings`.
- Auto quality: 4 levels (pixel ratio + fog distance), measured every 2.5 s, like Baper Rasta.
- Test mode: open with `#test` or press backquote. Autopilot, no-fines, x4, jump to checkpoint.
- `window.SDZ` exposes state for headless tests: `start()`, `sim(seconds)`, `setAuto()`, `respawn(i)`, `IN`, `AP.skip`, `P`, `RUN`, `RT`.

## Testing (do before every release)
`sh tools/run-tests.sh` — needs Chrome + `npm i puppeteer-core@22`. Expect:
- mission: `state: result`, no fines, no mistakes (autopilot drives legally end to end)
- violations: no-belt, STOP, signals, red light, speeding, banned left turn, no entry all fined
- touch: gas from outside its edge, slide gas→brake, steer, editor saves layout
- saved_layout: moved buttons still respond (bug fixed 2 Dec 2026)
Headless Chrome uses software rendering: fine for logic, not for judging smoothness.

## Release
1. Edit files, run tests. 2. Bump `VERSION` in `sw.js`. 3. Commit + push to `main` (Pages redeploys in ~1 min).
4. Check `https://hisanbr.github.io/saudi-drive/sw.js` shows the new version. 5. Tell the owner to close and reopen the app.

## Owner's feedback so far (keep honouring)
- Responsive beats realistic: controls must react instantly; "be unrealistic to make it practical".
- Pop-ups must not block the road (compact toasts under the GPS).
- Wants Baper Rasta-level smoothness on a 6 GB Android phone; also plays on PC.
- Wants room for unlimited updates — keep data in separate files, keep test mode.
- Confirm before heavy work (usage limits). Replies in English when they write English.

## Roadmap
1. **Foundation**: replace the single driving line with a road network (graph of roads + junctions); rules work on any road and direction; current mission becomes one route on it.
2. **Jeddah district** (~2×2 km, inspired, not exact): 3-lane avenues with median, lane arrows + solid lines before junctions, U-turn openings, 2-lane roundabouts with sculptures, traffic lights, service roads.
3. **Missions + free drive**: pick a destination, GPS routes you; fines anywhere.
4. **Network traffic**: cars that turn, give way, change lanes.
5. **Grow**: Corniche, Madinah Road / King Abdulaziz Road, Al-Balad old town, highway toward Makkah (Muslims-only/non-Muslims signs), more districts.
Small "feel" fixes (controls, camera, HUD) carry over; fixes tied to the current route do not — batch them.
