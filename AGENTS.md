# Working on Fantasy Weather

Standing requests from the project owner. Follow them without being asked. A direct instruction in the current thread wins.

## The owner is usually on a phone

- Design and check every UI change at phone width first, then desktop.
- Keep touch targets comfortable. Anything that pans or zooms, like the map, must work by touch.

## Live preview after any visible change

End the turn with a link that opens on the phone.

1. Start the app on the network: `HOST=0.0.0.0 PORT=<free port> npm start`. Run it detached so it outlives the turn.
2. Get the Mac's address with `ipconfig getifaddr en0` and send `http://<address>:<port>/`, pointing at the changed tab (for example `/#league`).
3. Never send a `localhost` or `127.0.0.1` link. It does not work on a phone.
4. Request the link yourself before sending it. Earlier preview servers have stopped between turns, so check again whenever you repeat a link.
5. Say that the phone must be on the same Wi-Fi as the Mac. Ask before creating a public tunnel.

## Screenshots

- Show screenshots of a new feature in the thread, and confirm the images actually display. Links to local files have shown up as "image unavailable" on the phone.

## Features go into pull requests

- Put each feature or fix on its own branch and open a PR. Do not push features straight to `main`.
- For UI changes, include **before and after** screenshots in the PR body, at phone and desktop widths. When updating a PR, update its screenshots too.
- Host the images on a `screenshots/<feature>` branch and embed `raw.githubusercontent.com` URLs pinned to the commit SHA. Keep them out of the feature branch.
- Merge only when asked ("merge", "push it", "push to live"). Merging to `main` deploys to GitHub Pages.
- When asked to merge, resolve conflicts first, then run the tests again.

## Before opening or updating a PR

- Run `npm test`.
- Run `node build-demo.js` and commit the rebuilt `docs/`. Never hand-merge `docs/`; resolve in `public/` and rebuild.
- A new file in `public/` may also need adding to `build-demo.js` and `server.js`.
- Update `README.md` when behavior changes.

## Product direction

- **Follow Sleeper.** Use its structure and patterns for navigation, matchups, league, team and player pages. A city is our player.
- **Keep it uncluttered.** No redundant controls, repeated values or busy cards. Before adding UI, check whether an existing view can hold it. Breakdowns show only what was tapped.
- **Show the weather and the points together.** Wherever a score appears, make the measured amount (inches, degrees) visible or one tap away, along with how it became points.
- **Say "cities", not "players".** The league is **Fisher Hall**. Do not label it a demo.
- Keep scoring in its own module (`public/scoring/`) so methods stay swappable.

## Threads

- When asked to run a set of features or a phase, give each feature its own thread.
- Which models to use depends on remaining usage, so follow the current thread's instruction.
