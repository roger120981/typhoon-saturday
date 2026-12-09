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
```

`mix holo` starts Phoenix with Hologram's compiler and live reload. A plain `mix phx.server` does not start Hologram in development unless `HOLOGRAM_START=1` is set.

How it fits together:

- `app/pages/story_page.ex` is the only page. It server-renders the story's text, so it reads without JavaScript, over one sticky `HoloMap.Map`.
- `assets/js/story_scroll.js` watches the chapters and dispatches the page's `enter_chapter` action only when the active chapter changes. The action marks the chapter and moves the camera through `HoloMap.API`.
- `TyphoonSaturday.Content` is the content boundary. The adapter is set in `config/config.exs`; `TyphoonSaturday.Content.Fixture` holds placeholder content until the CMS adapter replaces it.
- The basemap is [OpenFreeMap](https://openfreemap.org)'s dark style, which needs no key.

## Deployment

The app ships as one container for a server with an existing reverse proxy that terminates TLS. The container publishes no port: it joins the proxy's Docker network, where the proxy reaches it on port 3000.

```console
$ docker build -t typhoon-saturday:latest .
$ cd deploy
$ cp app.env.example app.env   # set PHX_HOST and SECRET_KEY_BASE
$ docker compose up -d
```

- `deploy/compose.yml` takes the image from `APP_IMAGE` and `APP_TAG`, and the proxy's external network from `EDGE_NETWORK` (default `edge`), where the app's alias is `interactives-app`. Point the proxy at `http://interactives-app:3000`.
- The proxy must send `X-Forwarded-Proto`, which the app trusts only from loopback and private addresses. Plain-HTTP requests without it are redirected to HTTPS.
- `GET /healthz` answers `{"status":"ok"}`; the container's health check uses it.
- Without Docker, `MIX_ENV=prod mix do assets.setup + compile + assets.deploy + release` builds the release, and `_build/prod/rel/typhoon_saturday/bin/server` starts it with `PHX_HOST`, `SECRET_KEY_BASE` and optionally `PORT` (default 3000) set.

## License

Code is released under the MIT License (see `LICENSE`). Data and imagery keep the licenses of their sources, which are credited in the story.
