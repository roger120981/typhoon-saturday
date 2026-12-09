defmodule TyphoonSaturday.Data.Geo do
  @moduledoc """
  Small geodesy helpers: great-circle distance and a local metric frame.

  The local frame is a tangent-plane approximation around an origin: east and
  north offsets are the longitude and latitude differences times the WGS 84
  radii of curvature at the origin's latitude (prime vertical radius times the
  cosine of the latitude for east, meridional radius for north). Over the few
  kilometres of a circuit this is accurate to well under a metre, and it is
  exactly invertible.

  Axes follow a right-handed, Y-up 3D scene: `x` points east and `z` south,
  after an optional `rotation_deg` that turns the `x` axis counter-clockwise
  (seen from above) away from east.
  """

  @a 6_378_137.0
  @f 1 / 298.257223563
  @e2 @f * (2 - @f)
  @mean_radius 6_371_008.8

  defstruct [:origin, :rotation_deg, :m_per_deg_lng, :m_per_deg_lat]

  @type point :: {number(), number()}
  @type t :: %__MODULE__{}

  @doc "A local frame centred on `{lng, lat}`."
  @spec projection(point(), number()) :: t()
  def projection({_lng0, lat0} = origin, rotation_deg \\ 0) do
    phi = deg_to_rad(lat0)
    w = 1 - @e2 * :math.sin(phi) ** 2
    meridional = @a * (1 - @e2) / w ** 1.5
    prime_vertical = @a / :math.sqrt(w)

    %__MODULE__{
      origin: origin,
      rotation_deg: rotation_deg,
      m_per_deg_lat: deg_to_rad(meridional),
      m_per_deg_lng: deg_to_rad(prime_vertical * :math.cos(phi))
    }
  end

  @doc "`{lng, lat}` to local `{x, z}` metres."
  @spec to_local(t(), point()) :: {float(), float()}
  def to_local(%__MODULE__{origin: {lng0, lat0}} = p, {lng, lat}) do
    east = (lng - lng0) * p.m_per_deg_lng
    north = (lat - lat0) * p.m_per_deg_lat
    theta = deg_to_rad(p.rotation_deg)
    x = east * :math.cos(theta) + north * :math.sin(theta)
    y = north * :math.cos(theta) - east * :math.sin(theta)
    {x + 0.0, 0.0 - y}
  end

  @doc "Local `{x, z}` metres back to `{lng, lat}`; the inverse of `to_local/2`."
  @spec to_lnglat(t(), {number(), number()}) :: {float(), float()}
  def to_lnglat(%__MODULE__{origin: {lng0, lat0}} = p, {x, z}) do
    y = 0.0 - z
    theta = deg_to_rad(p.rotation_deg)
    east = x * :math.cos(theta) - y * :math.sin(theta)
    north = x * :math.sin(theta) + y * :math.cos(theta)
    {lng0 + east / p.m_per_deg_lng, lat0 + north / p.m_per_deg_lat}
  end

  @doc "Great-circle distance in metres on a sphere of the mean Earth radius."
  @spec haversine_m(point(), point()) :: float()
  def haversine_m({lng1, lat1}, {lng2, lat2}) do
    phi1 = deg_to_rad(lat1)
    phi2 = deg_to_rad(lat2)
    dphi = phi2 - phi1
    dlambda = deg_to_rad(lng2 - lng1)
    h = :math.sin(dphi / 2) ** 2 + :math.cos(phi1) * :math.cos(phi2) * :math.sin(dlambda / 2) ** 2
    2 * @mean_radius * :math.asin(min(1.0, :math.sqrt(h)))
  end

  @doc "Length of a polyline in a planar frame."
  @spec planar_length([{number(), number()}]) :: float()
  def planar_length(points) do
    points
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [a, b] -> distance(a, b) end)
    |> Enum.sum()
  end

  @doc """
  The point of a planar polyline closest to `p`, the index of its segment and
  its distance along the polyline from the first point.
  """
  @spec closest_on_polyline([{number(), number()}], {number(), number()}) ::
          {{float(), float()}, non_neg_integer(), float()}
  def closest_on_polyline(points, p) do
    points
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.with_index()
    |> Enum.map_reduce(0.0, fn {[a, b], i}, along ->
      {q, t} = project_on_segment(a, b, p)
      {{distance(q, p), q, i, along + t * distance(a, b)}, along + distance(a, b)}
    end)
    |> elem(0)
    |> Enum.min_by(&elem(&1, 0))
    |> then(fn {_d, q, i, along} -> {q, i, along} end)
  end

  defp project_on_segment({ax, ay} = a, {bx, by}, {px, py}) do
    dx = bx - ax
    dy = by - ay
    len2 = dx * dx + dy * dy

    t = if len2 == 0, do: 0.0, else: max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / len2))

    if t == 0.0, do: {to_float(a), 0.0}, else: {{ax + t * dx, ay + t * dy}, t}
  end

  defp to_float({x, y}), do: {x + 0.0, y + 0.0}

  defp distance({x1, y1}, {x2, y2}), do: :math.sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2)

  defp deg_to_rad(deg), do: deg * :math.pi() / 180
end
