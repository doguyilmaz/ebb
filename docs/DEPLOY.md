# Hosting the web app

ebb is not a service. It runs on each Mac. The only part that can be hosted is the window: static files that run in the visitor's browser and talk to ebb on that visitor's own machine, at `127.0.0.1`. The host holds no data and no secrets.

## Build

```sh
cd ui && bun install --frozen-lockfile && bun run build
```

The standalone CLI embeds the output from `internal/server/assets/dist`. Its `_headers` file sets the content security policy, `nosniff` and no referrer. The Mac app builds its helper with `-tags ebb_native`, so it serves the loopback API and omits the web bundle even when the directory is populated.

## Cloudflare

ebb's own copy runs as a Worker with static assets, set up in `web/`. Cloudflare's `cf` CLI runs on Node.js only, so
that folder uses npm:

```sh
cd ui && bun install --frozen-lockfile && bun run build
cd ../web && npm ci && npx cf deploy
```

`web/wrangler.config.ts` points at the same build the Go binary embeds. `web/cloudflare.config.ts` names the Worker,
answers unknown paths with `index.html` and serves it at `ebb.apps.doguyilmaz.com`. Cloudflare reads `_headers` from
the build.

Releases deploy on their own through Workers Builds, so no Cloudflare token lives in GitHub. Once the tapster hub
publishes a release, the Follow releases workflow (`.github/workflows/follow.yml`) moves the `release` branch to it with
the deploy key in the `release` environment, which only `main` can use. Workers Builds then deploys that branch. The
page never runs ahead of the ebb people can install. When it is newer than the ebb it talks to, it says so and shows
`brew upgrade ebb`. The Worker's build settings in the dashboard are:

| Setting | Value |
| --- | --- |
| Branch | `release` only (no trigger for other branches) |
| Watch paths | `ui/*` and `web/*` (Go, docs and rules changes do not deploy) |
| Path | `/web` |
| Build command | `git fetch --quiet --unshallow --tags origin; cd ../ui && bun install --frozen-lockfile && bun run build && cd ../web && npm ci` |
| Deploy command | `npx cf deploy` |
| Variable | `BUN_VERSION=1.4.3` |

Workers Builds clones without history or tags. The fetch brings them back so the page can read its version from the
latest tag.

The commands above are for deploying by hand, which is only needed when Workers Builds is down.

Any other static host works too if it sends the rules in `_headers` and answers every unknown path with `index.html`.

## Letting a machine use it

ebb trusts `https://ebb.apps.doguyilmaz.com` out of the box. A copy on your own domain must be allowed once on each machine:

```sh
ebb web allow https://ebb.example.com
```

Then `ebb open https://ebb.example.com` opens it through a one-time link that connects it. The page then keeps a token of its own and can do everything the local window can. `ebb web deny <origin>` removes the origin and every token it was given. That works for the built-in origin too.

## Limits

- **Safari** does not let an https page reach `http://127.0.0.1`. Use Chrome, Edge or Firefox for a hosted page. The standalone CLI can serve a local window in Safari with `./ebb serve --open` when no other ebb engine is running.
- **Chrome** may ask once whether the site may reach devices on your local network. Without that permission the page cannot find ebb.
- **The content security policy** allows only the bundle's own scripts. That also blocks extensions that inject into the page, React DevTools among them.

## Product page

`site/` holds the page at `ebb.doguyilmaz.com`: plain HTML and CSS with one small script for the map previews and copy button, no
build step. It runs as its own Worker, `ebb-site`. Cloudflare injects the Web Analytics beacon on the product page.
The site policy allows both the plain and versioned beacon paths and limits reports to the site's `/cdn-cgi/rum` endpoint.

Pushes to `main` that touch `site/` deploy it through Workers Builds. Unlike the window, the page does not wait for a
release, so text fixes go out at once. Its build settings are:

| Setting | Value |
| --- | --- |
| Branch | `main` only |
| Watch paths | `site/*` |
| Path | `/site` |
| Build command | `npm ci` |
| Deploy command | `npx cf deploy` |

To deploy by hand:

```sh
cd site && npm ci && npx cf deploy
```

The site and README share native screenshots in `site/public/img`. Render the maps with
`OverviewPatternTests` and `EBB_LANDING_RENDER_DIR`. Use `EBB_QA_RENDER_DIR` with
`SourceFlowWorkspaceLayoutTests` and `CleanupWorkspaceLayoutTests` for the detail views.
Use sample data and export the selected images as WebP without metadata.
