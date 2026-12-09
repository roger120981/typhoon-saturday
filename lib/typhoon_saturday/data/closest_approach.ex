defmodule TyphoonSaturday.Data.ClosestApproach do
  @moduledoc """
  Closest approach of a storm track to a point.

  Positions between best-track fixes are interpolated linearly in latitude
  and longitude, sampled every `step_s` seconds (one minute by default), and
  compared by great-circle distance. The result is an estimate: best-track
  positions are given to a tenth of a degree (about 11 km).
  """

  alias TyphoonSaturday.Data.Geo

  @type fix :: {DateTime.t(), number(), number()}

  @doc "The interpolated position of `track` nearest to `{lng, lat}`."
  @spec estimate([fix()], Geo.point(), pos_integer()) :: %{
          distance_km: float(),
          time: DateTime.t(),
          position: {float(), float()}
        }
  def estimate(track, point, step_s \\ 60) do
    track |> samples(point, step_s) |> Enum.min_by(& &1.distance_km)
  end

  @doc """
  The first and last sampled times at which the track is within
  `tolerance_km` of its closest approach: how flat the minimum is.
  """
  @spec window([fix()], Geo.point(), number(), pos_integer()) :: {DateTime.t(), DateTime.t()}
  def window(track, point, tolerance_km, step_s \\ 60) do
    samples = samples(track, point, step_s)
    limit = Enum.min_by(samples, & &1.distance_km).distance_km + tolerance_km
    times = for %{distance_km: d, time: t} <- samples, d <= limit, do: t
    {Enum.min(times, DateTime), Enum.max(times, DateTime)}
  end

  defp samples(track, point, step_s) do
    track
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.flat_map(fn [{t1, lng1, lat1}, {t2, lng2, lat2}] ->
      steps = div(DateTime.diff(t2, t1), step_s)

      for i <- 0..steps do
        f = i / steps
        {DateTime.add(t1, i * step_s), {lng1 + f * (lng2 - lng1), lat1 + f * (lat2 - lat1)}}
      end
    end)
    |> Enum.map(fn {time, position} ->
      %{distance_km: Geo.haversine_m(point, position) / 1000, time: time, position: position}
    end)
  end
end
