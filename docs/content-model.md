# Content model

The story's content lives in the headless CMS, in the organization with the slug `typhoon-saturday`. `TyphoonSaturday.CMS.Model` defines the model in code, and `mix cms.load` creates it. Eight content types use all ten field plugins.

Every type has two loader fields:

- `key`: a required, unique string. The loader finds entries by it, and it is a chapter's URL slug. Do not change it.
- `seed_hash`: the SHA-256 of the seeded values. The loader compares it to decide whether an entry changed, because the CMS normalizes some plugin values when it stores them.

| Type | Entries | Fields (besides `key`, `seed_hash`) |
| --- | --- | --- |
| `story` | 1 | `title`, `dek` (text), `byline`, `notices` (json: list of text), `credits` (json: list of `{name, credit, licence, url}`) |
| `chapter` | 7 | `position` (number 1-99), `title`, `body` (text, paragraphs separated by a blank line), `accent` (**color_picker**, hex, no alpha), `camera` (**map-camera-field**), `narration` (**transcript-field**), relations `storm_tracks`, `series`, `map_layers`, `lap` (many-to-one), `shots`, `events` |
| `storm_track` | 1 | `title`, `credit`, `provenance`, `notes`, `agency_classification` (json), `milestones` (json: JMA 10-minute labels), `track` (**storm-track-field**) |
| `series` | 7 | `title`, `credit`, `provenance`, `notes`, `thresholds` (json), `series` (**time-series-field**) |
| `map_layer` | 3 | `title`, `credit`, `provenance`, `notes`, `geojson` (**geojson-field**, Point and LineString) |
| `lap` | 1 | `title`, `notice`, `lap_time_s` (number), `credit`, `provenance`, `notes`, `conventions` (json), `trace` (**lap-trace-field**) |
| `shot` | 3 | `position`, `title`, `note` (text), `shot` (**scene-shot-field**, local metre frame, bounds ±1500 m and 0-1000 m up) |
| `timeline_event` | 12 | `date` (**fuzzy-date-field**), `title`, `text` (text), `disruption` (**rating_field**, 0-5), `date_check` (enumeration), `sources` (json) |

`provenance` is an enumeration: `edited` (reformatted from the source), `derived` (computed from it) or `reconstructed` (modelled). Measured values keep their sources' units. Those are metric and SI, except inside the storm-track value, which follows the plugin's knots and hPa.

The lap is always labelled *Illustrative reconstruction, not official telemetry.* The `closest_approach` map layer holds the estimate of the storm's closest approach, about 190 km (193 km on the JTWC track, 192 km on the JMA track). Its title and every feature mark it as an estimate.

`disruption` is an editorial rating of the disruption to the race weekend at Suzuka. It never measures casualties.

| Rating | Meaning |
| --- | --- |
| 0 | Not a race-weekend event |
| 3 | A session moved to another day, or the race stopped |
| 4 | A full day of track activity cancelled |
| 5 | The race cancelled (used for no event) |

Ratings 1 and 2 mean a minor schedule change and a delayed session; no event uses them.

## Where the values come from

`TyphoonSaturday.CMS.Seed` builds every entry from three sources:

- `priv/cms/seed/story.json` holds the copy, notices, credits, accents, cameras, which datasets each chapter shows, the shots and the disruption ratings.
- `data/out` holds the datasets (see `data/out/manifest.json`).
- `data/narration/cues.json` holds the narration. Each chapter's transcript has language `en` and one speaker, "Narrator", and its `media_url` is `/audio/narration/0N.mp3`, served by the app. Its source notes that the voice is synthetic.

## How the app reads it

`TyphoonSaturday.Content.Mapper` maps the CMS's published entries to the page's `Story` and to the JSON datasets at `/data/<key>.json`. Besides one document per dataset entry, it builds:

- `timeline`: the events in date order.
- `shots`: the camera shots.
- `narration`: the transcripts, by chapter.
- `index`: every dataset with its URL and ETag, and each chapter's datasets, events and shots.

Each chapter also carries its narration (recording URL and cues) for the transcript the page renders under the chapter. A recording is served by the app (`/audio/...`) or from an `https` URL, and its cues are in order without overlapping.

Before content reaches the page, the mapper checks it. Keys must be slugs, accents `#rrggbb`, cameras in range (a move lasts at most 10 s), copy non-empty and within limits, and credit links `https`. One invalid value rejects the whole update, and the app keeps the content it already has.

A chapter's camera is written for a chart 1000 by 760 pixels, the desktop screen less the text column. The browser fits it to the chart it has, zooming out on a phone, and keeps its center in the middle of what the text leaves visible. Its `mode` is honoured (`ease`, `fly`, `jump`), and every move is a cut for readers who prefer reduced motion.

## Loading it into the CMS

Run `mix cms.load` from a source checkout. The CMS's REST API is the only interface it uses. It is configured only by two environment variables:

- `CMS_URL`: the CMS's base URL.
- `CMS_WRITE_KEY`: an API key of the organization, which the key itself selects.

The loader works in this order:

1. It checks every entry against the CMS's 1 MB entry cap before sending anything. The largest entry, the lap, is 53 KB.
2. It creates the content types and fields that are missing. This needs the key's `admin` scope. It never changes an existing field, and a field with the wrong type stops the run.
3. It creates entries that are missing. It updates entries whose `seed_hash` changed, clearing the values the seed no longer has. It skips the rest, so edits made in the admin to unchanged entries survive. Every entry ends up published.

`--dry-run` prints the plan and writes nothing. Without `CMS_URL` it plans offline, against an empty CMS. `--force` updates every entry.

The client spaces requests by 200 ms (`--interval-ms`). On a 429 it waits as long as `Retry-After` says. When `x-ratelimit-remaining` reaches 0, it waits for the reset. It never prints the key.

## Production, step by step

None of these steps has been run against the production CMS. The loader was tested locally against an in-memory stand-in for the CMS's API.

1. **Plugins.** In the CMS, make sure the organization `typhoon-saturday` exists and all ten field plugins are installed and enabled. `color_picker` declares the `storage:read` and `api:external_requests` permissions, so a platform administrator must grant them before it can be enabled.
2. **Keys.** On the CMS host, create two keys. Each command prints its key once. Store it straight in the secret store, never in a shell history or log.
   - A loader key with `admin` for the first run. Afterwards, drop `admin` in *Administration › API keys*:

     ```console
     $ bin/cms rpc '
     org = Cms.Identity.get_organization_by_slug!("typhoon-saturday", authorize?: false)
     raw = "cms_" <> Base.encode16(:crypto.strong_rand_bytes(24), case: :lower)
     Cms.Identity.create_api_key!(%{name: "typhoon-saturday loader", organization_id: org.id, scopes: ["read", "write", "publish", "admin"], raw_key: raw}, authorize?: false, tenant: org)
     IO.puts(raw)'
     ```

   - A read-only key for the app. Use the same command with `name: "typhoon-saturday reader"` and `scopes: ["read"]`.

   Either key can also be created in the admin, under *Administration › API keys*.
3. **Load.** From a checkout, run the dry run, then the load:

   ```console
   $ CMS_URL=https://cms.example.org CMS_WRITE_KEY=... mix cms.load --dry-run
   $ CMS_URL=https://cms.example.org CMS_WRITE_KEY=... mix cms.load
   ```

   Run the load again to check that it changes nothing.
4. **App.** Set `CMS_URL` and `CMS_READ_KEY` in `deploy/app.env` and restart the container.
5. **Webhook.** In *Administration › Webhooks*, add a webhook:
   - URL: `https://<PHX_HOST>/cms/refresh`.
   - Events: `entry.updated`, `entry.published`, `entry.unpublished`, `entry.archived`, `entry.deleted` and `entry.restored`.

   Copy its secret (**Reveal**) into `CMS_WEBHOOK_SECRET` and restart the app. Then use **Send test event**: the app answers `202`.
6. **Snapshot (optional).** Run `CMS_URL=... CMS_READ_KEY=... mix cms.snapshot --from-cms` and commit `priv/cms/snapshot.json`. The bundled fallback then matches what editors published.
