defmodule TyphoonSaturday.PluginShapes do
  @moduledoc """
  The value rules of the headless CMS field plugins that hold the prepared
  data, re-implemented as plain checks so the data build can be tested without
  the CMS.

  Each `validate/3` clause mirrors one validator in the CMS repository; the
  path of that file is given in the clause's comment and in the names of the
  tests that use it. Every check returns `:ok` or `{:error, message}` with the
  same first error the CMS would report for the rules covered here.

  Every plugin field of the story's content model has a clause here:
  storm track, time series, GeoJSON, lap trace, fuzzy date, map camera, scene
  shot, transcript, color picker (hex) and rating.

  The CMS also caps the encoded `data` of one entry at 1,000,000 bytes
  (`lib/cms/content/changes/validate_data.ex`, `@default_max_bytes`); see
  `entry_bytes_ok?/1`.
  """

  @entry_max_bytes 1_000_000
  @time_regex ~r/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(Z|[+-]\d{2}:\d{2})\z/
  @url_regex ~r/\Ahttps?:\/\/[^\s\/?#]+\S*\z/

  def entry_max_bytes, do: @entry_max_bytes

  @doc "True when `value` encodes to at most the CMS entry cap."
  def entry_bytes_ok?(value), do: byte_size(Jason.encode!(value)) <= @entry_max_bytes

  # -- storm-track-field ---------------------------------------------------------
  # plugins/storm-track-field/backend/field_plugin.ex

  @storm_keys ~w(storm_id name source fixes)
  @fix_keys ~w(time lng lat status wind_kt pressure_mb record radii_34_nm radii_50_nm radii_64_nm)
  @statuses ~w(DB TD TS HU EX SD SS LO WV DS)
  @records ["" | ~w(L P I W C G R S T)]

  def validate(type, value, config \\ %{})

  # Every plugin accepts an empty field.
  def validate(_type, nil, _config), do: :ok

  def validate(:storm_track, value, config) when is_map(value) do
    max = config_int(config, "max_fixes", 2, 1000)

    with :ok <- keys(value, @storm_keys, ""),
         :ok <- check(match_string?(value["storm_id"], ~r/\A[A-Z]{2}\d{2}\d{4}\z/), "storm_id"),
         :ok <- check(text?(value["name"], 1, 80), "name"),
         :ok <- check(nullable_text?(value, "source", 200), "source"),
         :ok <- check(is_list(value["fixes"]), "fixes must be a list"),
         :ok <- check(length(value["fixes"]) in 2..max//1, "fixes count") do
      each_ordered(value["fixes"], "fixes", &storm_fix/2, &parse_time(&1["time"]))
    end
  end

  # -- time-series-field ---------------------------------------------------------
  # plugins/time-series-field/backend/field_plugin.ex

  @series_keys ~w(variable label unit datum interval_s time_zone source source_url points)

  def validate(:time_series, value, config) when is_map(value) do
    max = config_int(config, "max_points", 1, 20_000)

    with :ok <- keys(value, @series_keys, ""),
         :ok <- check(text?(value["variable"], 1, 60), "variable"),
         :ok <- check(text?(value["label"], 1, 120), "label"),
         :ok <- check(text?(value["unit"], 0, 20), "unit"),
         :ok <- check(nullable_text?(value, "datum", 40), "datum"),
         :ok <- check(positive_int_or_nil?(value, "interval_s"), "interval_s"),
         :ok <- check(Map.get(value, "time_zone", "UTC") == "UTC", "time_zone"),
         :ok <- check(nullable_text?(value, "source", 300), "source"),
         :ok <- check(nullable_url?(value, "source_url"), "source_url"),
         :ok <- check(is_list(value["points"]), "points must be a list"),
         :ok <- check(length(value["points"]) in 1..max//1, "points count"),
         :ok <- check(byte_size(Jason.encode!(value)) <= 600 * 1024, "over 600 KB") do
      each_ordered(value["points"], "points", &series_point/2, fn [t, _] -> parse_time(t) end)
    end
  end

  # -- geojson-field -------------------------------------------------------------
  # plugins/geojson-field/backend/field_plugin.ex

  @geometry_types ~w(Point MultiPoint LineString MultiLineString Polygon MultiPolygon GeometryCollection)

  def validate(:geojson, value, config) when is_map(value) do
    allowed =
      case config["allowed_geometry_types"] do
        [_ | _] = list -> Enum.filter(list, &(&1 in @geometry_types))
        _ -> @geometry_types
      end

    s = %{max: config_int(config, "max_features", 1, 5000, 500), allowed: allowed}

    with :ok <- check(byte_size(Jason.encode!(value)) <= 512 * 1024, "over 512 KB") do
      geojson_object("$", value, s)
    end
  end

  # -- lap-trace-field -----------------------------------------------------------
  # plugins/lap-trace-field/backend/field_plugin.ex

  def validate(:lap_trace, value, config) when is_map(value) do
    max = config_int(config, "max_samples", 2, 12_000)
    samples = value["samples"]

    with :ok <- keys(value, ~w(version hz length_m samples), ""),
         :ok <- check(value["version"] === 1, "version must be 1"),
         :ok <- check(number_in?(value["hz"], 5, 60), "hz"),
         :ok <- check(is_number(value["length_m"]) and value["length_m"] > 0, "length_m"),
         :ok <- check(is_list(samples), "samples must be a list"),
         :ok <- check(length(samples) * 10 * 12 <= 1_500_000, "trace is too large"),
         :ok <- check(length(samples) in 2..max//1, "samples count") do
      lap_rows(samples, length(samples) / value["hz"] * 1000 * 1.5, value["length_m"])
    end
  end

  # -- fuzzy-date-field ----------------------------------------------------------
  # plugins/fuzzy-date-field/backend/field_plugin.ex

  @precisions ~w(day month year decade century)

  def validate(:fuzzy_date, value, config) when is_map(value) do
    allowed =
      case Enum.filter(@precisions, &(&1 in List.wrap(config["allowed_precisions"]))) do
        [] -> @precisions
        list -> list
      end

    with :ok <- keys(value, ~w(year month day precision circa label), ""),
         :ok <- check(is_integer(value["year"]) and value["year"] != 0, "year"),
         :ok <- check(abs(value["year"]) <= 99_999, "year range"),
         :ok <- check(value["precision"] in allowed, "precision"),
         :ok <- check(value["month"] in [nil | Enum.to_list(1..12)], "month"),
         :ok <- check(value["day"] in [nil | Enum.to_list(1..31)], "day"),
         :ok <- fuzzy_consistency(value),
         :ok <- check(is_boolean(Map.get(value, "circa", false)), "circa") do
      check(nullable_text?(value, "label", 80), "label")
    end
  end

  # -- color-picker ---------------------------------------------------------------
  # plugins/color-picker/backend/field_plugin.ex (hex format only)

  def validate(:color_picker, value, config) when is_binary(value) do
    alpha? = config["allow_alpha"] == true

    cond do
      (config["format"] || "hex") != "hex" -> {:error, "only the hex format is mirrored here"}
      Regex.match?(~r/\A#[0-9A-Fa-f]{6}\z/, value) -> :ok
      Regex.match?(~r/\A#[0-9A-Fa-f]{3}\z/, value) -> :ok
      alpha? and Regex.match?(~r/\A#([0-9A-Fa-f]{8}|[0-9A-Fa-f]{4})\z/, value) -> :ok
      true -> {:error, "Invalid hex color format"}
    end
  end

  def validate(:color_picker, _value, _config), do: {:error, "Color must be a string"}

  # -- rating-field ---------------------------------------------------------------
  # plugins/rating-field/backend/field_plugin.ex

  def validate(:rating, value, config) when is_integer(value) do
    max = config["max_rating"] || 5

    cond do
      value < 0 -> {:error, "Rating cannot be negative"}
      value > max -> {:error, "Rating cannot exceed #{max}"}
      true -> :ok
    end
  end

  def validate(:rating, _value, _config), do: {:error, "Rating must be an integer"}

  # -- map-camera-field -----------------------------------------------------------
  # plugins/map-camera-field/backend/field_plugin.ex

  def validate(:map_camera, value, _config) when is_map(value) do
    with :ok <- keys(value, ~w(center zoom pitch bearing duration_ms mode), ""),
         :ok <- camera_center(value["center"]),
         :ok <- optional_number(value, "zoom", 0, 22, true),
         :ok <- optional_number(value, "pitch", 0, 85, false),
         :ok <- optional_number(value, "bearing", -180, 180, false),
         :ok <- present_check(value, "duration_ms", &int_in?(&1, 0, 20_000)) do
      present_check(value, "mode", &(&1 in ~w(fly ease jump)))
    end
  end

  # -- scene-shot-field -----------------------------------------------------------
  # plugins/scene-shot-field/backend/field_plugin.ex

  def validate(:scene_shot, value, config) when is_map(value) do
    bounds = shot_bounds(config)

    with :ok <- keys(value, ~w(position target fov roll duration_ms ease label), ""),
         {:ok, position} <- shot_point(value, "position", bounds),
         {:ok, target} <- shot_point(value, "target", bounds),
         :ok <- check(distance(position, target) > 0.01, "position and target too close"),
         :ok <- optional_number(value, "fov", 18, 90, false),
         :ok <- optional_number(value, "roll", -180, 180, false),
         :ok <- present_check(value, "duration_ms", &(whole?(&1) and &1 >= 0 and &1 <= 20_000)),
         :ok <- present_check(value, "ease", &(&1 in ~w(linear out-expo in-out-cubic))) do
      present_check(value, "label", &text?(&1, 0, 80))
    end
  end

  # -- transcript-field -----------------------------------------------------------
  # plugins/transcript-field/backend/field_plugin.ex

  @transcript_keys ~w(language media_url speakers segments source source_url license)
  @media_regex ~r/\A(https?:\/\/[^\s\/?#]+\S*|\/[^\s\/]\S*|media:[A-Za-z0-9_-]{1,64})\z/

  def validate(:transcript, value, config) when is_map(value) do
    max = config_int(config, "max_segments", 1, 2000)

    with :ok <- keys(value, @transcript_keys, ""),
         :ok <-
           check(
             match_string?(value["language"], ~r/\A[a-z]{2,3}(-[A-Za-z0-9]{2,8})*\z/),
             "language"
           ),
         :ok <-
           nil_or_check(
             value,
             "media_url",
             &(text?(&1, 0, 2000) and match_string?(&1, @media_regex))
           ),
         {:ok, ids} <- transcript_speakers(Map.get(value, "speakers", [])),
         :ok <- check(nullable_text?(value, "source", 300), "source"),
         :ok <- check(nullable_url?(value, "source_url"), "source_url"),
         :ok <- check(nullable_text?(value, "license", 120), "license"),
         :ok <- check(is_list(value["segments"]), "segments must be a list"),
         :ok <- check(length(value["segments"]) in 1..max//1, "segments count") do
      transcript_segments(value["segments"], ids)
    end
  end

  def validate(type, _value, _config), do: {:error, "#{type} value must be an object"}

  # -- storm-track helpers -------------------------------------------------------

  defp storm_fix(fix, p) when is_map(fix) do
    with :ok <- keys(fix, @fix_keys, p <> " "),
         :ok <- check(parse_time(fix["time"]) != :error, "#{p}.time"),
         :ok <- check(number_in?(fix["lng"], -180, 180), "#{p}.lng"),
         :ok <- check(number_in?(fix["lat"], -90, 90), "#{p}.lat"),
         :ok <- check(fix["status"] in @statuses, "#{p}.status"),
         :ok <- check(int_in?(fix["wind_kt"], 0, 200), "#{p}.wind_kt"),
         :ok <- check(nil_or(fix, "pressure_mb", &int_in?(&1, 850, 1050)), "#{p}.pressure_mb"),
         :ok <- check(Map.get(fix, "record", "") in @records, "#{p}.record") do
      Enum.reduce_while(~w(radii_34_nm radii_50_nm radii_64_nm), :ok, fn key, :ok ->
        case check(nil_or(fix, key, &radii?/1), "#{p}.#{key}") do
          :ok -> {:cont, :ok}
          error -> {:halt, error}
        end
      end)
    end
  end

  defp storm_fix(_fix, p), do: {:error, "#{p} must be an object"}

  defp radii?([_, _, _, _] = list), do: Enum.all?(list, &int_in?(&1, 0, 999))
  defp radii?(_), do: false

  # -- time-series helpers -------------------------------------------------------

  defp series_point([time, value], p) do
    with :ok <- check(parse_time(time) != :error, "#{p}.time") do
      check(is_nil(value) or is_number(value), "#{p}.value")
    end
  end

  defp series_point(_point, p), do: {:error, "#{p} must be [time, value]"}

  # -- geojson helpers -----------------------------------------------------------

  defp geojson_object(path, %{"type" => "FeatureCollection", "features" => features}, s)
       when is_list(features) do
    with :ok <- check(length(features) <= s.max, "#{path}: too many features") do
      features
      |> Enum.with_index()
      |> all_ok(fn {feature, i} ->
        p = "#{path}.features[#{i}]"

        case feature do
          %{"type" => "Feature"} -> geojson_object(p, feature, s)
          _ -> {:error, "#{p}: FeatureCollection members must be Feature objects"}
        end
      end)
    end
  end

  defp geojson_object(path, %{"type" => "Feature"} = feature, s) do
    properties_ok = Map.get(feature, "properties") == nil or is_map(feature["properties"])

    case Map.fetch(feature, "geometry") do
      {:ok, nil} ->
        check(properties_ok, "#{path}: properties")

      {:ok, %{} = g} ->
        with :ok <- geometry(path <> ".geometry", g, s), do: check(properties_ok, path)

      _ ->
        {:error, "#{path}: Feature needs a geometry member"}
    end
  end

  defp geojson_object(path, %{"type" => type} = g, s) when type in @geometry_types,
    do: geometry(path, g, s)

  defp geojson_object(path, _value, _s), do: {:error, "#{path}: unsupported GeoJSON object"}

  defp geometry(path, %{"type" => type} = g, s) when type in @geometry_types do
    if type in s.allowed,
      do: allowed_geometry(path, g, s),
      else: {:error, "#{path}: geometry type #{inspect(type)} is not allowed"}
  end

  defp geometry(path, _g, _s), do: {:error, "#{path}: geometry needs a string type"}

  defp allowed_geometry(path, %{"type" => "GeometryCollection", "geometries" => gs}, s)
       when is_list(gs),
       do: gs |> Enum.with_index() |> all_ok(fn {g, i} -> geometry("#{path}[#{i}]", g, s) end)

  defp allowed_geometry(path, %{"type" => type, "coordinates" => c}, _s)
       when type != "GeometryCollection" do
    case type do
      "Point" -> position(path, c)
      "MultiPoint" -> list_of(path, c, &position/2)
      "LineString" -> line(path, c)
      "MultiLineString" -> list_of(path, c, &line/2)
      "Polygon" -> polygon(path, c)
      "MultiPolygon" -> list_of(path, c, &polygon/2)
    end
  end

  defp allowed_geometry(path, _g, _s),
    do: {:error, "#{path}: geometry needs coordinates (or geometries)"}

  defp line(path, c) when is_list(c) and length(c) >= 2, do: list_of(path, c, &position/2)
  defp line(path, _c), do: {:error, "#{path}: LineString needs at least 2 positions"}

  defp polygon(path, [_ | _] = rings) do
    list_of(path, rings, fn p, ring ->
      with :ok <- check(is_list(ring) and length(ring) >= 4, "#{p}: ring needs 4 positions"),
           :ok <- list_of(p, ring, &position/2) do
        check(List.first(ring) == List.last(ring), "#{p}: ring must be closed")
      end
    end)
  end

  defp polygon(path, _rings), do: {:error, "#{path}: Polygon needs a ring"}

  defp position(path, [lng, lat | rest] = pos) when length(pos) <= 3 do
    with :ok <- check(Enum.all?([lng, lat | rest], &is_number/1), "#{path}: position numbers"),
         :ok <- check(lng >= -180 and lng <= 180, "#{path}: longitude") do
      check(lat >= -90 and lat <= 90, "#{path}: latitude")
    end
  end

  defp position(path, _pos), do: {:error, "#{path}: position must be [lng, lat(, alt)]"}

  defp list_of(path, list, fun) when is_list(list),
    do: list |> Enum.with_index() |> all_ok(fn {item, i} -> fun.("#{path}[#{i}]", item) end)

  defp list_of(path, _list, _fun), do: {:error, "#{path}: coordinates must be an array"}

  # -- lap-trace helpers ---------------------------------------------------------

  defp lap_rows(samples, bound, length_m) do
    samples
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, nil}, fn {row, i}, {:ok, prev_t} ->
      case lap_row(row, "samples[#{i}]", i == 0, prev_t, bound, length_m) do
        :ok -> {:cont, {:ok, hd(row)}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, _} -> :ok
      error -> error
    end
  end

  defp lap_row([t, s, x, z, yaw, v, thr, brk, steer, gear] = row, p, first?, prev_t, bound, len) do
    pi = :math.pi()

    with :ok <- check(Enum.all?(row, &is_number/1), "#{p} must be finite numbers"),
         :ok <- check(not first? or t == 0, "#{p}[0] t must be 0"),
         :ok <- check(prev_t == nil or t >= prev_t, "#{p}[0] t decreases"),
         :ok <- check(t <= bound, "#{p}[0] t exceeds the duration bound"),
         :ok <- check(s >= 0 and s <= len, "#{p}[1] s"),
         :ok <- check(abs(x) <= 20_000 and abs(z) <= 20_000, "#{p} x/z"),
         :ok <- check(yaw > -pi and yaw <= pi, "#{p}[4] yaw"),
         :ok <- check(v >= 0 and v <= 120, "#{p}[5] v"),
         :ok <- check(thr >= 0 and thr <= 1 and brk >= 0 and brk <= 1, "#{p} thr/brk"),
         :ok <- check(steer >= -1 and steer <= 1, "#{p}[8] steer") do
      check(whole?(gear) and gear >= 0 and gear <= 8, "#{p}[9] gear")
    end
  end

  defp lap_row(_row, p, _first?, _prev_t, _bound, _len),
    do: {:error, "#{p} must be a row of 10 numbers"}

  defp whole?(n) when is_integer(n), do: true
  defp whole?(n) when is_float(n), do: n == Float.round(n)
  defp whole?(_n), do: false

  # -- fuzzy-date helpers --------------------------------------------------------

  defp fuzzy_consistency(%{"precision" => "day"} = v) do
    with :ok <- check(v["month"] != nil and v["day"] != nil, "day precision needs month and day") do
      check(v["day"] <= days_in_month(v["year"], v["month"]), "day not in month")
    end
  end

  defp fuzzy_consistency(%{"precision" => "month"} = v),
    do: check(v["month"] != nil and v["day"] == nil, "month precision needs month only")

  defp fuzzy_consistency(%{"precision" => p, "year" => year} = v) do
    with :ok <- check(v["month"] == nil and v["day"] == nil, "#{p} precision takes no month") do
      cond do
        p == "decade" -> check(rem(year, 10) == 0, "decade year")
        p == "century" -> check(rem(year, 100) == 0, "century year")
        true -> :ok
      end
    end
  end

  # Proleptic Gregorian; there is no year 0, so 1 BCE is astronomical year 0.
  defp days_in_month(year, 2) do
    y = if year < 0, do: year + 1, else: year
    if rem(y, 4) == 0 and (rem(y, 100) != 0 or rem(y, 400) == 0), do: 29, else: 28
  end

  defp days_in_month(_year, month) when month in [4, 6, 9, 11], do: 30
  defp days_in_month(_year, _month), do: 31

  # -- map-camera and scene-shot helpers -------------------------------------------

  defp camera_center([lng, lat]) when is_number(lng) and is_number(lat) do
    check(lng >= -180 and lng <= 180 and lat >= -90 and lat <= 90, "center out of range")
  end

  defp camera_center(_center), do: {:error, "center must be [lng, lat]"}

  defp optional_number(map, key, min, max, required?) do
    case Map.fetch(map, key) do
      :error -> check(not required?, "#{key} is required")
      {:ok, n} -> check(number_in?(n, min, max), "#{key} must be between #{min} and #{max}")
    end
  end

  defp shot_bounds(%{"bounds" => %{"min" => [_, _, _] = min, "max" => [_, _, _] = max}}) do
    if Enum.all?(min ++ max, &is_number/1) and
         Enum.all?(Enum.zip(min, max), fn {lo, hi} -> lo <= hi end),
       do: {min, max}
  end

  defp shot_bounds(_config), do: nil

  defp shot_point(map, key, bounds) do
    case Map.get(map, key) do
      [_, _, _] = point ->
        inside? =
          Enum.all?(point, &number_in?(&1, -10_000, 10_000)) and
            (bounds == nil or
               point
               |> Enum.zip(Tuple.to_list(bounds) |> Enum.zip())
               |> Enum.all?(fn {n, {lo, hi}} -> n >= lo and n <= hi end))

        if inside?, do: {:ok, point}, else: {:error, "#{key} out of range"}

      _ ->
        {:error, "#{key} must be [x, y, z]"}
    end
  end

  defp distance(a, b) do
    a |> Enum.zip(b) |> Enum.map(fn {p, q} -> (p - q) ** 2 end) |> Enum.sum() |> :math.sqrt()
  end

  # -- transcript helpers -----------------------------------------------------------

  defp transcript_speakers(speakers) when is_list(speakers) and length(speakers) <= 100 do
    Enum.reduce_while(Enum.with_index(speakers), {:ok, MapSet.new()}, fn {speaker, i},
                                                                         {:ok, ids} ->
      p = "speakers[#{i}]"

      result =
        with true <- is_map(speaker) || {:error, "#{p} must be an object"},
             :ok <- keys(speaker, ~w(id name role), p <> " "),
             :ok <-
               check(match_string?(speaker["id"], ~r/\A[a-z0-9][a-z0-9_-]{0,39}\z/), "#{p}.id"),
             :ok <- check(text?(speaker["name"], 1, 80), "#{p}.name"),
             :ok <- check(nullable_text?(speaker, "role", 80), "#{p}.role") do
          check(not MapSet.member?(ids, speaker["id"]), "#{p}.id duplicates")
        end

      case result do
        :ok -> {:cont, {:ok, MapSet.put(ids, speaker["id"])}}
        error -> {:halt, error}
      end
    end)
  end

  defp transcript_speakers(_speakers), do: {:error, "speakers must be a list of at most 100"}

  defp transcript_segments(segments, ids) do
    segments
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, 0}, fn {segment, i}, {:ok, previous_end} ->
      p = "segments[#{i}]"

      result =
        with true <- is_map(segment) || {:error, "#{p} must be an object"},
             :ok <- keys(segment, ~w(start end speaker text), p <> " "),
             :ok <- check(is_number(segment["start"]) and segment["start"] >= 0, "#{p}.start"),
             :ok <-
               check(is_number(segment["end"]) and segment["end"] > segment["start"], "#{p}.end"),
             :ok <- nil_or_check(segment, "speaker", &MapSet.member?(ids, &1)),
             :ok <-
               check(
                 text?(segment["text"], 1, 2000) and String.trim(segment["text"]) != "",
                 "#{p}.text"
               ) do
          check(segment["start"] >= previous_end, "#{p}.start overlaps")
        end

      case result do
        :ok -> {:cont, {:ok, segment["end"]}}
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, _} -> :ok
      error -> error
    end
  end

  # A present key must pass, even when its value is nil.
  defp present_check(map, key, fun) do
    case Map.fetch(map, key) do
      :error -> :ok
      {:ok, value} -> check(fun.(value), "#{key}")
    end
  end

  defp nil_or_check(map, key, fun) do
    case Map.get(map, key) do
      nil -> :ok
      value -> check(fun.(value), "#{key}")
    end
  end

  # -- shared helpers ------------------------------------------------------------

  defp keys(map, allowed, prefix) do
    case map |> Map.keys() |> Enum.reject(&(&1 in allowed)) |> Enum.sort() do
      [] -> :ok
      [key | _] -> {:error, "#{prefix}unknown key #{inspect(key)}"}
    end
  end

  defp each_ordered(items, name, check_item, time_of) do
    items
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, nil}, fn {item, i}, {:ok, previous} ->
      p = "#{name}[#{i}]"

      with :ok <- check_item.(item, p),
           {:ok, time} <- time_of.(item),
           :ok <- check(previous == nil or DateTime.compare(time, previous) == :gt, "#{p} order") do
        {:cont, {:ok, time}}
      else
        error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, _} -> :ok
      error -> error
    end
  end

  defp all_ok(enum, fun) do
    Enum.reduce_while(enum, :ok, fn item, :ok ->
      case fun.(item) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp parse_time(t) when is_binary(t) do
    with true <- Regex.match?(@time_regex, t),
         {:ok, dt, _offset} <- DateTime.from_iso8601(t) do
      {:ok, dt}
    else
      _ -> :error
    end
  end

  defp parse_time(_t), do: :error

  defp check(true, _message), do: :ok
  defp check(_false, message), do: {:error, message}

  defp text?(s, min, max) when is_binary(s), do: String.length(s) in min..max//1
  defp text?(_s, _min, _max), do: false

  defp nullable_text?(map, key, max) do
    case Map.get(map, key) do
      nil -> true
      s -> text?(s, 0, max)
    end
  end

  defp nullable_url?(map, key) do
    case Map.get(map, key) do
      nil -> true
      u when is_binary(u) -> String.length(u) <= 2000 and Regex.match?(@url_regex, u)
      _ -> false
    end
  end

  defp positive_int_or_nil?(map, key) do
    case Map.get(map, key) do
      nil -> true
      n -> is_integer(n) and n > 0
    end
  end

  defp nil_or(map, key, fun) do
    case Map.get(map, key) do
      nil -> true
      value -> fun.(value)
    end
  end

  defp match_string?(s, regex) when is_binary(s), do: Regex.match?(regex, s)
  defp match_string?(_s, _regex), do: false

  defp number_in?(n, min, max), do: is_number(n) and n >= min and n <= max
  defp int_in?(n, min, max), do: is_integer(n) and n >= min and n <= max

  defp config_int(config, key, min, max, default \\ nil) do
    case config[key] do
      n when is_integer(n) and n >= min and n <= max -> n
      _ -> default || max
    end
  end
end
