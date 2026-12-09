# The Weekend the Typhoon Took Saturday

An interactive, map-driven story about Typhoon Hagibis and the 2019 Japanese Grand Prix at Suzuka: the Saturday that was cancelled, the storm that passed 190 km away, and the qualifying session that ran four hours before the race.

Built with [Hologram](https://hologram.page) and [holo_map](https://hex.pm/packages/holo_map) (MapLibre GL JS). Content is served by a headless CMS.

**Status:** work in progress.

This is an independent editorial project. It is unofficial and is not associated in any way with the Formula 1 companies, the FIA, or any team or circuit.

## Development

Requirements: Elixir 1.19+, Erlang/OTP 28.1+ and Node.js 20+ (`.tool-versions` pins them for asdf), and `inotify-tools` on Linux for live reload.

```console
$ mix setup                  # deps, esbuild, MapLibre from npm, first build
$ mix holo                   # http://localhost:4000
$ PORT=4310 mix holo         # on another port
$ mix test
$ mix test.js                # the browser modules' tests, on Node's test runner
```

`mix holo` starts Phoenix with Hologram's compiler and live reload. A plain `mix phx.server` does not start Hologram in development unless `HOLOGRAM_START=1` is set.

How it fits together:

- `app/pages/story_page.ex` is the only page. It server-renders the story's text, so it reads without JavaScript, over one sticky `HoloMap.Map`.
- `assets/js/story_scroll.js` watches the chapters and dispatches the page's `enter_chapter` action only when the active chapter changes. The action marks the chapter and moves the camera through `HoloMap.API`.
- `TyphoonSaturday.Content` is the content boundary: the story and the JSON datasets at `/data/<key>.json`. It serves the snapshot bundled in `priv/cms/snapshot.json` by default, or the headless CMS when `CMS_URL` is set (see [Content](#content)).
- The basemap is [OpenFreeMap](https://openfreemap.org)'s dark style, which needs no key.

## Data

`data/out` holds the story's prepared datasets. Each file is the stored value of a headless CMS field plugin (storm track, time series, GeoJSON, lap trace, fuzzy date), ready to paste into an entry. `mix data.build` regenerates them from the small source copies in `data/raw`. The build is deterministic and offline.

```console
$ mix data.build             # data/raw -> data/out
```

- `data/raw/SOURCES.md` lists every raw file with its URL, retrieval date (2026-12-08), licence and credit.
- `data/out/manifest.json` describes each output: field type, sources, credits, and whether it is edited (reformatted), derived (computed) or reconstructed (modelled). It also holds the closest-approach estimate: about 192 km from the circuit at about 16:20 JST on 12 October 2019.
- The JTWC track (1-minute winds) and the JMA milestones (10-minute winds) are kept in separate files and are never mixed.

**Illustrative reconstruction, not official telemetry.** `suzuka_lap_trace.json` is a modelled lap. Its lap time, 1:27.064 (the 2019 pole time), is the only real figure. Speeds, pedals, steering and gears come from a simple point-mass model along the OpenStreetMap centreline, not from any car.

Sources and required credits:

- **OpenStreetMap** (circuit centreline, pit lane, place positions): © OpenStreetMap contributors, available under the Open Database License (ODbL) 1.0, <https://www.openstreetmap.org/copyright>.
- **Japan Meteorological Agency** (Hakone and Yokkaichi 10-minute observations, station positions, best-track milestones, disaster reports): "Source: Japan Meteorological Agency website (edited)", under the Government of Japan Standard Terms of Use 2.0.
- **Ministry of Land, Infrastructure, Transport and Tourism** (Chikuma River levels at Tategahana, as stated in the Chikuma River Office flash report): "Source: MLIT Hokuriku Regional Development Bureau, Chikuma River Office (edited)", under the same terms.
- **Geospatial Information Authority of Japan:** no file in `data/out` uses GSI data. Where the story shows GSI tiles, credit "Source: Geospatial Information Authority of Japan (GSI) tiles (edited)".
- **Joint Typhoon Warning Center** best track for WP20 2019 (Hagibis), a US Government work.
- **IBTrACS** (cross-check of the JTWC track): Gahtan, J., K. R. Knapp, C. J. Schreck, H. J. Diamond, J. P. Kossin and M. C. Kruk (2024). International Best Track Archive for Climate Stewardship (IBTrACS) Project, Version 4r01. NOAA National Centers for Environmental Information, doi:10.25921/82ty-9e16. And Knapp, K. R., M. C. Kruk, D. H. Levinson, H. J. Diamond and C. J. Neumann (2010). The International Best Track Archive for Climate Stewardship (IBTrACS): Unifying tropical cyclone best track data. Bulletin of the American Meteorological Society, 91, 363-376, doi:10.1175/2009BAMS2755.1.
- Race dates come from the Formula 1 results archive and circuit dates from the Suzuka Circuit operator's company history. Only dates and facts are cited; nothing is copied.

## Content

The story's copy and datasets live in the headless CMS. [`docs/content-model.md`](docs/content-model.md) describes the content model, how the app reads it and the production steps.

```console
$ mix cms.load --dry-run     # the plan, offline
$ CMS_URL=https://cms.example.org CMS_WRITE_KEY=... mix cms.load
$ mix cms.snapshot           # rewrite priv/cms/snapshot.json from the seed
```

- `priv/cms/seed/story.json` holds the editorial content: the copy, notices, credits, accents, map cameras, camera shots and disruption ratings. The datasets come from `data/out` and the narration transcripts from `data/narration/cues.json`. The recordings are served from `priv/static/audio/narration`; they were made with a synthetic voice.
- `mix cms.load` creates the missing content types and fields, then creates, updates and publishes entries. Run again, it only writes what changed. It reads `CMS_URL` and `CMS_WRITE_KEY` and never prints the key.
- The app reads the CMS server-side with a read-only key (`CMS_URL`, `CMS_READ_KEY`). It caches the content for `CMS_CACHE_TTL_SECONDS` (default 300). It keeps serving the last good content when the CMS fails or sends content the page cannot use, and the bundled snapshot until the CMS first answers. The key never reaches the browser.
- The CMS's webhook, signed with `CMS_WEBHOOK_SECRET`, refreshes the content early through `POST /cms/refresh`. Without the secret the route answers 404.
- `GET /data/<key>.json` serves each dataset with a strong ETag and `Cache-Control: public, max-age=300`. `/data/index.json` lists them.

## Deployment

The app ships as one container for a server with an existing reverse proxy that terminates TLS. The container publishes no port: it joins the proxy's Docker network, where the proxy reaches it on port 3000.

```console
$ docker build -t typhoon-saturday:latest .
$ cd deploy
$ cp app.env.example app.env   # set PHX_HOST, SECRET_KEY_BASE and the CMS settings
$ docker compose up -d
```

- `deploy/compose.yml` takes the image from `APP_IMAGE` and `APP_TAG`, and the proxy's external network from `EDGE_NETWORK` (default `edge`), where the app's alias is `interactives-app`. Point the proxy at `http://interactives-app:3000`.
- The proxy must send `X-Forwarded-Proto`, which the app trusts only from loopback and private addresses. Plain-HTTP requests without it are redirected to HTTPS.
- `GET /healthz` answers `{"status":"ok"}`; the container's health check uses it.
- Without `CMS_URL` the container serves the snapshot it was built with.
- Without Docker, `MIX_ENV=prod mix do assets.setup + compile + assets.deploy + release` builds the release, and `_build/prod/rel/typhoon_saturday/bin/server` starts it with `PHX_HOST`, `SECRET_KEY_BASE` and optionally `PORT` (default 3000) set.

## License

Code is released under the MIT License (see `LICENSE`). Data and imagery keep the licenses of their sources, which are credited in the story.
