defmodule TyphoonSaturday.Data.LapModel do
  @moduledoc """
  An illustrative reconstruction of one flying lap along a circuit
  centreline, as a lap-trace field value. It is not official telemetry: the
  only real figure it uses is the lap time it is scaled to.

  The model, step by step:

    1. The centreline is projected to local metres (`TyphoonSaturday.Data.Geo`,
       x east, z south, origin at the circuit centre, no rotation) and
       resampled every `@ds` metres.
    2. Heading is unwrapped and smoothed with a centred moving average over
       `2 * @smooth_m` metres (a crude stand-in for the racing line, which is
       smoother than the centreline); curvature is its derivative.
    3. A quasi-steady point mass: grip `mu * (g + k_aero * v^2)` (tyres plus
       downforce) limits lateral acceleration and braking; acceleration is the
       smaller of grip and power (`p_mass / v`), minus drag `k_drag * v^2`;
       speed is capped at `@v_top`. A forward pass applies acceleration, a
       backward pass braking, both started at the slowest corner so the lap
       closes on itself.
    4. `mu` is scaled by bisection until the integrated lap time equals the
       target to well under a millisecond.
    5. The lap is sampled at `@hz` Hz; throttle and brake come from the
       longitudinal force the profile needs, gear from fixed shift speeds,
       steer from curvature over a 3.6 m wheelbase.

  Row conventions (see the lap-trace field): `t` ms, `s` m from the
  start/finish line, `x`/`z` m, `yaw` rad about +y with 0 facing north (-z)
  and +pi/2 facing west (-x), `v` m/s, `thr`/`brk` 0..1, `steer` -1..1 with
  positive to the right, `gear` 1..8.
  """

  alias TyphoonSaturday.Data.Geo

  @ds 2.0
  @smooth_m 20.0
  @hz 10
  @g 9.81
  @mu 1.5
  @k_aero 3.5e-3
  @k_drag 1.2e-3
  @p_mass 900.0
  @v_top 88.0
  @wheelbase 3.6
  @max_wheel_angle 0.4
  @upshift_kmh [60, 100, 140, 175, 210, 245, 280]

  @doc "The model constants, for the manifest."
  def parameters do
    %{
      "resample_step_m" => @ds,
      "heading_smoothing_m" => 2 * @smooth_m,
      "g_ms2" => @g,
      "grip_coefficient_before_scaling" => @mu,
      "downforce_per_v2_per_mass_1_per_m" => @k_aero,
      "drag_per_v2_per_mass_1_per_m" => @k_drag,
      "power_per_mass_w_per_kg" => @p_mass,
      "top_speed_cap_ms" => @v_top,
      "wheelbase_m" => @wheelbase,
      "steer_full_scale_wheel_angle_rad" => @max_wheel_angle,
      "upshift_speeds_kmh" => @upshift_kmh
    }
  end

  @doc """
  Reconstructs a lap of `lap_time_s` seconds along the closed centreline
  `points` (`{lng, lat}`, first equal to last), in the local frame centred on
  `origin`. Returns the lap-trace value, the integrated lap time and the grip
  scale that produced it.
  """
  @spec reconstruct([Geo.point()], Geo.point(), float()) :: %{
          value: map(),
          lap_time_s: float(),
          grip_scale: float(),
          top_speed_ms: float(),
          min_speed_ms: float()
        }
  def reconstruct(points, origin, lap_time_s) do
    proj = Geo.projection(origin)
    path = resample(Enum.map(points, &Geo.to_local(proj, &1)))
    length = path.length
    heading = smoothed_heading(path)
    curvature = curvature(heading, path.ds)
    scale = calibrate(curvature, path.ds, lap_time_s)
    speeds = speed_profile(curvature, path.ds, @mu * scale)

    profile = %{
      path: path,
      heading: heading,
      curvature: List.to_tuple(curvature),
      speeds: speeds,
      mu: @mu * scale
    }

    %{
      value: %{
        "version" => 1,
        "hz" => @hz,
        "length_m" => Float.round(length, 2),
        "samples" => sample(profile, lap_time(speeds, path.ds))
      },
      lap_time_s: lap_time(speeds, path.ds),
      grip_scale: scale,
      top_speed_ms: Enum.max(speeds),
      min_speed_ms: Enum.min(speeds)
    }
  end

  @doc "Rounds a yaw to 4 decimals, keeping it inside (-pi, pi]."
  @spec round_yaw(float()) :: float()
  def round_yaw(yaw) do
    rounded = Float.round(wrap(yaw), 4)
    if rounded > :math.pi() or rounded <= -:math.pi(), do: 3.1415, else: rounded
  end

  # -- path ---------------------------------------------------------------------

  # Uniform resampling of the closed polyline: n segments of length ds,
  # node n equal to node 0 (not repeated).
  defp resample(local) do
    cumulative =
      local
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.scan(0.0, fn [a, b], acc -> acc + dist(a, b) end)

    length = List.last(cumulative)
    n = round(length / @ds)
    ds = length / n

    segments =
      Enum.zip([Enum.drop(local, -1), tl(local), [0.0 | Enum.drop(cumulative, -1)], cumulative])

    nodes =
      0..(n - 1)
      |> Enum.map(&(&1 * ds))
      |> interpolate_along(segments)

    %{
      nodes: List.to_tuple(nodes),
      segments: List.to_tuple(segments),
      n: n,
      ds: ds,
      length: length
    }
  end

  # The point at distance `d` along the original polyline, so that sampled
  # positions lie on the centreline rather than on chords between nodes.
  defp position_at(segments, d), do: position_at(segments, d, 0, tuple_size(segments) - 1)

  defp position_at(segments, d, low, high) when low >= high do
    {a, b, from, to} = elem(segments, low)
    lerp(a, b, if(to == from, do: 0.0, else: min(1.0, max(0.0, (d - from) / (to - from)))))
  end

  defp position_at(segments, d, low, high) do
    mid = div(low + high, 2)
    {_a, _b, _from, to} = elem(segments, mid)

    if d > to,
      do: position_at(segments, d, mid + 1, high),
      else: position_at(segments, d, low, mid)
  end

  defp interpolate_along(distances, segments), do: walk(distances, segments, [])

  defp walk([], _segments, acc), do: Enum.reverse(acc)

  defp walk([d | rest] = distances, [{a, b, from, to} | more] = segments, acc) do
    if d > to and more != [] do
      walk(distances, more, acc)
    else
      f = if to == from, do: 0.0, else: (d - from) / (to - from)
      walk(rest, segments, [lerp(a, b, f) | acc])
    end
  end

  # Heading in an x-east / y-north frame (counter-clockwise from east),
  # unwrapped, then a circular moving average.
  defp smoothed_heading(%{nodes: nodes, n: n, ds: ds}) do
    raw =
      for k <- 0..(n - 1) do
        {x1, z1} = elem(nodes, k)
        {x2, z2} = elem(nodes, rem(k + 1, n))
        :math.atan2(z1 - z2, x2 - x1)
      end

    unwrapped = unwrap(raw)
    turn = List.last(unwrapped) - hd(unwrapped) + wrap(hd(raw) - List.last(raw))
    window = round(@smooth_m / ds)
    values = List.to_tuple(unwrapped)

    at = fn k ->
      laps = Integer.floor_div(k, n)
      elem(values, Integer.mod(k, n)) + laps * turn
    end

    for k <- 0..(n - 1) do
      Enum.sum(for j <- -window..window, do: at.(k + j)) / (2 * window + 1)
    end
    |> List.to_tuple()
    |> then(&%{values: &1, turn: turn, n: n})
  end

  defp curvature(%{values: values, turn: turn, n: n}, ds) do
    for k <- 0..(n - 1) do
      next = if k == n - 1, do: elem(values, 0) + turn, else: elem(values, k + 1)
      previous = if k == 0, do: elem(values, n - 1) - turn, else: elem(values, k - 1)
      (next - previous) / (2 * ds)
    end
  end

  # -- speed profile ------------------------------------------------------------

  defp calibrate(curvature, ds, target) do
    time = &lap_time(speed_profile(curvature, ds, @mu * &1), ds)

    if time.(5.0) > target or time.(0.2) < target,
      do: raise(ArgumentError, "lap time #{target} s is out of the model's range")

    bisect(time, target, 0.2, 5.0, 60)
  end

  defp bisect(_time, _target, low, high, 0), do: (low + high) / 2

  defp bisect(time, target, low, high, steps) do
    mid = (low + high) / 2

    if time.(mid) > target,
      do: bisect(time, target, mid, high, steps - 1),
      else: bisect(time, target, low, mid, steps - 1)
  end

  defp speed_profile(curvature, ds, mu) do
    limits = Enum.map(curvature, &corner_speed(&1, mu))
    n = length(limits)
    start = limits |> Enum.with_index() |> Enum.min_by(&elem(&1, 0)) |> elem(1)
    rotated = Enum.drop(limits, start) ++ Enum.take(limits, start)

    forward =
      rotated
      |> tl()
      |> Enum.scan(hd(rotated), fn limit, v -> min(limit, step(v, accel(v, mu), ds)) end)
      |> then(&[hd(rotated) | &1])

    backward =
      rotated
      |> Enum.reverse()
      |> Enum.scan(hd(rotated), fn limit, v -> min(limit, step(v, brake(v, mu), ds)) end)
      |> Enum.reverse()
      |> then(&[hd(rotated) | Enum.drop(&1, 1)])

    speeds = Enum.zip_with(forward, backward, &min/2)
    Enum.drop(speeds, n - start) ++ Enum.take(speeds, n - start)
  end

  defp corner_speed(kappa, mu) do
    k = abs(kappa)
    if k <= mu * @k_aero, do: @v_top, else: min(@v_top, :math.sqrt(mu * @g / (k - mu * @k_aero)))
  end

  defp grip(v, mu), do: mu * (@g + @k_aero * v * v)
  defp tractive_max(v, mu), do: min(grip(v, mu), @p_mass / max(v, 1.0))
  defp drag(v), do: @k_drag * v * v
  defp accel(v, mu), do: tractive_max(v, mu) - drag(v)
  defp brake(v, mu), do: grip(v, mu) + drag(v)

  defp step(v, a, ds), do: :math.sqrt(max(0.0, v * v + 2 * a * ds))

  defp lap_time(speeds, ds) do
    speeds
    |> Enum.zip(tl(speeds) ++ [hd(speeds)])
    |> Enum.map(fn {v1, v2} -> 2 * ds / (v1 + v2) end)
    |> Enum.sum()
  end

  # -- sampling -----------------------------------------------------------------

  defp sample(profile, total) do
    %{path: path, speeds: speeds} = profile
    v = List.to_tuple(speeds ++ [hd(speeds)])

    times =
      speeds
      |> Enum.zip(tl(speeds) ++ [hd(speeds)])
      |> Enum.scan(0.0, fn {v1, v2}, acc -> acc + 2 * path.ds / (v1 + v2) end)

    starts = List.to_tuple([0.0 | times])
    last = trunc(total * @hz)

    for j <- 0..last do
      sample_at(profile, v, starts, j / @hz)
    end
    |> Kernel.++([sample_at(profile, v, starts, total)])
    |> Enum.map(&row(&1, profile, total))
  end

  # Position and speed at time t inside segment k, under its constant acceleration.
  defp sample_at(profile, v, starts, t) do
    k = segment_at(starts, t, 0, profile.path.n - 1)
    v1 = elem(v, k)
    v2 = elem(v, k + 1)
    a = (v2 * v2 - v1 * v1) / (2 * profile.path.ds)
    dt = t - elem(starts, k)
    along = min(profile.path.ds, max(0.0, v1 * dt + 0.5 * a * dt * dt))
    %{t: t, k: k, along: along, v: max(0.0, v1 + a * dt), a: a}
  end

  defp segment_at(starts, t, low, high) when low >= high,
    do: if(elem(starts, low) > t, do: max(low - 1, 0), else: low)

  defp segment_at(starts, t, low, high) do
    mid = div(low + high + 1, 2)

    if elem(starts, mid) <= t,
      do: segment_at(starts, t, mid, high),
      else: segment_at(starts, t, low, mid - 1)
  end

  defp row(%{t: t, k: k, along: along, v: v, a: a}, profile, total) do
    %{path: path, heading: heading, curvature: curvature, mu: mu} = profile
    s = if t == total, do: path.length, else: k * path.ds + along
    {x, z} = position_at(path.segments, s)
    phi = elem(heading.values, k)
    kappa = elem(curvature, k)
    force = a + drag(v)

    {thr, brk} =
      if force >= 0,
        do: {min(1.0, force / tractive_max(v, mu)), 0.0},
        else: {0.0, min(1.0, -force / grip(v, mu))}

    [
      round(t * 1000),
      min(Float.round(s, 2), Float.round(path.length, 2)),
      r(x, 2),
      r(z, 2),
      round_yaw(phi - :math.pi() / 2),
      r(v, 2),
      r(thr, 2),
      r(brk, 2),
      r(max(-1.0, min(1.0, -kappa * @wheelbase / @max_wheel_angle)), 3),
      gear(v)
    ]
  end

  defp gear(v), do: 1 + Enum.count(@upshift_kmh, &(v * 3.6 > &1))

  # -- helpers ------------------------------------------------------------------

  defp unwrap([first | rest]) do
    rest
    |> Enum.scan({first, first}, fn angle, {previous_raw, previous} ->
      {angle, previous + wrap(angle - previous_raw)}
    end)
    |> Enum.map(&elem(&1, 1))
    |> then(&[first | &1])
  end

  defp wrap(angle), do: :math.atan2(:math.sin(angle), :math.cos(angle))

  defp r(value, digits) do
    rounded = Float.round(value * 1.0, digits)
    if rounded == 0, do: 0.0, else: rounded
  end

  defp lerp({x1, z1}, {x2, z2}, f), do: {x1 + f * (x2 - x1), z1 + f * (z2 - z1)}
  defp dist({x1, z1}, {x2, z2}), do: :math.sqrt((x2 - x1) ** 2 + (z2 - z1) ** 2)
end
