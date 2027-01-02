# The invite link host

Static files for `https://fantasy-snowfall-dev.web.app`, on Firebase Hosting. The contract is [../docs/invite-links.md](../docs/invite-links.md).

- `public/`: what is served. `j.html`, `j.js`, `site.css` are the invite page; `.well-known/` is what Apple and Google read.
- `config.json`: the rewrite of `/j/**` to the page, and the headers, in the shape of the Hosting REST API.
- `public/og.png`, `public/og.mp4`: the link preview picture and video, made by lane cast.

Publish: `make hosting-dev PROJECT_ID=… BILLING_ACCOUNT=… ACCOUNT=… RUN=1 CONFIRM=…` from `backend/`. Look at the page without publishing: `python3 -m http.server -d hosting/public 8095`, then open `/j.html` (the rewrite is not there locally, so no code shows).

`spec/unit/hosting.spec.ts` checks the two association files and that the page talks to no server.
