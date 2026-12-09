# Raw inputs

Small copies of the public source files that `mix data.build` reads. They are kept unmodified unless a note says otherwise, so the build can be reproduced offline. All files were retrieved on 2026-12-08.

## Storm track

### `jtwc/bwp202019.dat`

- **Source:** Joint Typhoon Warning Center (JTWC), western North Pacific best tracks 2019, file `bwp202019.dat` (WP20, Hagibis) from the archive <https://www.metoc.navy.mil/jtwc/products/best-tracks/2019/2019s-bwp/bwp2019.zip>.
- **Licence:** US Government work, not subject to copyright in the United States.
- **Credit:** Joint Typhoon Warning Center (JTWC) best track.

### `ibtracs/hagibis_ibtracs.csv`

- **Source:** IBTrACS v04r01 (NOAA NCEI), the header row and the 85 rows of storm `2019278N16165` (HAGIBIS) from the CSV distribution, <https://www.ncei.noaa.gov/data/international-best-track-archive-for-climate-stewardship-ibtracs/v04r01/access/csv/>. Only used to cross-check the JTWC file in the tests.
- **Licence:** NOAA NCEI open data, no restrictions on use.
- **Credit (required citations):** Gahtan, J., K. R. Knapp, C. J. Schreck III, H. J. Diamond, J. P. Kossin, M. C. Kruk (2024). International Best Track Archive for Climate Stewardship (IBTrACS) Project, Version 4r01. NOAA National Centers for Environmental Information. doi:10.25921/82ty-9e16. Knapp, K. R., M. C. Kruk, D. H. Levinson, H. J. Diamond, C. J. Neumann (2010). The International Best Track Archive for Climate Stewardship (IBTrACS): Unifying tropical cyclone best track data. Bulletin of the American Meteorological Society, 91, 363-376. doi:10.1175/2009BAMS2755.1.

### `jma/besttrack/bst_1919_hagibis.txt`

- **Source:** Japan Meteorological Agency, RSMC Tokyo best track data, the 49 lines of storm 1919 (HAGIBIS) cut unchanged from `bst_all.txt` in <https://www.jma.go.jp/jma/jma-eng/jma-center/rsmc-hp-pub-eg/Besttracks/bst_all.zip> (format: <https://www.jma.go.jp/jma/jma-eng/jma-center/rsmc-hp-pub-eg/Besttracks/e_format_bst.html>).
- **Licence:** JMA website terms of use (Government of Japan Standard Terms of Use 2.0, compatible with CC BY 4.0).
- **Credit:** Source: Japan Meteorological Agency (RSMC Tokyo) best track data, edited.

## Station and river series

### `jma/amedas/hakone_0390_YYYYMMDD.html` (10 to 13 October 2019)

- **Source:** Japan Meteorological Agency, past weather data search (過去の気象データ検索), 10-minute values of AMeDAS Hakone, Kanagawa (prefecture 46, station 0390), one saved page per JST day: `https://www.data.jma.go.jp/stats/etrn/view/10min_a1.php?prec_no=46&block_no=0390&year=2019&month=10&day=DD&view=p1` with `DD` = 10, 11, 12, 13.
- **Licence:** JMA website terms of use (Government of Japan Standard Terms of Use 2.0, compatible with CC BY 4.0).
- **Credit:** Source: Japan Meteorological Agency website, edited.

### `jma/amedas/yokkaichi_47684_YYYYMMDD.html` (11 to 13 October 2019)

- **Source:** Japan Meteorological Agency, past weather data search, 10-minute values of the Yokkaichi weather station, Mie (prefecture 53, station 47684): `https://www.data.jma.go.jp/stats/etrn/view/10min_s1.php?prec_no=53&block_no=47684&year=2019&month=10&day=DD&view=p1` with `DD` = 11, 12, 13.
- **Licence and credit:** as for Hakone.

### `mlit/tategahana.csv`

- **Source:** Ministry of Land, Infrastructure, Transport and Tourism (MLIT), Hokuriku Regional Development Bureau, Chikuma River Office: flash report "令和元年東日本台風（台風第19号）による千曲川・犀川出水状況" (31-page PDF, document title "◎台風19号出水速報【更新】0617", updated 17 June 2020), published on the office website <https://www.hrr.mlit.go.jp/chikuma/>. The exact URL of the PDF was not recorded when it was downloaded; the PDF (11 MB) is not copied here.
- **What the file holds:** the Tategahana water levels the report states as numbers, transcribed by hand with the PDF page they appear on: the peak of 12.46 m at 03:20 JST on 13 October and the record hourly level of 12.44 m at 04:00 (page 12), the readings printed with gauge photos (page 17), and the threshold levels of the gauge (page 12). Times are JST; levels are metres above the gauge zero. The report's hydrograph is an image and was not digitized.
- **Licence:** MLIT website terms of use (Government of Japan Standard Terms of Use 2.0, compatible with CC BY 4.0).
- **Credit:** Source: MLIT Chikuma River Office flash report, edited.

## Circuit and places

### `osm/suzuka_relation_284570.json`

- **Source:** OpenStreetMap, relation 284570 "Suzuka International Racing Course" <https://www.openstreetmap.org/relation/284570> with the geometry of its 41 member ways (40 track ways and the pit lane, way 120917578), an Overpass API response in JSON with `out geom` (OSM base timestamp 2026-12-08T23:56:49Z).
- **Licence:** Open Database License (ODbL) 1.0.
- **Credit:** © OpenStreetMap contributors.

### `osm/suzuka_pit_building_184422099.json`

- **Source:** OpenStreetMap, way 184422099 "Pit Building" (ピットビル), from the Overpass API query `[out:json];way(184422099);out geom;` (OSM base timestamp 2026-12-09T00:55:51Z). Used to place the start/finish line, which has no element of its own in OSM.
- **Licence and credit:** as above.

### `osm/nagano_places.json`

- **Source:** OpenStreetMap features named 立ヶ花/立ケ花 (Tategahana), 穂保 (Hoyasu) or containing 決壊 (breach) in the box 36.55-36.85 N, 138.15-138.45 E, from the Overpass API query `[out:json];nwr["name"~"立ヶ花|立ケ花|穂保|決壊"](36.55,138.15,36.85,138.45);out tags center;` (OSM base timestamp 2026-12-09T00:54:50Z). OSM has no node for the Tategahana gauge or the Hoyasu breach; the district nodes are used as approximate positions.
- **Licence and credit:** as above.

### `jma/amedas/stations_pref46_kanagawa.html`, `jma/amedas/stations_pref53_mie.html`

- **Source:** Japan Meteorological Agency, past weather data search, station list pages for Kanagawa (prefecture 46) and Mie (53): `https://www.data.jma.go.jp/stats/etrn/select/prefecture.php?prec_no=NN&block_no=&year=2019&month=10&day=12&view=`. Read for the positions and elevations of Hakone (0390) and Yokkaichi (47684).
- **Licence and credit:** as for the 10-minute pages.

## Timeline

### `jma/history/19580926.html`, `jma/history/19590926.html`

- **Source:** Japan Meteorological Agency, "weather events that caused disasters" pages for the Kanogawa Typhoon (26-28 September 1958) <https://www.data.jma.go.jp/obd/stats/data/bosai/report/1958/19580926/19580926.html> and the Isewan Typhoon (26-27 September 1959) <https://www.data.jma.go.jp/obd/stats/data/bosai/report/1959/19590926/19590926.html>. The build reads each event's first day and its dead and missing (figures the pages quote from the Fire and Disaster Management white paper).
- **Licence:** JMA website terms of use (Government of Japan Standard Terms of Use 2.0, compatible with CC BY 4.0).
- **Credit:** Source: Japan Meteorological Agency website, edited.

### Referenced, not copied

- JMA disaster report "令和元年東日本台風（台風第19号）による大雨、暴風等" (10-13 October 2019), <https://www.data.jma.go.jp/stats/data/bosai/report/2019/20191012/20191012.html>: the landfall statement quoted in the JMA labels ("landfall on the Izu Peninsula shortly before 19:00 JST on 12 October"). Credit: Source: Japan Meteorological Agency website, edited.
- Honda Mobilityland (the Suzuka Circuit operator), company history, <https://www.honda-ml.co.jp/company/history/>: confirms the circuit's completion in September 1962 (original course 6,004 m) and the first F1 Japanese Grand Prix at Suzuka in November 1987. All rights reserved by the publisher; only dates and facts are cited.
- Formula 1 race results by season, <https://www.formula1.com/en/results/YEAR/races> for 1987, 2004, 2010, 2014, 2019 and 2024: the dates of the Japanese Grand Prix in those years (1 Nov 1987, 10 Oct 2004, 10 Oct 2010, 5 Oct 2014, 13 Oct 2019, 7 Apr 2024). All rights reserved by the publisher; only dates are cited.
