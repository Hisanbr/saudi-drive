# Firebase (M1: access + learner record)

Project **minhajur-rukhsah** (free Spark plan): Firestore + Authentication (Anonymous for phones, Google for the owner).
Spark has no server code, so every check is in `firestore.rules`.

| Collection | What |
|---|---|
| `phones/{pid}` | Phone ID (6 chars, `A–Z 2–9` without I/O) → the phone's anonymous uid. Made by the game on its first online start. |
| `invites/{sha256(password)}` | A password the owner made for one phone (uid, name, pid). Only that phone can read it. |
| `players/{uid}` | The account: name, pid, `active` (owner's switch), joined, seen, build. |
| `players/{uid}/drives/{id}` | Learner record, one document per drive. Create-only: a double upload counts once. Caps in the rules. |

- Game side: `godot/scripts/cloud.gd` (REST, no plugin). Admin page: `admin/index.html` (published by CI to the releases
  repo's GitHub Pages: https://hisanbr.github.io/minhajur-rukhsah-releases/admin/).
- `firestore.rules` holds the owner's Google address. **After changing the rules, the owner pastes them into the console**
  (Firestore Database → Rules → Publish). Claude has no key to the project.

## Tests (local emulators)
```
cd firebase && npm i firebase-tools @firebase/rules-unit-testing firebase playwright   # once (Java 21 for the emulator)
npx firebase emulators:exec --only firestore --project demo-rukhsah "node test/rules.test.mjs"          # 45 rule checks
sed "s/OWNER_EMAIL\|[a-z0-9._]*@gmail.com/owner@example.com/" firestore.rules > /tmp/r.rules              # admin page test owner
npx firebase emulators:exec --only auth,firestore --project minhajur-rukhsah "node test/admin.test.mjs"  # page end to end (Chrome)
npx firebase emulators:exec --only auth,firestore --project minhajur-rukhsah \
  "cd ../godot && $GODOT --headless -s res://tests/run.gd -- cloud"                                    # the game's side
```
`rules.test.mjs` takes `OWNER=<email>`; the admin test needs the rules with `owner@example.com` (use a config pointing at
`/tmp/r.rules`). The game's `t_m1` test (no network) runs in CI with the other Godot tests.
