defmodule TyphoonSaturday.Data.Sources do
  @moduledoc """
  The public sources behind the prepared data, with the licence and the credit
  line each one requires. `data/raw/SOURCES.md` lists the same sources per raw
  file.
  """

  @retrieved "2026-12-08"
  @jma_terms "JMA website terms of use (Government of Japan Standard Terms of Use 2.0, " <>
               "compatible with CC BY 4.0)"

  @sources %{
    "jtwc" => %{
      "name" =>
        "Joint Typhoon Warning Center best track, WP20 2019 (Hagibis), b-deck bwp202019.dat",
      "url" => "https://www.metoc.navy.mil/jtwc/products/best-tracks/2019/2019s-bwp/bwp2019.zip",
      "licence" => "US Government work, not subject to copyright in the United States",
      "credit" => "Joint Typhoon Warning Center (JTWC) best track"
    },
    "ibtracs" => %{
      "name" => "IBTrACS v04r01, storm 2019278N16165 (HAGIBIS), CSV rows",
      "url" =>
        "https://www.ncei.noaa.gov/data/international-best-track-archive-for-climate-stewardship-ibtracs/v04r01/access/csv/",
      "licence" => "NOAA NCEI open data, no restrictions on use",
      "credit" =>
        "Gahtan, J., et al. (2024): IBTrACS Project, Version 4r01. NOAA NCEI, " <>
          "doi:10.25921/82ty-9e16; Knapp, K. R., et al. (2010), BAMS 91, 363-376, " <>
          "doi:10.1175/2009BAMS2755.1"
    },
    "jma_besttrack" => %{
      "name" => "JMA RSMC Tokyo best track (bst_all.zip), storm 1919 HAGIBIS",
      "url" => "https://www.jma.go.jp/jma/jma-eng/jma-center/rsmc-hp-pub-eg/besttrack.html",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency (RSMC Tokyo) best track data, edited"
    },
    "jma_amedas" => %{
      "name" => "JMA past weather data, 10-minute values, AMeDAS Hakone (0390), 10-13 Oct 2019",
      "url" =>
        "https://www.data.jma.go.jp/stats/etrn/view/10min_a1.php?prec_no=46&block_no=0390&year=2019&month=10&day=12&view=p1",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency website (AMeDAS Hakone), edited"
    },
    "jma_station" => %{
      "name" => "JMA past weather data, 10-minute values, Yokkaichi (47684), 11-13 Oct 2019",
      "url" =>
        "https://www.data.jma.go.jp/stats/etrn/view/10min_s1.php?prec_no=53&block_no=47684&year=2019&month=10&day=12&view=p1",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency website (Yokkaichi), edited"
    },
    "mlit_chikuma" => %{
      "name" =>
        "MLIT Hokuriku Regional Development Bureau, Chikuma River Office: flash report on the " <>
          "Chikuma and Sai rivers flood of Typhoon Hagibis (PDF, updated 17 June 2020)",
      "url" => "https://www.hrr.mlit.go.jp/chikuma/",
      "licence" =>
        "MLIT website terms of use (Government of Japan Standard Terms of Use 2.0, " <>
          "compatible with CC BY 4.0)",
      "credit" => "Source: MLIT Chikuma River Office flash report, edited"
    },
    "jma_stations" => %{
      "name" =>
        "JMA past weather data, station list pages for Kanagawa and Mie (station positions)",
      "url" =>
        "https://www.data.jma.go.jp/stats/etrn/select/prefecture.php?prec_no=53&block_no=&year=2019&month=10&day=12&view=",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency website, edited"
    },
    "osm" => %{
      "name" =>
        "OpenStreetMap via the Overpass API: relation 284570 (Suzuka circuit) with its member " <>
          "ways, way 184422099 (pit building), place nodes in Nagano",
      "url" => "https://www.openstreetmap.org/relation/284570",
      "licence" => "Open Database License (ODbL) 1.0",
      "credit" => "© OpenStreetMap contributors"
    },
    "jma_hist_kanogawa" => %{
      "name" => "JMA, weather disasters: Kanogawa Typhoon, 26-28 September 1958",
      "url" =>
        "https://www.data.jma.go.jp/obd/stats/data/bosai/report/1958/19580926/19580926.html",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency website, edited"
    },
    "jma_hist_isewan" => %{
      "name" => "JMA, weather disasters: Isewan Typhoon, 26-27 September 1959",
      "url" =>
        "https://www.data.jma.go.jp/obd/stats/data/bosai/report/1959/19590926/19590926.html",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency website, edited"
    },
    "operator_history" => %{
      "name" =>
        "Honda Mobilityland (Suzuka Circuit operator), company history; cited for dates, " <>
          "not copied",
      "url" => "https://www.honda-ml.co.jp/company/history/",
      "licence" => "All rights reserved by the publisher; only dates and facts are cited",
      "credit" => "Honda Mobilityland company history"
    },
    "f1_results" => %{
      "name" =>
        "Formula 1 race results by season (1987, 2004, 2010, 2014, 2019, 2024); cited for " <>
          "race dates, not copied",
      "url" => "https://www.formula1.com/en/results/2019/races",
      "licence" => "All rights reserved by the publisher; only dates and facts are cited",
      "credit" => "Formula 1 results archive, formula1.com"
    },
    "jma_report" => %{
      "name" => "JMA disaster report: Typhoon Hagibis (No. 19), 10-13 October 2019",
      "url" => "https://www.data.jma.go.jp/stats/data/bosai/report/2019/20191012/20191012.html",
      "licence" => @jma_terms,
      "credit" => "Source: Japan Meteorological Agency website, edited"
    }
  }

  @doc "Retrieval date of every raw input."
  def retrieved, do: @retrieved

  @doc "The sources with the given ids, keyed by id, with the retrieval date."
  @spec take([String.t()]) :: %{String.t() => map()}
  def take(ids) do
    Map.new(ids, fn id -> {id, Map.put(Map.fetch!(@sources, id), "retrieved", @retrieved)} end)
  end

  @doc "The credit lines of the given sources, joined."
  @spec credit([String.t()]) :: String.t()
  def credit(ids), do: Enum.map_join(ids, "; ", &Map.fetch!(@sources, &1)["credit"])
end
