// Geometry on the chart's sphere: great-circle steps, the storm's wind rings
// and partial lines. Pure; coordinates are [lng, lat] in degrees.

const EARTH_RADIUS_KM = 6371.0088;
const NAUTICAL_MILE_KM = 1.852;
const RAD = Math.PI / 180;

export function distanceKm([lng1, lat1], [lng2, lat2]) {
  const dLat = (lat2 - lat1) * RAD;
  const dLng = (lng2 - lng1) * RAD;
  const a =
    Math.sin(dLat / 2) ** 2 + Math.cos(lat1 * RAD) * Math.cos(lat2 * RAD) * Math.sin(dLng / 2) ** 2;
  return 2 * EARTH_RADIUS_KM * Math.asin(Math.min(1, Math.sqrt(a)));
}

// The point `distance` km from `start` along the great circle at `bearing`
// degrees clockwise from north.
export function destination([lng, lat], bearing, distance) {
  const angular = distance / EARTH_RADIUS_KM;
  const theta = bearing * RAD;
  const phi1 = lat * RAD;
  const lambda1 = lng * RAD;

  const phi2 = Math.asin(
    Math.sin(phi1) * Math.cos(angular) + Math.cos(phi1) * Math.sin(angular) * Math.cos(theta),
  );
  const lambda2 =
    lambda1 +
    Math.atan2(
      Math.sin(theta) * Math.sin(angular) * Math.cos(phi1),
      Math.cos(angular) - Math.sin(phi1) * Math.sin(phi2),
    );

  return [lambda2 / RAD, phi2 / RAD];
}

// A storm's wind radii as one closed, smooth ring.
//
// JTWC gives each threshold's radius per quadrant, [NE, SE, SW, NW], in
// nautical miles: the farthest extent of that wind within the quadrant. The
// ring passes through each radius at the middle of its quadrant (45°, 135°,
// 225°, 315°) and eases between them with a cosine, so it is smooth, has no
// corners at the quadrant lines and never strays outside the given radii.
// Returns `steps + 1` points, the last repeating the first, or null when the
// threshold has no radii.
export function windRing(center, radiiNm, steps = 96) {
  if (!Array.isArray(radiiNm) || radiiNm.length !== 4 || radiiNm.every((r) => !r)) return null;

  const ring = [];
  for (let i = 0; i < steps; i++) {
    const bearing = (i * 360) / steps;
    const shifted = (bearing - 45 + 360) % 360;
    const quadrant = Math.floor(shifted / 90);
    const t = (shifted - quadrant * 90) / 90;
    const from = radiiNm[quadrant] || 0;
    const to = radiiNm[(quadrant + 1) % 4] || 0;
    const radius = from + ((to - from) * (1 - Math.cos(Math.PI * t))) / 2;

    ring.push(destination(center, bearing, radius * NAUTICAL_MILE_KM));
  }
  ring.push(ring[0]);

  return ring;
}

// Lengths on a small patch of the sphere, good enough to share out a line's
// drawing: degrees of longitude shrink with the cosine of the latitude.
function segmentLength([lng1, lat1], [lng2, lat2]) {
  const scale = Math.cos(((lat1 + lat2) / 2) * RAD);
  return Math.hypot((lng2 - lng1) * scale, lat2 - lat1);
}

// The first `fraction` of a line, by length, ending on an interpolated point.
export function cutLine(coordinates, fraction) {
  if (coordinates.length < 2 || fraction >= 1) return coordinates.slice();
  if (fraction <= 0) return coordinates.slice(0, 1);

  const lengths = [];
  let total = 0;
  for (let i = 1; i < coordinates.length; i++) {
    const length = segmentLength(coordinates[i - 1], coordinates[i]);
    lengths.push(length);
    total += length;
  }

  let remaining = fraction * total;
  const cut = [coordinates[0]];
  for (let i = 1; i < coordinates.length; i++) {
    const length = lengths[i - 1];
    if (remaining >= length) {
      cut.push(coordinates[i]);
      remaining -= length;
    } else {
      const t = length === 0 ? 0 : remaining / length;
      const [lng1, lat1] = coordinates[i - 1];
      const [lng2, lat2] = coordinates[i];
      if (t > 0) cut.push([lng1 + (lng2 - lng1) * t, lat1 + (lat2 - lat1) * t]);
      break;
    }
  }

  return cut;
}

// A tick of `half` pixels either side of `at`, square to the line from `at`
// towards `toward` (screen points).
export function tickAcross([x, y], [tx, ty], half) {
  const length = Math.hypot(tx - x, ty - y) || 1;
  const [nx, ny] = [-(ty - y) / length, (tx - x) / length];
  return [
    [x - nx * half, y - ny * half],
    [x + nx * half, y + ny * half],
  ];
}
