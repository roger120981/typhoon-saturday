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

### Referenced, not copied

- JMA disaster report "令和元年東日本台風（台風第19号）による大雨、暴風等" (10-13 October 2019), <https://www.data.jma.go.jp/stats/data/bosai/report/2019/20191012/20191012.html>: the landfall statement quoted in the JMA labels ("landfall on the Izu Peninsula shortly before 19:00 JST on 12 October"). Credit: Source: Japan Meteorological Agency website, edited.
