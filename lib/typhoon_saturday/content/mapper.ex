defmodule TyphoonSaturday.Content.Mapper do
  @moduledoc """
  Turns the CMS's entries into what the app serves: the `Story` the page
  renders and the JSON datasets of `/data/<key>.json`.

  Its input is the CMS's published entries by content type, as the REST API
  lists them (`%{"id", "status", "data", "relations"}`, relations as
  `[%{"id"}]`). The bundled snapshot has the same shape.

  Everything that reaches HTML or CSS is checked here: slugs and keys,
  `#rrggbb` accents, camera ranges, non-empty copy within length limits and
  `https` credit links. One bad value rejects the whole bundle, so the app
  keeps serving the content it has rather than a broken page.
  """

  alias TyphoonSaturday.Content.Chapter
  alias TyphoonSaturday.Content.Dataset
  alias TyphoonSaturday.Content.Story

  defmodule Bundle do
    @moduledoc "A story and its datasets, by key."
    @enforce_keys [:story, :datasets]
    defstruct [:story, :datasets]

    @type t :: %__MODULE__{
            story: TyphoonSaturday.Content.Story.t(),
            datasets: %{String.t() => TyphoonSaturday.Content.Dataset.t()}
          }
  end

  # Content types whose entries are datasets of their own, with the field
  # holding the plugin value.
  @dataset_types [
    {"storm_track", "track"},
    {"series", "series"},
    {"map_layer", "geojson"},
    {"lap", "trace"}
  ]
  # Chapter relation fields pointing at datasets, in the order they are listed.
  @dataset_relations ~w(storm_tracks series map_layers lap)
  @reserved ~w(index timeline shots narration)

  @slug ~r/\A[a-z0-9]+(-[a-z0-9]+)*\z/
  @dataset_key ~r/\A[a-z0-9]+(_[a-z0-9]+)*\z/
  @hex_color ~r/\A#[0-9a-fA-F]{6}\z/
  @https_url ~r{\Ahttps://[^\s"'<>\\]+\z}
  @modes ~w(fly ease jump)

  @doc "Maps entries by content type to a bundle, or explains what is wrong."
  @spec bundle(%{String.t() => [map()]}) :: {:ok, Bundle.t()} | {:error, String.t()}
  def bundle(entries) when is_map(entries) do
    entries = without_placeholders(entries)
    keys_by_id = keys_by_id(entries)
    datasets = datasets(entries)
    chapters = chapters(list(entries, "chapter"), keys_by_id, datasets)
    story = story(list(entries, "story"), Enum.map(chapters, &elem(&1, 0)))

    extra = [
      Dataset.new("timeline", "timeline", "Timeline", %{"events" => events(entries)}),
      Dataset.new("shots", "shots", "Camera shots", %{"shots" => shots(entries)}),
      Dataset.new("narration", "narration", "Narration", %{"chapters" => narration(chapters)})
    ]

    all = Map.merge(datasets, Map.new(extra, &{&1.key, &1}))
    index = index(all, story.chapters)

    {:ok, %Bundle{story: story, datasets: Map.put(all, "index", index)}}
  catch
    {:invalid, message} -> {:error, message}
  end

  # -- story ----------------------------------------------------------------------

  # Hologram before 0.13 fills its own `…_PLACEHOLDER` tokens into the rendered
  # document by text replacement, so a token inside content could inject
  # markup (GHSA-j232-gr87-p7h2). No string from the CMS keeps one: the marker
  # is removed until none is left, so it cannot be reassembled from pieces.
  @placeholder "_PLACEHOLDER"

  defp without_placeholders(value) when is_binary(value) do
    if String.contains?(value, @placeholder),
      do: value |> String.replace(@placeholder, "") |> without_placeholders(),
      else: value
  end

  defp without_placeholders(value) when is_list(value),
    do: Enum.map(value, &without_placeholders/1)

  defp without_placeholders(value) when is_map(value) and not is_struct(value),
    do:
      Map.new(value, fn {key, each} -> {without_placeholders(key), without_placeholders(each)} end)

  defp without_placeholders(value), do: value

  defp story(entries, chapters) do
    data =
      case Enum.find(entries, &(&1["data"]["key"] == "story")) || List.first(entries) do
        %{"data" => data} -> data
        _ -> invalid!("the CMS has no published story entry")
      end

    if chapters == [], do: invalid!("the story has no published chapters")

    %Story{
      title: text!(data["title"], 200, "story title"),
      dek: text!(data["dek"], 1000, "story dek"),
      byline: optional_text!(data["byline"], 200, "story byline"),
      notices: list!(data["notices"], 12, "story notices", &text!(&1, 1000, "story notice")),
      credits: list!(data["credits"], 40, "story credits", &credit!/1),
      chapters: chapters
    }
  end

  defp credit!(%{} = credit) do
    name = text!(credit["name"], 200, "credit name")

    %{
      name: name,
      credit: text!(credit["credit"], 2000, "credit of #{name}"),
      licence: optional_text!(credit["licence"], 300, "licence of #{name}"),
      url: url!(credit["url"], "url of credit #{name}")
    }
  end

  defp credit!(other), do: invalid!("a credit must be an object, got #{inspect(other)}")

  defp url!(nil, _label), do: nil

  defp url!(url, label) do
    if is_binary(url) and byte_size(url) <= 2000 and url =~ @https_url and
         URI.parse(url).host not in [nil, ""],
       do: url,
       else: invalid!("#{label} must be an https URL")
  end

  # -- chapters ---------------------------------------------------------------------

  # Returns `[{chapter, narration}]`, in reading order.
  defp chapters(entries, keys_by_id, datasets) do
    entries
    |> Enum.map(&chapter(&1, keys_by_id, datasets))
    |> Enum.sort_by(fn {chapter, position, _narration} -> {position, chapter.id} end)
    |> Enum.map(fn {chapter, _position, narration} -> {chapter, narration} end)
    |> tap(fn chapters ->
      ids = Enum.map(chapters, &elem(&1, 0).id)
      if ids != Enum.uniq(ids), do: invalid!("chapter keys must be unique")
    end)
  end

  defp chapter(%{"data" => data} = entry, keys_by_id, datasets) do
    id = slug!(data["key"])
    related = &related(entry, &1, keys_by_id)

    chapter = %Chapter{
      id: id,
      title: text!(data["title"], 200, "title of chapter #{id}"),
      paragraphs: paragraphs!(data["body"], id),
      accent: accent!(data["accent"], id),
      camera: camera!(data["camera"], id),
      datasets:
        @dataset_relations |> Enum.flat_map(related) |> Enum.filter(&Map.has_key?(datasets, &1)),
      events: related.("events"),
      shots: related.("shots"),
      narration: narration!(data["narration"], id)
    }

    {chapter, position!(data["position"], id), data["narration"]}
  end

  defp slug!(key) do
    if is_binary(key) and byte_size(key) <= 80 and key =~ @slug,
      do: key,
      else: invalid!("chapter key #{inspect(key)} must be a slug (a-z, 0-9 and dashes)")
  end

  defp position!(position, id) do
    if is_number(position) and position == trunc(position) and trunc(position) in 1..99,
      do: trunc(position),
      else: invalid!("position of chapter #{id} must be a whole number from 1 to 99")
  end

  defp paragraphs!(body, id) do
    text = text!(body, 20_000, "body of chapter #{id}")

    paragraphs =
      text |> String.split(~r/\n\s*\n/) |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

    if length(paragraphs) in 1..12,
      do: paragraphs,
      else: invalid!("body of chapter #{id} must have 1 to 12 paragraphs")
  end

  defp accent!(accent, id) do
    if is_binary(accent) and accent =~ @hex_color,
      do: String.downcase(accent),
      else: invalid!("accent of chapter #{id} must be a #rrggbb color")
  end

  defp camera!(%{"center" => [lng, lat]} = camera, id) when is_number(lng) and is_number(lat) do
    label = "camera of chapter #{id}"

    number = fn key, default, min, max ->
      range!(Map.get(camera, key, default), min, max, "#{label}: #{key}")
    end

    mode = Map.get(camera, "mode") || "fly"

    if mode not in @modes,
      do: invalid!("#{label}: mode must be one of #{Enum.join(@modes, ", ")}")

    duration =
      range!(Map.get(camera, "duration_ms") || 2000, 0, 1_000_000, "#{label}: duration_ms")

    %{
      "center" => [
        range!(lng, -180, 180, "#{label}: longitude"),
        range!(lat, -90, 90, "#{label}: latitude")
      ],
      "zoom" => number.("zoom", nil, 0, 22),
      "pitch" => number.("pitch", 0, 0, 85),
      "bearing" => number.("bearing", 0, -180, 180),
      # The page moves the map for at most ten seconds.
      "duration_ms" => duration |> round() |> min(10_000),
      "mode" => mode
    }
  end

  defp camera!(_camera, id), do: invalid!("camera of chapter #{id} must have a [lng, lat] center")

  defp range!(value, min, max, label) do
    if is_number(value) and value >= min and value <= max,
      do: value,
      else: invalid!("#{label} must be a number from #{min} to #{max}")
  end

  # The transcript-field value the page renders: where the recording is
  # served (a path of this site or an https URL) and its sentences in order.
  defp narration!(nil, _id), do: nil

  defp narration!(%{"media_url" => url, "segments" => [_ | _] = segments}, id)
       when length(segments) <= 200 do
    label = "narration of chapter #{id}"

    media_url =
      if is_binary(url) and url =~ ~r{\A/(?!/)[a-z0-9_\-/.]+\z} and
           not String.contains?(url, ".."),
         do: url,
         else: url!(url, label)

    {cues, _end} =
      Enum.map_reduce(segments, 0, fn segment, previous_end ->
        cue = cue!(segment, previous_end, label)
        {cue, cue.end}
      end)

    %{media_url: media_url, cues: cues}
  end

  defp narration!(_narration, id),
    do: invalid!("narration of chapter #{id} must have a media_url and segments")

  defp cue!(%{"start" => start, "end" => stop, "text" => text}, previous_end, label)
       when is_number(start) and is_number(stop) do
    if start < previous_end or stop <= start,
      do: invalid!("#{label}: a cue at #{start} s runs backwards or overlaps the one before")

    %{start: start / 1, end: stop / 1, text: text!(text, 1000, "#{label}: cue text")}
  end

  defp cue!(_segment, _previous_end, label), do: invalid!("#{label}: malformed cue")

  defp related(%{"relations" => relations}, field, keys_by_id) when is_map(relations) do
    for %{"id" => id} <- List.wrap(relations[field]),
        {_type, key} <- [keys_by_id[id]],
        key != nil,
        do: key
  end

  defp related(_entry, _field, _keys_by_id), do: []

  defp narration(chapters) do
    for {chapter, %{} = transcript} <- chapters, into: %{}, do: {chapter.id, transcript}
  end

  # -- datasets ---------------------------------------------------------------------

  defp datasets(entries) do
    for {type, value_field} <- @dataset_types,
        %{"data" => data} <- list(entries, type),
        into: %{} do
      key = dataset_key!(data["key"], type)
      title = optional_text!(data["title"], 300, "title of #{type} #{key}")

      unless is_map(data[value_field]),
        do: invalid!("#{type} #{key} has no #{value_field} value")

      body = data |> Map.drop(["key", "seed_hash"]) |> Map.merge(%{"key" => key, "type" => type})
      {key, Dataset.new(key, type, title, body)}
    end
  end

  defp dataset_key!(key, type) do
    if is_binary(key) and byte_size(key) <= 64 and key =~ @dataset_key and key not in @reserved,
      do: key,
      else:
        invalid!("#{type} key #{inspect(key)} must be lowercase letters, digits and underscores")
  end

  defp events(entries) do
    entries
    |> list("timeline_event")
    |> Enum.map(fn %{"data" => data} ->
      key = dataset_key!(data["key"], "timeline_event")

      data
      |> Map.take(~w(date title text disruption date_check sources))
      |> Map.put("key", key)
    end)
    |> Enum.sort_by(&{date_sort(&1["date"]), &1["key"]})
  end

  defp date_sort(%{"year" => year} = date) when is_integer(year),
    do: {year, date["month"] || 0, date["day"] || 0}

  defp date_sort(_date), do: {0, 0, 0}

  defp shots(entries) do
    entries
    |> list("shot")
    |> Enum.map(fn %{"data" => data} ->
      data |> Map.take(~w(key position title note shot)) |> Map.put("key", slug!(data["key"]))
    end)
    |> Enum.sort_by(&{&1["position"] || 0, &1["key"]})
  end

  defp index(datasets, chapters) do
    listed =
      datasets
      |> Map.values()
      |> Enum.sort_by(& &1.key)
      |> Enum.map(fn d ->
        %{
          "key" => d.key,
          "type" => d.type,
          "title" => d.title,
          "url" => "/data/#{d.key}.json",
          "etag" => d.etag
        }
      end)

    chapter_refs =
      for c <- chapters do
        %{"id" => c.id, "datasets" => c.datasets, "events" => c.events, "shots" => c.shots}
      end

    Dataset.new("index", "index", "Datasets", %{"datasets" => listed, "chapters" => chapter_refs})
  end

  # -- helpers ----------------------------------------------------------------------

  defp keys_by_id(entries) do
    for {type, list} <- entries,
        is_list(list),
        %{"id" => id, "data" => %{"key" => key}} <- list,
        into: %{} do
      {id, {type, key}}
    end
  end

  defp list(entries, type) do
    case Map.get(entries, type, []) do
      list when is_list(list) -> Enum.filter(list, &match?(%{"data" => %{}}, &1))
      _ -> invalid!("entries of #{type} must be a list")
    end
  end

  defp list!(nil, _max, _label, _fun), do: []

  defp list!(list, max, _label, fun) when is_list(list) and length(list) <= max,
    do: Enum.map(list, fun)

  defp list!(_value, max, label, _fun),
    do: invalid!("#{label} must be a list of at most #{max} items")

  defp text!(value, max, label) do
    if is_binary(value) and String.trim(value) != "" and String.length(value) <= max,
      do: String.trim(value),
      else: invalid!("#{label} must be text of 1 to #{max} characters")
  end

  defp optional_text!(nil, _max, _label), do: nil
  defp optional_text!("", _max, _label), do: nil
  defp optional_text!(value, max, label), do: text!(value, max, label)

  defp invalid!(message), do: throw({:invalid, message})
end
