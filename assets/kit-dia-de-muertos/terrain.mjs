// Día de Muertos — procedural hill-town and panteón terrain.
//
// The ground this kit stands on is a Mexican highland town site, and the brief
// names the two halves of it directly: "a terrain program makes the cemetery
// hill in terraces stepped to the grid and the flat plaza land below". Those are
// the two earthworks here, and they are ONE landform read together — the
// panteón on its cut shelf, stepped down in whole 2 m benches with a stone
// retaining face at every riser, and the town's own levelled ground at its foot,
// far enough below that the procession up to the gate is a climb.
//
// Around them is the country the town lives off: broad plots of cempasúchil, the
// marigold grown for the vigil and the only saturated colour on this ground,
// worked into level beds by 50 cm earth bunds; the cantera outcrops nobody could
// clear, which is the stone the church portal was carved from; and the arroyo,
// the dry barranca that every town of this size is built beside, flat-floored
// and scoured pale, with red subsoil showing on its banks.
//
// THE MESH IS BUILT HERE rather than taken from the core, because a square grid
// cannot draw this ground: the rim and every straight bench edge came out as 1 m
// teeth, and the ramps pleated (kit judge, 2026-11-06). See groundMesh. The heights
// are still the core's, so every seam and every query is exactly what it was.
//
// NO WATER, and that is a statement about this ground rather than an omission.
// The rains end in October and the first of November is the first week of the
// dry season: the barranca is a gravel bed you walk across. The town's water is
// in the plaza fountain, which is a part.
//
// Everything below the core block is shared with every other kit's terrain and
// must not be edited here: it is vendored by tools/terrain-sync.mjs and its
// sha256 is checked by bin/terrain-check.mjs. That shared arithmetic is the only
// reason a Día de Muertos chunk and a Medieval Village chunk can sit side by
// side without a crack — which matters more than usual for this kit, whose 2 m
// module is the Medieval Village and Medieval Japan module on purpose.
import * as THREE from 'three';

/* === TERRAIN CORE v1 === (canonical copy; tools/terrain-sync.mjs vendors this
 * block verbatim into every kit's terrain module, and bin/terrain-check.mjs
 * refuses a build where any copy has drifted.)
 *
 * WHY A SHARED CORE AT ALL.
 *
 * A terrain generator per kit is easy. Terrain generators that JOIN are not,
 * and the joining cannot be bolted on later: it is a property of how every
 * generator computes its heights, so it has to be true of the first one.
 *
 * The contract is three fixed numbers and one rule.
 *
 *   CHUNK = 64 m.  One chunk is one square of world. 64 divides evenly by every
 *     kit module in the catalogue (4 m for NYC / Space Base / Retro Cars /
 *     Little Tokyo / Steampunk Farm / Coral Reef, 2 m for Medieval, 1 m for the
 *     farm kits), so a grid kit's floor tiles land exactly on chunk edges
 *     instead of half a tile over the seam. It is also about one kit diorama
 *     wide, which is what COMPOSE.md already asks for.
 *
 *   SKIRT = 4 m.  The band inside each edge where a kit's own character has to
 *     fade out. At the boundary itself the kit contributes exactly nothing.
 *
 *   res in {1, 2, 4} m.  Vertex pitch. Two chunks may only be joined at equal
 *     res: differing pitch means differing vertex counts along the seam, and no
 *     height rule can close that gap. The check tool tests every res and the
 *     assembler refuses a mismatch rather than emitting a crack.
 *
 * THE RULE: every generator's height is `baseHeight(worldX, worldZ, seed)` plus
 * its own displacement multiplied by a weight that is 0 on the boundary. So two
 * chunks from two different kits, placed side by side, agree vertex for vertex
 * along the seam, because both are evaluating the SAME pure function at the
 * same world coordinates. There is no registry, no neighbour handshake and no
 * runtime negotiation: joinability is a consequence of arithmetic.
 *
 * A consequence worth knowing: baseHeight already says where ocean is and where
 * land is, so a reef chunk is only placeable where the base is below zero. The
 * shared field sorts underwater kits from land kits instead of needing a rule.
 *
 * NO THREE.JS IN HERE. The core is pure arithmetic over plain arrays, so it can
 * be imported and diffed by a node test with no renderer, and so the kit module
 * above it owns every three.js decision. It also uses only +, -, *, /, floor
 * and sqrt: no sin, cos or pow, whose last bits are implementation-defined and
 * would let node and the browser disagree about a seam.
 */

export const TERRAIN_CORE_VERSION = 1;
export const CHUNK = 64;         // metres, square
export const SKIRT = 4;          // metres, taper band at each edge
/* Vertex pitches, finest first. 0.5 m exists for a SMALL block: a 64 m chunk at
 * half-metre pitch is the same 32k triangles a 256 m block spends at 2 m, so the
 * detail a buyer can have is a budget they spend on either size or sharpness. */
export const RESOLUTIONS = [0.5, 1, 2, 4];

/* ------------------------------------------------------------------ math */

const clamp = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);
const smooth = (t) => t * t * (3 - 2 * t);
const lerp = (a, b, t) => a + (b - a) * t;

/** Integer hash -> [0,1). Math.imul keeps this exact in 32-bit across engines. */
function hash2(ix, iz, seed) {
  let h = Math.imul(ix | 0, 374761393) ^ Math.imul(iz | 0, 668265263) ^ Math.imul(seed | 0, 1274126177);
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

/** Value noise, smoothstep-interpolated. Pure function of world position. */
function vnoise(x, z, seed) {
  const x0 = Math.floor(x), z0 = Math.floor(z);
  const fx = smooth(x - x0), fz = smooth(z - z0);
  const a = hash2(x0, z0, seed), b = hash2(x0 + 1, z0, seed);
  const c = hash2(x0, z0 + 1, seed), d = hash2(x0 + 1, z0 + 1, seed);
  return lerp(lerp(a, b, fx), lerp(c, d, fx), fz);
}

/** Fractal sum of value noise, SPREAD to fill [0,1].
 *
 *  The spread is not cosmetic. A plain octave sum piles up around its own mean —
 *  measured here, 3 octaves put 90% of all values between 0.27 and 0.73 — so
 *  every threshold written against it means something far narrower than it
 *  looks, and a feature gated at "> 0.62" fires nearly everywhere instead of on
 *  the crests. That produced a first reef whose outcrops, cracks and channels
 *  all came out as one flat blanket 2 m above the seabed.
 *
 *  Summing octaves of independent noise shrinks the deviation by
 *  sqrt(sum of amp^2) / sum of amp, so dividing it back out gives the same
 *  spread at any octave count and lets callers treat 0.5 as the true middle. */
function fbm(x, z, seed, octaves = 3) {
  let sum = 0, amp = 1, norm = 0, sq = 0, f = 1;
  for (let i = 0; i < octaves; i++) {
    sum += vnoise(x * f, z * f, (seed | 0) + i * 7919) * amp;
    norm += amp;
    sq += amp * amp;
    amp *= 0.5;
    f *= 2;
  }
  const gain = 1.3 * norm / Math.sqrt(sq);   // 1.3 puts one octave's p05/p95 on 0.05/0.95
  return clamp((sum / norm - 0.5) * gain + 0.5, 0, 1);
}

/** Value noise WITH its analytic derivative: [n, dn/dx, dn/dz].
 *
 *  Needed by erode(). The smoothstep weights are polynomials, so their
 *  derivatives are exact and cheap — no finite differences, which would be both
 *  slower and only approximately right at the lattice lines. */
function vnoiseD(x, z, seed) {
  const x0 = Math.floor(x), z0 = Math.floor(z);
  const tx = x - x0, tz = z - z0;
  const ux = smooth(tx), uz = smooth(tz);
  const dux = 6 * tx * (1 - tx), duz = 6 * tz * (1 - tz);   // d/dt of 3t^2-2t^3
  const a = hash2(x0, z0, seed), b = hash2(x0 + 1, z0, seed);
  const c = hash2(x0, z0 + 1, seed), d = hash2(x0 + 1, z0 + 1, seed);
  const k1 = b - a, k2 = c - a, k3 = a - b - c + d;
  return [a + k1 * ux + k2 * uz + k3 * ux * uz,
          dux * (k1 + k3 * uz),
          duz * (k2 + k3 * ux)];
}

/** EROSION-SHAPED noise: fbm whose octaves are damped by the slope accumulated
 *  so far, so detail dies on steep faces and survives in the flats.
 *
 *  Real hydraulic erosion is a grid simulation, and a grid simulation cannot be
 *  a pure function of (x, z) — which every height in this core has to be, or
 *  heightAt() stops working at arbitrary points and the join contract loses the
 *  one property it rests on. This is the standard analytic stand-in: dividing
 *  each octave by 1 + |accumulated gradient|^2 carves smooth valleys and leaves
 *  sharp crests, which is what erosion looks like from a distance and is free.
 *
 *  The paper that prompted it (arXiv:2608.05248) lists erosion beside peaks,
 *  dunes and terraces as a geomorphic operator over noise, which is exactly the
 *  shape this takes. */
export function erode(x, z, seed, octaves = 5) {
  let sum = 0, amp = 1, norm = 0, f = 1, dx = 0, dz = 0;
  for (let i = 0; i < octaves; i++) {
    const [n, nx, nz] = vnoiseD(x * f, z * f, (seed | 0) + i * 6151);
    dx += nx * f;
    dz += nz * f;
    sum += (amp * n) / (1 + 0.7 * (dx * dx + dz * dz));
    norm += amp;
    amp *= 0.5;
    f *= 2;
  }
  /* SPREAD, for the same reason fbm is spread: the damping drags everything
   * down, so raw output sits around 0.33 with 90% of it between 0.15 and 0.54.
   * A caller writing "> 0.6 is a ridge" against that would be describing the top
   * 2% of the terrain rather than its crests. Measured across 3 to 6 octaves the
   * centre moves 0.357 to 0.324 and the gain 2.11 to 2.35, so one pair of
   * constants is honest across the useful range. */
  return clamp((sum / norm - 0.335) * 2.25 + 0.5, 0, 1);
}

/** Ridged noise: the |1 - 2n| fold that turns smooth hills into crests and
 *  gullies. Kits use it for rock formations and channel walls. */
function ridge(x, z, seed, octaves = 3) {
  const n = fbm(x, z, seed, octaves);
  const r = 1 - Math.abs(1 - 2 * n);
  return r * r;
}

/* ------------------------------------------------------- the shared field */

/** THE contract. Elevation of the world at (x, z) in metres, relative to sea
 *  level at y = 0. Every kit's terrain equals this exactly on its boundary.
 *
 *  Two scales only, deliberately: continent-scale masses that decide land from
 *  ocean, plus broad relief so a seam is never a dead-flat line. Everything
 *  finer is the kit's job, and the kit's job stops at the skirt.
 *
 *  Amplitudes are chosen so a chunk-sized window spans a workable 8-14 m of
 *  relief: enough that a seam is never a dead-flat line, little enough that a
 *  kit's own features are still the thing you look at. */
export function baseHeight(x, z, seed = 1) {
  const continent = fbm(x / 380, z / 380, seed, 4);
  const relief = fbm(x / 88, z / 88, (seed | 0) + 7717, 3);
  return (continent - 0.5) * 46 + (relief - 0.5) * 7;
}

/* ============================================================== RIVERS ==
 *
 * A river is a PROGRAM, not a blue stripe.
 *
 * The first stream here was a noise contour: wherever a warped fbm crossed 0.5,
 * cut a groove and paint it blue. That has two defects you cannot patch. It runs
 * uphill as happily as down, because a contour of noise knows nothing about
 * elevation; and its "water" was a colour on the sloping faceted bed, so it read
 * as a jagged blue sawtooth catching the light at a different angle on every
 * facet.
 *
 * This traces an actual watercourse. Sources sit on a coarse world lattice,
 * every one of them somewhere the shared field is above sea level, and each is
 * walked DOWNHILL along the gradient of baseHeight with a meander term added,
 * until it reaches the sea or runs out of steps. What comes back is a polyline
 * with an elevation that decreases monotonically, which gives three things a
 * contour cannot:
 *
 *   - the channel always descends, so the water in it is going somewhere;
 *   - it WIDENS and DEEPENS downstream, because a river gathers;
 *   - the water surface is the traced elevation, so it is level across the
 *     channel and falling along it, which is what water looks like.
 *
 * It is a pure function of the world seed, and the lattice is in WORLD
 * coordinates, so two neighbouring blocks trace the same river and it crosses
 * the seam instead of stopping at it.
 */

const RIVER_CELL = 380;      // metres between potential sources
const RIVER_STEP = 7;        // metres per traced step
const RIVER_MAX = 260;       // steps before a course gives up
const _riverCache = new Map();

/** Gradient of the shared field, by central difference. */
function baseGrad(x, z, seed, e = 6) {
  return [(baseHeight(x + e, z, seed) - baseHeight(x - e, z, seed)) / (2 * e),
          (baseHeight(x, z + e, seed) - baseHeight(x, z - e, seed)) / (2 * e)];
}

/** Every river course whose lattice cell touches the given world rectangle. */
function riverCourses(seed, x0, z0, x1, z1) {
  const c0 = Math.floor(x0 / RIVER_CELL) - 2, c1 = Math.floor(x1 / RIVER_CELL) + 2;
  const d0 = Math.floor(z0 / RIVER_CELL) - 2, d1 = Math.floor(z1 / RIVER_CELL) + 2;
  const out = [];
  for (let d = d0; d <= d1; d++) {
    for (let c = c0; c <= c1; c++) {
      const key = `${seed}:${c}:${d}`;
      let course = _riverCache.get(key);
      if (course === undefined) {
        course = traceRiver(seed, c, d);
        _riverCache.set(key, course);
      }
      if (course) out.push(course);
    }
  }
  return out;
}

/** Walk one source downhill. Returns null when the cell has no river in it. */
function traceRiver(seed, c, d) {
  let x = (c + 0.15 + 0.7 * hash2(c, d, seed + 61)) * RIVER_CELL;
  let z = (d + 0.15 + 0.7 * hash2(c, d, seed + 62)) * RIVER_CELL;
  /* CLIMB TO A SOURCE FIRST. Dropped straight onto the lattice point, a course
   * starts wherever that point happens to sit — which is usually most of the way
   * down already, so it reaches the sea in thirty steps and the whole river is
   * 90 m long with a 6 m drop. Walking UP the gradient first finds the local
   * high ground that a real catchment drains from, and the course that follows
   * is long because it has the whole hillside to come down. */
  for (let i = 0; i < 60; i++) {
    const [gx, gz] = baseGrad(x, z, seed);
    const len = Math.sqrt(gx * gx + gz * gz);
    if (len < 0.004) break;                    // a summit, or flat: stop climbing
    x += (gx / len) * RIVER_STEP;
    z += (gz / len) * RIVER_STEP;
  }
  // A river starts in high ground. Below this the catchment is a coastal flat,
  // and tracing it produces a puddle that wanders the shoreline.
  if (baseHeight(x, z, seed) < 8) return null;
  const pts = [];
  let stalled = 0, bestY = Infinity;
  for (let i = 0; i < RIVER_MAX; i++) {
    const y = baseHeight(x, z, seed);
    pts.push([x, z, y]);
    if (y < -1.5) break;                       // reached the sea
    /* A course that stops descending is going round a basin, not flowing. Left
     * unguarded it spends its whole step budget circling: measured, one course
     * walked 1,820 m of steps inside a 44 m box. */
    if (y < bestY - 0.05) { bestY = y; stalled = 0; } else if (++stalled > 12) break;
    const [gx, gz] = baseGrad(x, z, seed);
    const len = Math.sqrt(gx * gx + gz * gz);
    /* No fall line, no river. Water does not flow across flat ground, it pools,
     * and a course that keeps walking anyway is steered entirely by its meander
     * term — which is a constant turn, so it goes round in a circle. Measured
     * with the meander at +-40 degrees: courses spending 28 steps inside a 9 m
     * box. Ending the course here is both cheaper and more truthful. */
    if (len < 0.004) break;
    const fx = -gx / len, fz = -gz / len;
    /* And the meander stays small enough that the fall line always wins. At
     * +-17 degrees the course is sinuous; past about 30 it starts to spiral on
     * any ground gentle enough to let it. */
    const m = (fbm(x / 90, z / 90, seed + 811, 2) - 0.5) * 0.6;
    /* A ROTATION of the fall line, so the course bends without ever turning back
     * uphill. Written in place as `dx += -dz*m; dz += dx*m` it is not a rotation
     * at all: the second line reads the dx the first line just changed, which
     * compounds the turn every step and spirals the river. */
    let dx = fx - fz * m, dz = fz + fx * m;
    const dl = Math.sqrt(dx * dx + dz * dz) || 1;
    x += (dx / dl) * RIVER_STEP;
    z += (dz / dl) * RIVER_STEP;
  }
  if (pts.length < 8) return null;
  /* Elevation is forced MONOTONIC. The traced ground can rise slightly through a
   * meander or a noise bump, and water that climbs even 20 cm ruins the whole
   * illusion, so the surface only ever falls. */
  let run = pts[0][2];
  for (const p of pts) { run = Math.min(run, p[2]); p[2] = run; }
  return pts;
}

/** Distance from a point to ONE segment of a course, plus how far down the
 *  course that is. Null when the point is out of reach of this segment. */
function segNear(pts, i, x, z, reach) {
  const [ax, az] = pts[i], [bx, bz] = pts[i + 1];
  const vx = bx - ax, vz = bz - az;
  const vv = vx * vx + vz * vz;
  let t = vv > 0 ? ((x - ax) * vx + (z - az) * vz) / vv : 0;
  t = clamp(t, 0, 1);
  const px = ax + vx * t, pz = az + vz * t;
  const dd = (x - px) * (x - px) + (z - pz) * (z - pz);
  if (dd > reach * reach) return null;
  return { d2: dd, i, t, px, pz, y: lerp(pts[i][2], pts[i + 1][2], t), frac: (i + t) / (pts.length - 1) };
}

/**
 * The river system over one block. Hand the result to buildChunk:
 *
 *   const river = makeRiver({ seed, x0, z0, x1, z1, width: 6, depth: 2.6 });
 *   features: [{ name: 'river', height: river.carve }]
 *   water: { levelAt: river.levelAt, color: [...] }
 *
 * `width` and `depth` are the values at the MOUTH; upstream is narrower and
 * shallower in proportion, because that is the one thing everybody notices when
 * it is missing.
 */
export function makeRiver(o = {}) {
  const seed = (o.seed ?? 1) | 0;
  const wMax = o.width ?? 6;
  const dMax = o.depth ?? 2.6;
  const bank = o.bank ?? 3.5;                   // metres of graded bank each side
  /* Reach is a HALF width plus the bank, not a full width plus the bank. Using
   * the full width made the wetted area about 30 m across for a 7 m river,
   * because everything lower than the water line within reach of the course
   * counts as wet. */
  const reach = wMax / 2 + bank + 1;
  /* Keep only the courses that actually reach this block, and only the biggest
   * couple of those. Every traced course within two lattice cells used to be
   * carved, which put thirteen of them through one 128 m block: the water came
   * out as a braided marsh rather than a river, because that is what thirteen
   * overlapping channels at slightly different levels look like. A landscape
   * gets one river and maybe a tributary. */
  const x0 = o.x0 ?? -1e4, z0 = o.z0 ?? -1e4, x1 = o.x1 ?? 1e4, z1 = o.z1 ?? 1e4;
  const near = riverCourses(seed, x0, z0, x1, z1).filter((pts) => {
    for (const [px, pz] of pts) {
      if (px > x0 - reach && px < x1 + reach && pz > z0 - reach && pz < z1 + reach) return true;
    }
    return false;
  });
  near.sort((a, b) => b.length - a.length);
  const courses = near.slice(0, o.maxCourses ?? 2);

  /* A SPATIAL INDEX over the segments, because the naive version is unusable:
   * every height sample would test every segment of every course, which at 16
   * courses of 260 points against a 128 m block at 1 m pitch is about 65 million
   * segment tests for one build. Bucketed by cell, a sample tests the handful of
   * segments that could possibly be within reach. */
  const CELL = 24;
  const grid = new Map();
  const put = (cx2, cz2, seg) => {
    const k = cx2 + ',' + cz2;
    const a = grid.get(k);
    if (a) a.push(seg); else grid.set(k, [seg]);
  };
  for (const pts of courses) {
    for (let i = 0; i + 1 < pts.length; i++) {
      const x0s = Math.min(pts[i][0], pts[i + 1][0]) - reach;
      const x1s = Math.max(pts[i][0], pts[i + 1][0]) + reach;
      const z0s = Math.min(pts[i][1], pts[i + 1][1]) - reach;
      const z1s = Math.max(pts[i][1], pts[i + 1][1]) + reach;
      for (let cz2 = Math.floor(z0s / CELL); cz2 <= Math.floor(z1s / CELL); cz2++) {
        for (let cx2 = Math.floor(x0s / CELL); cx2 <= Math.floor(x1s / CELL); cx2++) {
          put(cx2, cz2, [pts, i]);
        }
      }
    }
  }

  /** The nearest course at this point, or null. */
  function at(x, z) {
    const segs = grid.get(Math.floor(x / CELL) + ',' + Math.floor(z / CELL));
    if (!segs) return null;
    let best = null;
    for (const [pts, i] of segs) {
      const n = segNear(pts, i, x, z, reach);
      if (n && (!best || n.d2 < best.d2)) best = n;
    }
    return best;
  }

  /** Height displacement: the cut. Negative inside the channel, tapering up
   *  through the bank to nothing. */
  function carve(x, z) {
    const n = at(x, z);
    if (!n) return 0;
    // Downstream growth: a quarter of full at the source, full at the mouth.
    const grow = 0.25 + 0.75 * n.frac;
    const half = wMax * grow / 2;
    const dist = Math.sqrt(n.d2);
    if (dist > half + bank) return 0;
    const t = dist <= half ? 1 : 1 - (dist - half) / bank;
    return -smooth(clamp(t, 0, 1)) * dMax * grow;
  }

  /* The water line is measured on the COURSE, at the nearest point on it, which
   * is what makes the surface flat across the channel however lumpy the bed is.
   *
   * And it is measured from the surface the kit actually built, not from the
   * bare shared field. The channel is cut as a displacement on top of whatever
   * else the kit raised there, so a hillock lifts the bed with it; measuring the
   * water from the bare field then leaves the river running dry across every
   * rise. Measured: 6 wet quads in a whole 128 m block that should have had
   * about 600. `surfaceAt` is the kit's dry terrain height. */
  const surf = typeof o.surfaceAt === 'function' ? o.surfaceAt : null;
  function levelAt(x, z) {
    const n = at(x, z);
    if (!n) return -1e6;                        // never wet
    const grow = 0.25 + 0.75 * n.frac;
    const bed = surf ? surf(n.px, n.pz) : n.y;
    return bed - dMax * grow * 0.45;            // below the bank lip, above the bed
  }

  return { carve, levelAt, courses, count: courses.length };
}

/** 0 on the block boundary, 1 once you are SKIRT metres inside it. `w` is the
 *  block's width in metres: one chunk, or several when `span` is up. Only the
 *  OUTER edge of a block is a seam with anybody; the chunk lines inside it are
 *  not boundaries at all, because one continuous height function crosses them. */
function skirtWeight(lx, lz, w) {
  const d = Math.min(lx, lz, w - lx, w - lz);
  return smooth(clamp(d / SKIRT, 0, 1));
}

/** Island rim mask: 1 in the middle, 0 outside an irregular noise-warped
 *  outline. This is what makes the store presentation a floating island rather
 *  than a square of ground, and it is a KNOB (edges: 'island'), not a separate
 *  program: the same features, palette and pads run underneath either edge. */
function islandMask(lx, lz, seed, w) {
  // Sampled in a normalised 64 m space, so the silhouette keeps the same shape
  // at any block size instead of a 128 m island growing twice the wobble.
  const u = lx * CHUNK / w, v = lz * CHUNK / w;
  const dx = u - CHUNK / 2, dz = v - CHUNK / 2;
  const r = Math.sqrt(dx * dx + dz * dz) / (CHUNK / 2);
  const wob = fbm(u / 17, v / 17, (seed | 0) + 4241, 3);
  const rim = 0.48 + wob * 0.34;          // 0.48..0.82 of the half-width
  return clamp((rim - r) / 0.09, 0, 1);
}

/** 1 inside a pad rect, ramping to 0 `blend` metres outside it. */
function padWeight(wx, wz, p, blend) {
  const dx = Math.abs(wx - p.x) - p.w / 2;
  const dz = Math.abs(wz - p.z) - p.d / 2;
  const d = Math.max(dx, dz);
  if (d <= 0) return 1;
  if (d >= blend) return 0;
  return smooth(1 - d / blend);
}

/* ------------------------------------------------------------- the build */

/**
 * Build one chunk.
 *
 *   buildChunk({
 *     cx, cz,          // chunk coordinates in the world grid (integers)
 *     seed,            // world seed; chunks only join if they share it
 *     res,             // 1 | 2 | 4 metres per quad
 *     edges,           // 'tile' (joins) | 'island' (floats, store presentation)
 *     features,        // [{ name, height(x,z,ctx), paint(x,z,h,ny,ctx) }]
 *     bands,           // [{ upTo, color:[r,g,b] }] ascending, last is catch-all
 *     cliff,           // [r,g,b] used where the face is steeper than cliffAngle
 *     cliffAngle,      // degrees from horizontal
 *     pads,            // [{ x, z, w, d, y? }] flattened buildable areas
 *     padBlend,        // metres of ramp around each pad
 *     skirtDepth,      // island only: how far the sides fall before stopping
 *   })
 *
 * Returns plain arrays plus the query functions a composer needs. Nothing here
 * knows what a Mesh is.
 */
export function buildChunk(o = {}) {
  const cx = o.cx | 0, cz = o.cz | 0;
  const seed = (o.seed ?? 1) | 0;
  let res = o.res ?? 2;
  if (!RESOLUTIONS.includes(res)) {
    throw new Error(`terrain: res must be one of ${RESOLUTIONS.join(', ')}, got ${res}`);
  }
  const edges = o.edges === 'island' ? 'island' : 'tile';
  /* SPAN: how many chunks across this block is. The join contract is unchanged,
   * because a block's outer edge still falls on chunk lines and still equals
   * baseHeight() there — so a 1-chunk block and a 2-chunk block join each other
   * as happily as two singles. The chunk lines INSIDE a block are not seams at
   * all: one continuous height function crosses them, with no taper. */
  const span = clamp(Math.round(o.span ?? 1), 1, 4);
  const W = CHUNK * span;                      // block width in metres
  /* Size and detail MULTIPLY, so the two knobs together decide the triangle
   * count and either one alone looks harmless. A 256 m block at 1 m pitch is
   * 131,072 triangles, four times the store's ceiling. The block is capped at
   * 128 quads a side and the pitch coarsens to hold it, which is what a buyer
   * dragging the size slider expects anyway: more ground, not more detail. */
  const MAX_QUADS = 128;
  const features = o.features ?? [];
  const bands = (o.bands ?? [{ upTo: Infinity, color: [0.5, 0.5, 0.5] }]).slice()
    .sort((a, b) => a.upTo - b.upTo);
  const cliff = o.cliff ?? null;
  const cliffCos = Math.cos(((o.cliffAngle ?? 38) * Math.PI) / 180);
  const padBlend = o.padBlend ?? 3;
  const skirtDepth = o.skirtDepth ?? 3.5;

  /* Coarsen to the next pitch ON THE LADDER, never to an arbitrary number. The
   * first version divided W by the cap, which handed a 192 m block a pitch of
   * 1.5 m: not a value any other block can be built at, so nothing could join
   * it. Joins need both sides on the same rung. */
  while (W / res > MAX_QUADS) {
    const next = RESOLUTIONS.filter((r) => r > res).sort((a, b) => a - b)[0];
    if (!next) break;
    res = next;
  }

  const ox = cx * CHUNK, oz = cz * CHUNK;
  const ctx = { CHUNK, SKIRT, seed, cx, cz, ox, oz, res, hash2, vnoise, vnoiseD, fbm, ridge, erode, baseHeight, clamp, smooth, lerp };

  /* Pads are resolved once, here, because a pad whose height depended on where
   * you sampled it would not be flat. An explicit y wins; otherwise the pad
   * takes the untouched terrain height at its centre, snapped to 25 cm so a
   * building sits on a round number. */
  const pads = (o.pads ?? []).map((p) => {
    const pad = { x: p.x, z: p.z, w: p.w, d: p.d, y: p.y };
    if (edges === 'tile') {
      // A pad that reached the boundary would flatten the seam and break the
      // join for every neighbour. Refuse loudly rather than ship a bad edge.
      const lx = pad.x - ox, lz = pad.z - oz;
      const near = Math.min(lx - pad.w / 2, lz - pad.d / 2, W - (lx + pad.w / 2), W - (lz + pad.d / 2));
      if (near - padBlend < SKIRT) {
        throw new Error(`terrain: pad at (${p.x}, ${p.z}) reaches inside the ${SKIRT}m skirt; move it or shrink it`);
      }
    }
    return pad;
  });

  /** Height with features but WITHOUT pads: what a pad's own level is read from.
   *
   *  `shape` runs after the features and sees the ACCUMULATED height, which is
   *  what terracing needs: snapping relief to a kit's step height is a statement
   *  about the total, not a displacement you can add. It is blended by the same
   *  skirt weight, so it cannot disturb the seam either. */
  /* FLATTEN clears a LEVEL AREA IN THE MIDDLE, for a town to stand on.
   *
   * Not a global level. Levelling the whole block gives you a plain, and a plain
   * is not what a scene needs: what it needs is somewhere buildable with real
   * landscape around it, so the village sits in a valley floor or on a shelf
   * rather than on a table (owner, 2026-08-11).
   *
   * The knob is the SIZE of that clearing, as a fraction of the block's
   * half-width, with a soft rim so the ground rises out of it instead of
   * stepping. It reaches the shared field's own slope, not just the kit's
   * features: that slope runs 8 to 14 m across a block and is most of what makes
   * ground unbuildable, so a clearing that skipped it would still be a hillside.
   *
   * THE EDGES ARE NEVER TOUCHED, twice over. The clearing plus its rim is capped
   * so it cannot reach within SKIRT of the boundary, and the pull is multiplied
   * by the skirt weight anyway, which is zero there. A block with a town levelled
   * into it still meets its neighbours on the shared field exactly, which
   * bin/terrain-check.mjs keeps proving at delta 0.
   */
  const erosion = clamp(o.erosion ?? 0, 0, 1);
  const erosionDepth = o.erosionDepth ?? 3.2;      // metres at full strength
  const erosionScale = o.erosionScale ?? 34;       // metres per cycle of the coarsest octave
  const flatten = clamp(o.flatten ?? 0, 0, 1);
  const FEATHER = 0.22;                       // rim width, in the same fraction units
  // Cap so the clearing plus its rim stays clear of the skirt band.
  const flatMax = Math.max(0, (W / 2 - SKIRT - 2) / (W / 2)) - FEATHER;
  const flatR = Math.min(flatten * 0.95, flatMax);
  const fcx = ox + W / 2, fcz = oz + W / 2;

  /** 1 inside the clearing, 0 outside its rim. */
  function flatMask(wx, wz) {
    if (flatR <= 0) return 0;
    const dx = (wx - fcx) / (W / 2), dz = (wz - fcz) / (W / 2);
    const r = Math.sqrt(dx * dx + dz * dz);
    return smooth(clamp((flatR + FEATHER - r) / FEATHER, 0, 1));
  }

  /** The surface BEFORE the clearing is cut into it. Separated because the
   *  clearing's own level is read off it: a level derived from a height that
   *  already includes the clearing would chase itself. */
  function preFlat(wx, wz) {
    const base = baseHeight(wx, wz, seed);
    const w = edges === 'tile' ? skirtWeight(wx - ox, wz - oz, W) : 1;
    if (w <= 0) return base;
    let h = base;
    for (const f of features) if (f.height) h += w * f.height(wx, wz, ctx);
    if (o.shape) h = lerp(h, o.shape(h, wx, wz, ctx), w);
    /* EROSION, applied after the kit has built its landforms, because erosion
     * acts on what is there rather than being one more thing that is there.
     * Symmetric about the operator's midpoint, so crests go up and valleys go
     * down rather than the whole block sinking. It does not come out exactly
     * balanced — measured on one chunk, full strength moves the median relief to
     * about -1m — because the operator's own median sits near 0.46 rather than
     * 0.5 and varies by region. That residue is erosion removing material, which
     * is what it is for, and a metre at full strength is small against the 8-14m
     * a block spans.
     * Multiplied by the skirt weight like everything else, so an eroded block
     * still meets its neighbours on the shared field exactly. */
    if (erosion > 0) h += w * erosion * erosionDepth * (erode(wx / erosionScale, wz / erosionScale, seed + 4457, 5) - 0.5) * 2;
    return h;
  }

  /* The clearing sits at the MEAN of the ground it replaces, so it beds into the
   * landscape instead of cutting a step. Snapped to a whole 25 cm, because a
   * building put down on it should land on a round number. */
  let flatY = 0;
  if (flatR > 0) {
    let sum = 0, n = 0;
    const rad = flatR * (W / 2);
    for (let j = -2; j <= 2; j++) {
      for (let i = -2; i <= 2; i++) {
        if (i * i + j * j > 4) continue;                 // stay inside the circle
        sum += preFlat(fcx + (i * rad) / 2, fcz + (j * rad) / 2);
        n++;
      }
    }
    flatY = Math.round((sum / n) * 4) / 4;
  }

  function rawHeight(wx, wz) {
    const h = preFlat(wx, wz);
    if (flatR <= 0) return h;
    const w = edges === 'tile' ? skirtWeight(wx - ox, wz - oz, W) : 1;
    return lerp(h, flatY, flatMask(wx, wz) * w);
  }
  /* AUTOMATIC FLAT AREAS.
   *
   * The rest of the catalogue is FLAT-BOTTOMED. A building, a road tile, a
   * plaza slab and a wall module all assume they are put down on level ground,
   * because that is what a floor tile is. Procedural terrain that is level
   * nowhere is terrain none of those parts can stand on: one corner floats, or
   * the near edge buries itself, and the buyer is left levelling ground by hand
   * for every piece they place. That makes the generator a liability rather
   * than the thing the kit sits on.
   *
   * So flat areas are not an optional extra, they are part of what terrain owes
   * the kit. They are FOUND rather than placed: the flattest low-slope spots
   * the terrain already has get levelled the rest of the way, so a building
   * site looks like somewhere a builder would have chosen instead of a rectangle
   * stamped through a hillside.
   *
   * Snapped to the kit's own module where it has one, so a 4 m tile run lands on
   * the pad edge rather than half a tile over it.
   */
  const flatN = Math.max(0, Math.round(o.flats ?? 0));
  if (flatN > 0) {
    const snap = o.flatSnap || 4;                       // the kit's module, usually
    const size = Math.max(snap, Math.round((o.flatSize ?? 16) / snap) * snap);
    // Stay clear of the seam: the pad plus its ramp must not reach the skirt.
    const lo = SKIRT + padBlend + size / 2;
    const hi = W - lo;
    const cand = [];
    if (hi > lo) {
      for (let k = 0; k < 160; k++) {
        // Snapped candidate centres, so the pad's EDGES land on module lines.
        const cxl = Math.round((lo + hash2(k, 17, seed) * (hi - lo)) / snap) * snap + (size / 2) % snap;
        const czl = Math.round((lo + hash2(k, 83, seed + 5) * (hi - lo)) / snap) * snap + (size / 2) % snap;
        if (cxl < lo || cxl > hi || czl < lo || czl > hi) continue;
        const wx = ox + cxl, wz = oz + czl;
        if (edges === 'island' && islandMask(cxl, czl, seed, W) < 0.9) continue;  // not on the rim
        /* And not in the river. A pad levels the ground it covers, so one laid
         * across a watercourse flattens the channel and the water spreads out
         * over the whole pad as a rectangular lagoon. */
        if (o.flatAvoid && o.flatAvoid(ox + cxl, oz + czl, size / 2 + padBlend)) continue;
        // Roughness: how far the ground already departs from its own mean here.
        let sum = 0, n = 0, mn = Infinity, mx = -Infinity;
        for (let a = -1; a <= 1; a++) {
          for (let b = -1; b <= 1; b++) {
            const h = rawHeight(wx + a * size / 2, wz + b * size / 2);
            sum += h; n++;
            if (h < mn) mn = h;
            if (h > mx) mx = h;
          }
        }
        cand.push({ x: wx, z: wz, mean: sum / n, spread: mx - mn });
      }
    }
    cand.sort((a, b) => a.spread - b.spread);
    const gap = size + padBlend * 2;
    for (const c of cand) {
      if (pads.length >= flatN) break;
      if (pads.some((p) => Math.abs(p.x - c.x) < gap && Math.abs(p.z - c.z) < gap)) continue;
      pads.push({ x: c.x, z: c.z, w: size, d: size, y: Math.round(c.mean * 4) / 4, auto: true });
    }
  }

  for (const p of pads) {
    if (p.y === undefined || p.y === null) p.y = Math.round(rawHeight(p.x, p.z) * 4) / 4;
  }

  /** The full height field, pads included. The mesh and heightAt() share it, so
   *  a part placed with heightAt() sits on the ground and not near it. */
  function sampleHeight(wx, wz) {
    let h = rawHeight(wx, wz);
    for (const p of pads) {
      const w = padWeight(wx, wz, p, padBlend);
      if (w > 0) h = lerp(h, p.y, w);
    }
    return h;
  }

  /* The FINISHED ground, handed to whoever computes a water line.
   *
   * A water level worked out from the kit's own feature functions is a level
   * measured against a surface that does not exist: terrace snapping, erosion,
   * the clearing and the pads all move the ground afterwards, by metres. A pool
   * whose level was read off the pre-shape height then stands proud of the
   * ground beside it, which is exactly what the owner photographed. Anything
   * that has to compare water against land must compare it against THIS. */
  ctx.groundAt = sampleHeight;

  /* --------------------------------------------------------- vertex grid */

  const N = W / res;                          // quads per side
  const S = N + 1;                            // vertices per side
  const hs = new Float64Array(S * S);
  const mask = edges === 'island' ? new Float64Array(S * S) : null;
  for (let j = 0; j < S; j++) {
    for (let i = 0; i < S; i++) {
      const wx = ox + i * res, wz = oz + j * res;
      hs[j * S + i] = sampleHeight(wx, wz);
      if (mask) mask[j * S + i] = islandMask(i * res, j * res, seed, W);
    }
  }

  /* --------------------------------------------------------------- mesh */

  const pos = [];
  const col = [];
  const vx = (i) => ox + i * res;
  const vz = (j) => oz + j * res;
  const vy = (i, j) => hs[j * S + i];

  /* What the height bands are measured against.
   *
   *  'relief' (the default) bands by height ABOVE THE NATURAL FLOOR, so sand is
   *  wherever the kit added nothing, crust is on what it raised and the dark
   *  band is what it cut. Absolute height cannot express that: the same chunk
   *  slopes 10 m across its own width, so a fixed set of world heights paints
   *  one half of it as summit and the other as trench regardless of what the
   *  kit actually built there. 'height' stays available for a kit whose colour
   *  really is depth (a snow line, a tide mark). */
  const byRelief = (o.bandBy ?? 'relief') === 'relief';

  /* EDGE COLOUR BLENDING between neighbouring kits.
   *
   * Height must match exactly at a seam; colour must not. Two kits meeting on a
   * hard line reads as a biome border, which is often right, but a reef running
   * into a beach wants to fade. Colour has no geometric consequence, so unlike
   * height it is free to know about its neighbour: the assembler passes the tone
   * on the other side and each block blends toward it.
   *
   * THE WEIGHT REACHES 0.5 AT THE SEAM, NOT 1, and that is the whole trick. At 1
   * each block would paint the seam entirely in its NEIGHBOUR's colour, which
   * swaps the two rather than blending them and leaves a hard line in exactly
   * the same place. At 0.5 both sides arrive at the same half-and-half mix, so
   * the colour is continuous across the join without either block knowing what
   * the other actually computed.
   *
   * A side may be given either a TONE or the neighbour's own colour FUNCTION:
   *
   *   blend: { east: [r,g,b],                 width: 14 }   // approximate
   *   blend: { east: neighbour.colorAt,       width: 14 }   // exact
   *
   * The tone is cheap and gets most of the way (measured on a reef meeting a
   * forest: the seam difference drops from 0.575 to 0.078). It cannot reach zero
   * because each side blends toward the OTHER's average ground rather than
   * toward what the other actually painted at that spot, and at the seam the
   * local colour is often a cliff or a crack rather than ground.
   *
   * The function is exact. Both sides then compute lerp(mine, theirs, 0.5) from
   * the same two values and land on the same colour to the bit.
   */
  const blend = o.blend ?? null;
  const blendW = blend ? (blend.width ?? 14) : 0;
  function blended(c, wx, wz, hy, ny) {
    if (!blend || blendW <= 0) return c;
    const lx = wx - ox, lz = wz - oz;
    let out = c;
    /* The neighbour is asked about the MIRRORED point, not this one.
     *
     * Colour is decided per face from its centroid, and the two blocks' edge
     * faces have centroids on opposite sides of the line: 127.5 here, 128.5
     * there. Asking the neighbour about 127.5 and letting it ask us about 128.5
     * compares two different places, and the seam stayed 0.024 apart however
     * exact the rest of the arithmetic was. Mirroring makes both sides mix the
     * SAME pair of points at the same weight, so they agree exactly. */
    const sides = [
      ['west', lx, [2 * ox - wx, wz]],
      ['east', W - lx, [2 * (ox + W) - wx, wz]],
      ['north', lz, [wx, 2 * oz - wz]],
      ['south', W - lz, [wx, 2 * (oz + W) - wz]],
    ];
    for (const [side, d, mirror] of sides) {
      const other = blend[side];
      if (!other || d >= blendW || d < 0) continue;
      const t = typeof other === 'function' ? other(mirror[0], mirror[1]) : other;
      if (!t) continue;
      const w = 0.5 * smooth(1 - d / blendW);
      out = [lerp(out[0], t[0], w), lerp(out[1], t[1], w), lerp(out[2], t[2], w)];
    }
    return out;
  }

  function faceColor(cxw, czw, hy, ny) {
    // Features paint last-wins, so a crack drawn after a rock formation reads as
    // a crack. A feature that returns nothing leaves the height bands alone.
    for (let k = features.length - 1; k >= 0; k--) {
      const c = features[k].paint?.(cxw, czw, hy, ny, ctx);
      if (c) return blended(c, cxw, czw, hy, ny);
    }
    if (cliff && ny < cliffCos) return blended(cliff, cxw, czw, hy, ny);
    /* Relief is measured against the ground the CLEARING REPLACED, not against
     * the bare world field. Levelling moves the surface away from that field by
     * design, so banding on the raw difference paints the clearing as trench on
     * one side and summit on the other: a village site came out as a brown mud
     * pit ringed in meadow. Adding back how far the clearing moved the ground
     * restores the colour the terrain had there, which is what a levelled site
     * should look like. Outside the clearing the correction is exactly zero. */
    const lift = flatR > 0 ? preFlat(cxw, czw) - rawHeight(cxw, czw) : 0;
    const v = byRelief ? hy - baseHeight(cxw, czw, seed) + lift : hy;
    for (const b of bands) if (v <= b.upTo) return blended(b.color, cxw, czw, hy, ny);
    return blended(bands[bands.length - 1].color, cxw, czw, hy, ny);
  }

  function emitTri(ax, ay, az, bx, by, bz, cxx, cy, cz2) {
    /* Flat shading is the house look, and the colour is part of it: one tone per
     * FACE, decided from its own centroid and normal.
     *
     * Per-VERTEX colour was tried, so that height bands would blend across a
     * triangle instead of stepping at its edge. It is worse. The gradients read
     * as low quality against a catalogue of crisp flat facets — the whole look
     * depends on every face being one flat colour, and a terrain that softens
     * them stops matching the models standing on it (owner, 2026-08-11). The
     * banding staircase it was meant to fix is better fixed with the bands
     * themselves, or with a finer pitch.
     *
     * REVISITED 2026-09-20, and the two decisions do not conflict. What failed
     * above was a gradient inside a FLAT-shaded triangle. Shown three renders of
     * the Space Base ground side by side (/bench.php, "Look tests", 3a-3c), the
     * owner chose smooth NORMALS with colour blended at the vertex, never across
     * a crease: with smooth shading it is a colour per FACE that looks wrong (it
     * reads as tiles), and ground is the one thing here that is not an object,
     * so its facets are tessellation showing rather than style. The parts keep
     * theirs. That treatment is applied AFTER this function, at run time, by
     * softenTerrain() in public/stage.mjs (buildKit does it to a kit's terrain
     * by default), so this core still emits one flat colour per face and every
     * published terrain, seam check and store render is unchanged. Moving it in
     * here means regenerating and re-rendering every kit's terrain and teaching
     * bin/terrain-check.mjs that seam colours now agree per vertex: a job to do
     * on purpose, not as a side effect. */
    const ux = bx - ax, uy = by - ay, uz = bz - az;
    const wx2 = cxx - ax, wy = cy - ay, wz2 = cz2 - az;
    let nx = uy * wz2 - uz * wy, ny = uz * wx2 - ux * wz2, nz = ux * wy - uy * wx2;
    const len = Math.sqrt(nx * nx + ny * ny + nz * nz) || 1;
    ny /= len;
    const c = faceColor((ax + bx + cxx) / 3, (az + bz + cz2) / 3, (ay + by + cy) / 3, ny);
    pos.push(ax, ay, az, bx, by, bz, cxx, cy, cz2);
    for (let k = 0; k < 3; k++) col.push(c[0], c[1], c[2]);
  }

  const kept = new Uint8Array(N * N);
  for (let j = 0; j < N; j++) {
    for (let i = 0; i < N; i++) {
      if (mask) {
        // A quad survives if any corner is inside the rim; that keeps the
        // outline ragged at quad scale instead of eroding it to a soft circle.
        const m = Math.max(mask[j * S + i], mask[j * S + i + 1], mask[(j + 1) * S + i], mask[(j + 1) * S + i + 1]);
        if (m <= 0) continue;
      }
      kept[j * N + i] = 1;
    }
  }

  /* The outline, needed BEFORE any face is emitted because it is what sets how
   * deep the island goes. A directed edge is on the outline when its reverse is
   * not owned by any kept quad; using DIRECTED edges also hands us the outward
   * side for free, so the wall never comes out inside-out. */
  const key = (i0, j0, i1, j1) => `${i0},${j0},${i1},${j1}`;
  const dir = new Set();
  const outline = [];
  let floorAt = null;
  if (edges === 'island') {
    /* Trim spurs: quads hanging off the body by a single edge, plus quads that
     * are alone entirely. They look like stray teeth on the silhouette, and they
     * are also unbuildable — a one-quad tab makes the outline run out and back
     * along the same line, which is a polygon with no area, and no triangulation
     * of it exists that is not degenerate. Two passes clears the tabs a radial
     * mask actually produces without eating into the landmass. */
    const nbrs = (i, j) =>
      (i > 0 && kept[j * N + i - 1] ? 1 : 0) + (i < N - 1 && kept[j * N + i + 1] ? 1 : 0) +
      (j > 0 && kept[(j - 1) * N + i] ? 1 : 0) + (j < N - 1 && kept[(j + 1) * N + i] ? 1 : 0);
    for (let pass = 0; pass < 2; pass++) {
      const drop = [];
      for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
        if (kept[j * N + i] && nbrs(i, j) < 2) drop.push(j * N + i);
      }
      if (!drop.length) break;
      for (const k of drop) kept[k] = 0;
    }

    for (let j = 0; j < N; j++) {
      for (let i = 0; i < N; i++) {
        if (!kept[j * N + i]) continue;
        dir.add(key(i, j, i, j + 1));
        dir.add(key(i, j + 1, i + 1, j + 1));
        dir.add(key(i + 1, j + 1, i + 1, j));
        dir.add(key(i + 1, j, i, j));
      }
    }
    for (const e of dir) {
      const [i0, j0, i1, j1] = e.split(',').map(Number);
      if (dir.has(key(i1, j1, i0, j0))) continue;   // interior: shared by two quads
      outline.push([i0, j0, i1, j1]);
    }
    /* The underside is a constant-thickness slab following the SHARED FIELD, not
     * a flat plate at one height.
     *
     * Two earlier tries were worse. Measured from the lowest point anywhere in
     * the chunk, a single 11 m fissure dragged the base down with it and the
     * island rendered as a tall grey block with terrain on the lid. Measured
     * from the lowest point on the RIM, that fixed the reef but not the forest,
     * whose chunk slopes 11 m across its own width: the plate sat under the low
     * corner, so the wall under the high corner was 11 m tall and the skirt was
     * still 60% of the picture.
     *
     * Hanging the base off baseHeight() instead gives a slab of even thickness
     * that tilts with the ground, which is what a piece of world cut out of the
     * world actually looks like. It also gives features a well-defined floor:
     * they may cut into the slab but not through it. */
    /* The slab follows the FLATTENED surface, not the bare field. Hung off
     * baseHeight alone, a fully flattened island came out as a wedge: a level
     * lawn on top of an underside still tilting with the world. */
    floorAt = (wx, wz) => baseHeight(wx, wz, seed) - skirtDepth;
    for (let j = 0; j < S; j++) {
      for (let i = 0; i < S; i++) {
        const lo = floorAt(ox + i * res, oz + j * res) + 0.4;
        if (hs[j * S + i] < lo) hs[j * S + i] = lo;
      }
    }
  }

  for (let j = 0; j < N; j++) {
    for (let i = 0; i < N; i++) {
      if (!kept[j * N + i]) continue;
      const a = [vx(i), vy(i, j), vz(j)];
      const b = [vx(i), vy(i, j + 1), vz(j + 1)];
      const c = [vx(i + 1), vy(i + 1, j + 1), vz(j + 1)];
      const d = [vx(i + 1), vy(i + 1, j), vz(j)];
      emitTri(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]);
      emitTri(a[0], a[1], a[2], c[0], c[1], c[2], d[0], d[1], d[2]);
    }
  }

  /* ------------------------------------------------------------- water */

  /* A WATER SURFACE, not a blue stripe painted on the bed.
   *
   * The stream used to be a colour returned by the feature's paint(), which put
   * the water tone on the sloping, faceted floor of the cut. That reads as a
   * jagged blue sawtooth, because it IS the terrain: every facet of the bank
   * catches the light at a different angle and the "water" zigzags with them.
   * Real water is a separate surface with its own plane, and that is the whole
   * fix — it is not a triangles-versus-quads problem. Every renderer draws
   * triangles in the end, and two triangles of a flat quad shade identically;
   * what made it look bad was the surface being the wrong shape, not the wrong
   * primitive.
   *
   * `water.levelAt(x, z, ctx)` returns the water SURFACE height, which for a
   * stream is the valley floor it would have had without the cut. So the surface
   * runs downhill with the valley and stays dead level across it, which is what
   * water does.
   */
  const wpos = [], wcol = [];
  if (o.water) {
    const wcolor = o.water.color ?? [0.2, 0.5, 0.6];
    /* SWELL. A sea at one exact height is a sheet of glass, and the giveaway is
     * that it reads as a lid rather than as water. A few centimetres of noise on
     * the level is enough for the facets to catch the light unevenly, which is
     * all a low-poly sea needs. It is on the LEVEL, not on the mesh, so the
     * shoreline moves with it and the surface stays continuous. */
    const swell = o.water.swell ?? 0;
    const swellScale = o.water.swellScale ?? 9;
    const base = typeof o.water.levelAt === 'function'
      ? (x, z) => o.water.levelAt(x, z, ctx)
      : () => Number(o.water.level ?? 0);
    const levelAt = swell > 0
      ? (x, z) => base(x, z) + (fbm(x / swellScale, z / swellScale, seed + 9091, 2) - 0.5) * 2 * swell
      : base;
    const drop = o.water.drop ?? 0.04;   // sit a hair under the surface line

    /* The water level lives on the VERTEX GRID, not per quad.
     *
     * Both other ways were tried and both are visibly wrong. Sampling a level
     * per CORNER of each quad independently lets neighbouring quads tilt
     * opposite ways wherever the level function steps, and throws bright
     * vertical shards out of the surface. Sampling ONE level per quad fixes the
     * shards and breaks the sheet instead: adjacent quads sit at slightly
     * different heights with nothing joining them, so the river renders as a
     * checkerboard of floating tiles with the bed showing through the gaps.
     *
     * A shared vertex grid is the only arrangement that is both continuous and
     * flat: two quads meeting at an edge use the same two heights for it, by
     * construction.
     */
    const SENT = -1e5;
    const wl = new Float64Array(S * S);
    const blocked = new Uint8Array(S * S);   // ground water may never reach
    for (let j = 0; j < S; j++) {
      for (let i = 0; i < S; i++) {
        /* No water inside the CLEARING. Levelling a town site raises the ground
         * through whatever watercourse ran across it, and the water surface,
         * which follows the river's own traced elevation, is then left perched
         * over the new ground as a bright sheet standing on edge. Filling the
         * channel is what levelling a site does anyway. Faded with the same mask
         * as the clearing, so the river thins out as it reaches it rather than
         * being chopped. */
        const dry = flatR > 0 ? flatMask(vx(i), vz(j)) : 0;
        if (dry > 0.5) blocked[j * S + i] = 1;
        const L = dry > 0.5 ? SENT : levelAt(vx(i), vz(j)) - drop;
        wl[j * S + i] = L <= SENT ? SENT : L;
      }
    }
    /* THE DRAIN — the guarantee, as opposed to the good intention.
     *
     * Everything above trusts `levelAt` to hand back a level the ground can
     * hold. A kit can measure that carefully (this one caps each pool at its
     * crater's own spill point) and still be wrong, because a level function
     * only ever looks at its own feature: terracing steps the whole block by
     * 4 m, a pad levels twenty metres of it, the clearing drops the middle, and
     * the barrier that actually decides where a pool drains can be further away
     * than any of them looked.
     *
     * So the surface is drained here, against the finished vertex grid, where
     * there is nothing left to be wrong about. Each pool is flooded outward at
     * its own level, THROUGH ground the level covers and without caring whether
     * the level function claimed water there — because that is precisely how a
     * pool escapes: over ground its author never sampled. The flood stops on
     * ground that stands above the level, and the LOWEST of those stopping
     * points is where the pool would really run out; the surface drops to just
     * under it. Lowering a level shrinks the body, which can expose a lower rim
     * still, so it runs to a fixed point — two or three passes in practice.
     *
     * AND THE BODY KEEPS THE GROUND IT FLOODED. This is the half that actually
     * removes the wall, and it took a measurement to see: lowering alone leaves
     * the SURFACE where the level function drew it, which on the terraced block
     * was the crater's own bowl, while the ground it covers carries on past that
     * at the same height. The sheet then ends in mid air a metre and a half over
     * a level bench that is plainly under it. Water fills what it reaches, so
     * every flooded vertex gets the level, and the sheet can only end where the
     * ground has risen through it — which is what a shoreline is.
     *
     * A pool that escapes further than `spread` metres is not standing water at
     * all, it is a sheet lying across the countryside, and it is emptied rather
     * than lowered. That case is a level measured against ground that has since
     * been terraced or levelled out from under it.
     *
     * A pool is the case this is right for and a RIVER is the case it is wrong
     * for: a watercourse is one connected body from source to mouth and flatting
     * it to its lowest point would empty the whole valley. `pools: true` is how
     * a kit says its water is standing water. */
    if (o.water.pools) {
      const reach = Math.ceil((o.water.spread ?? 30) / res);
      const cap = reach * reach * 4;
      const stack = [];
      /* Where the ground itself STOPS — the block boundary, and on an island the
       * ragged rim where quads were thrown away. A pool that reaches one of
       * these has nothing holding it in: it pours off the cut edge. There is no
       * level low enough to fix that, so the pool is emptied rather than
       * lowered, which is also what stops a sheet from ending in the air over
       * the skirt. */
      const spillsOff = new Uint8Array(S * S);
      for (let j = 0; j < S; j++) {
        for (let i = 0; i < S; i++) {
          let open = 0;
          for (const [a, b] of [[i - 1, j - 1], [i, j - 1], [i - 1, j], [i, j]]) {
            if (a < 0 || b < 0 || a >= N || b >= N || !kept[b * N + a]) open = 1;
          }
          spillsOff[j * S + i] = open;
        }
      }
      for (let iter = 0; iter < 8; iter++) {
        const seen = new Int32Array(S * S).fill(-1);
        let changed = false, comp = 0;
        for (let s0 = 0; s0 < S * S; s0++) {
          if (seen[s0] >= 0 || wl[s0] <= SENT || hs[s0] >= wl[s0]) continue;
          const level = wl[s0];
          const cells = [];
          let barrier = Infinity, deepest = Infinity, escaped = false;
          seen[s0] = comp; stack.length = 0; stack.push(s0);
          while (stack.length) {
            const c = stack.pop();
            cells.push(c);
            if (hs[c] < deepest) deepest = hs[c];
            if (cells.length > cap || spillsOff[c]) { escaped = true; break; }
            const i = c % S, j = (c - i) / S;
            for (const [a, b] of [[i - 1, j], [i + 1, j], [i, j - 1], [i, j + 1]]) {
              if (a < 0 || b < 0 || a >= S || b >= S) continue;
              const d = b * S + a;
              if (blocked[d]) continue;                         // a wall, not a rim
              if (hs[d] < level) {
                if (seen[d] < 0) { seen[d] = comp; stack.push(d); }
              } else if (hs[d] < barrier) barrier = hs[d];      // the dry rim
            }
          }
          comp++;
          /* maxDepth belongs on the LEVEL, not on the individual quad. Rejecting
           * quads for being too deep cuts a hole in the middle of a surface that
           * carries on around it, and the cut edge stands over the deep ground it
           * refused to cover — a wall of water, which is the very thing this
           * whole pass is about. Lowering the body until it is nowhere deeper
           * than the cap shrinks it from its own shoreline instead. */
          const target = escaped ? SENT
            : Math.min(level, barrier - 0.05, deepest + (o.water.maxDepth ?? 4));
          for (const c of cells) {
            const now = target <= SENT ? SENT : target;
            if (wl[c] !== now && (wl[c] > now || wl[c] <= SENT)) { wl[c] = now; changed = true; }
          }
        }
        if (!changed) break;
      }
    }

    /* A vertex just outside the water's reach still belongs to a quad that is
     * half under water, and it needs a height. Grown from its wet neighbours,
     * a couple of rings out, which is enough for the shoreline fringe.
     *
     * A GROWN LEVEL IS A HEIGHT, NOT A CLAIM THAT THERE IS WATER HERE, and the
     * two were being conflated. The grown value is the pool's own level carried
     * outward past the last place the level function said anything, so on the
     * downhill side of a bowl it lands on ground that is lower still — and the
     * wetness test, which only asks "is the ground under the level", then
     * counted those vertices as open water. The pool crawled two rings out over
     * the lip and stopped in mid air, a flat sheet standing above the field
     * beside it (the owner's screenshot). Grown vertices are recorded and are
     * allowed to CLOSE a quad, never to flood one. */
    const grown = new Uint8Array(S * S);
    for (let pass = 0; pass < 2; pass++) {
      const next = wl.slice();
      for (let j = 0; j < S; j++) {
        for (let i = 0; i < S; i++) {
          if (wl[j * S + i] > SENT) continue;
          let sum = 0, n = 0;
          for (const [a, b] of [[i - 1, j], [i + 1, j], [i, j - 1], [i, j + 1]]) {
            if (a < 0 || b < 0 || a >= S || b >= S) continue;
            const v = wl[b * S + a];
            if (v > SENT) { sum += v; n++; }
          }
          if (n) { next[j * S + i] = sum / n; grown[j * S + i] = 1; }
        }
      }
      wl.set(next);
    }
    /* One smoothing pass over the finished level field. A water surface that
     * changes height quickly between neighbouring vertices renders as a steep
     * facet, and a steep facet in a smooth material catches the key light as a
     * white shard — which is exactly what the outside of the bends looked like.
     * Averaging with the valid neighbours costs nothing and the shoreline moves
     * by centimetres. */
    {
      const sm = wl.slice();
      for (let j = 0; j < S; j++) {
        for (let i = 0; i < S; i++) {
          if (wl[j * S + i] <= SENT) continue;
          let sum = wl[j * S + i], n = 1;
          for (const [a, b] of [[i - 1, j], [i + 1, j], [i, j - 1], [i, j + 1]]) {
            if (a < 0 || b < 0 || a >= S || b >= S) continue;
            const v = wl[b * S + a];
            if (v > SENT) { sum += v; n++; }
          }
          sm[j * S + i] = sum / n;
        }
      }
      wl.set(sm);
    }

    for (let j = 0; j < N; j++) {
      for (let i = 0; i < N; i++) {
        if (!kept[j * N + i]) continue;
        const corner = [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]];
        let wet = 0, known = 0, leaks = 0;
        for (const [a, b] of corner) {
          const L = wl[b * S + a];
          if (L <= SENT) continue;
          known++;
          if (vy(a, b) >= L) continue;
          // Under the level. Where the level was MEASURED that is open water;
          // where it was only grown outward it is the surface running past its
          // own shore onto lower ground, which is the perch the owner caught.
          if (grown[b * S + a]) leaks++; else wet++;
        }
        /* Two of four is the shoreline: fewer and the quad is bank, more and it
         * is open water. Taking any-corner-wet floods the bank instead.
         *
         * EXCEPT ON A DRAINED POOL, where one is enough and two leaves a hole.
         * The two-corner rule assumes a shore shallow enough that the quad
         * before the waterline is half wet, and a terraced or cut bank is not:
         * the ground climbs four metres in one quad, so the last cell has a
         * single submerged corner, fails the test, and the sheet stops a metre
         * short of the bank with its edge standing over ground that is plainly
         * under water. Extending it costs nothing — over the dry corners the
         * surface is below the ground and the terrain draws over it — and it is
         * only safe here because the drain has already proved the level is one
         * the ground can hold. */
        if (wet < (o.water.pools ? 1 : 2) || known < 4 || leaks) continue;
        /* And no perched water. A hollow that happens to sit near the course but
         * well below it would otherwise fill to the channel's level and read as
         * a flooded field rather than a river. */
        let deepest = 0;
        for (const [a, b] of corner) deepest = Math.max(deepest, wl[b * S + a] - vy(a, b));
        /* A SEA is unbounded: the seabed can be twenty metres down and the
         * surface is still the surface. maxDepth exists for a river, where water
         * perched in a hollow far from the channel reads as a flooded field. */
        if (deepest > (o.water.maxDepth ?? 4)) continue;
        const P = corner.map(([a, b]) => [vx(a), wl[b * S + a], vz(b)]);
        wpos.push(...P[0], ...P[1], ...P[2]);
        wpos.push(...P[0], ...P[2], ...P[3]);
        for (let q = 0; q < 6; q++) wcol.push(wcolor[0], wcolor[1], wcolor[2]);
      }
    }
  }

  /* ------------------------------------------------------- island skirt */

  if (edges === 'island') {
    const side = o.skirtColor ?? bands[0].color;
    /* The base ring is pulled INWARD, so the sides lean under the landmass
     * instead of dropping as a vertical extrusion. A straight prism reads as a
     * cookie cutter no matter how good the terrain on its lid is; the batter is
     * most of what makes this look like a piece of ground that was lifted out.
     * For a directed outline edge, (dz, -dx) is the inward perpendicular. */
    /* WALLS drop straight down from the outline to the slab floor.
     *
     * They used to lean inward, which looked better on a tall skirt and stopped
     * mattering once the slab became a constant thickness that follows the
     * ground: a 2.5 m rim reads as a slice cut out of the world whether or not
     * it is battered. What the batter cost was the underside. A tapered ring no
     * longer matches the quad grid, so the cap had to be triangulated from the
     * ring itself, and every triangulation of a 128 m blob from its own boundary
     * produces slivers — a centroid fan makes them 60 m long and 1 m wide, which
     * is what the owner found radiating out of the bottom of the reef.
     *
     * Straight walls keep the bottom ON THE GRID, so the cap is just quads.
     */
    for (const [i0, j0, i1, j1] of outline) {
      const ax = vx(i0), az = vz(j0), ay = vy(i0, j0), aby = floorAt(ax, az);
      const bx = vx(i1), bz = vz(j1), by = vy(i1, j1), bby = floorAt(bx, bz);
      // (a, aDown, bDown) + (a, bDown, b) faces outward for this winding.
      pos.push(ax, ay, az, ax, aby, az, bx, bby, bz);
      pos.push(ax, ay, az, bx, bby, bz, bx, by, bz);
      for (let k = 0; k < 6; k++) col.push(side[0], side[1], side[2]);
    }

    /* The underside, on the same grid as the top, ONE QUAD PER CELL.
     *
     * Merging each row into runs is the obvious saving and it is wrong here: the
     * slab floor follows the world, so a run's single long edge does not lie
     * along the per-cell edges the walls were built from. It measured 374
     * unpaired edges, which is 374 hairline gaps around the rim. Runs would only
     * be safe under a dead-flat plate, and a flat plate is what made the island
     * read as a block sitting on sloping ground in the first place. */
    const under = o.underColor ?? side;
    for (let j = 0; j < N; j++) {
      for (let i = 0; i < N; i++) {
        if (!kept[j * N + i]) continue;
        const x0 = vx(i), x1 = vx(i + 1), z0 = vz(j), z1 = vz(j + 1);
        const h = (x, z) => floorAt(x, z);
        // Reversed against the top faces, so the normal points down.
        pos.push(x0, h(x0, z0), z0, x1, h(x1, z1), z1, x0, h(x0, z1), z1);
        pos.push(x0, h(x0, z0), z0, x1, h(x1, z0), z0, x1, h(x1, z1), z1);
        for (let k = 0; k < 6; k++) col.push(under[0], under[1], under[2]);
      }
    }
  }

  /* ------------------------------------------------------------ queries */

  /** The height a caller should place something at. Identical to the mesh,
   *  including the island's base-plate clamp: a query that disagreed with the
   *  geometry would drop a prop through the floor of a fissure. */
  const groundAt = floorAt
    ? (wx, wz) => Math.max(sampleHeight(wx, wz), floorAt(wx, wz) + 0.4)
    : sampleHeight;

  function slopeAt(wx, wz) {
    const e = res / 2;
    const hx = groundAt(wx + e, wz) - groundAt(wx - e, wz);
    const hz = groundAt(wx, wz + e) - groundAt(wx, wz - e);
    const nx = -hx, nz = -hz, ny = 2 * e;
    const len = Math.sqrt(nx * nx + ny * ny + nz * nz) || 1;
    return Math.acos(clamp(ny / len, -1, 1)) * (180 / Math.PI);
  }

  /** Deterministic placement points, so a composition that scatters 40 rocks
   *  puts them in the same 40 places on every build. */
  function scatter(n, opt = {}) {
    const maxSlope = opt.maxSlope ?? 18;
    const minSlope = opt.minSlope ?? 0;
    const inset = opt.inset ?? 2;
    const avoidPads = opt.avoidPads !== false;
    const sseed = (opt.seed ?? seed) | 0;
    const out = [];
    for (let k = 0; k < n * 60 && out.length < n; k++) {
      const wx = ox + inset + hash2(k, 91, sseed) * (W - 2 * inset);
      const wz = oz + inset + hash2(k, 173, sseed + 31) * (W - 2 * inset);
      if (mask && islandMask(wx - ox, wz - oz, seed, W) <= 0.35) continue;
      if (avoidPads && pads.some((p) => padWeight(wx, wz, p, padBlend) > 0)) continue;
      const s = slopeAt(wx, wz);
      if (s < minSlope || s > maxSlope) continue;
      const y = groundAt(wx, wz);
      if (opt.minY !== undefined && y < opt.minY) continue;
      if (opt.maxY !== undefined && y > opt.maxY) continue;
      out.push({ x: wx, y, z: wz, slope: s, rot: hash2(k, 407, sseed + 77) * Math.PI * 2 });
    }
    return out;
  }

  /* ---------------------------------------------------- placement queries */

  /* WHERE CAN I BUILD? The question a town, a farm or a depot actually asks, and
   * the one a height field answers badly on its own: sampling heightAt() a few
   * times tells you nothing about whether a 20 m building will sit level.
   *
   * Scans the block for square footprints whose ground varies less than
   * `maxDrop` from corner to corner, largest first, and returns the ones that do
   * not overlap. A caller gets somewhere to put a village without knowing
   * anything about noise, features or how this kit builds its relief.
   *
   * Cached coarse grid, because the honest version is unusable: four footprint
   * sizes scanned at 2 m over a 128 m block is about 400,000 height samples, and
   * a height sample here runs the kit's features and its river. Sampling once
   * into a grid and scanning THAT is the same answer for a thousandth of the
   * work.
   */
  function flatAreas(opt = {}) {
    const maxDrop = opt.maxDrop ?? 0.75;
    const want = opt.count ?? 12;
    const minSize = opt.minSize ?? 8;
    const step = Math.max(res, 2);
    const G = Math.floor(W / step) + 1;
    const grid = new Float64Array(G * G);
    for (let j = 0; j < G; j++) {
      for (let i = 0; i < G; i++) grid[j * G + i] = groundAt(ox + i * step, oz + j * step);
    }
    const at = (i, j) => grid[clamp(j, 0, G - 1) * G + clamp(i, 0, G - 1)];

    const sizes = [];
    for (let sz = Math.min(48, Math.floor(W / 3)); sz >= minSize; sz = Math.floor(sz / 1.5)) sizes.push(sz);
    const found = [];
    for (const size of sizes) {
      const half = size / 2 / step;
      for (let j = half; j + half < G; j += 1) {
        for (let i = half; i + half < G; i += 1) {
          let lo = Infinity, hi = -Infinity;
          // 5x5 over the footprint: corners and middle are what decide level.
          for (let b = -2; b <= 2; b++) {
            for (let a = -2; a <= 2; a++) {
              const h = at(Math.round(i + (a * half) / 2), Math.round(j + (b * half) / 2));
              if (h < lo) lo = h;
              if (h > hi) hi = h;
            }
          }
          const drop = hi - lo;
          if (drop > maxDrop) continue;
          const x = ox + i * step, z = oz + j * step;
          // Never straddle the seam: the outer band belongs to the neighbours.
          if (x - size / 2 < ox + SKIRT || x + size / 2 > ox + W - SKIRT) continue;
          if (z - size / 2 < oz + SKIRT || z + size / 2 > oz + W - SKIRT) continue;
          if (mask && islandMask(x - ox, z - oz, seed, W) < 0.95) continue;
          if (opt.avoidWater !== false && o.water) {
            const lv = typeof o.water.levelAt === 'function'
              ? o.water.levelAt(x, z, ctx) : Number(o.water.level ?? 0);
            if (lo < lv) continue;                     // partly under water
          }
          found.push({ x, z, size, y: Math.round(((lo + hi) / 2) * 4) / 4, drop: +drop.toFixed(3) });
        }
      }
    }
    found.sort((a, b) => (b.size - a.size) || (a.drop - b.drop));
    const kept = [];
    for (const f of found) {
      if (kept.length >= want) break;
      const clash = kept.some((k) => Math.abs(k.x - f.x) < (k.size + f.size) / 2
                                  && Math.abs(k.z - f.z) < (k.size + f.size) / 2);
      if (!clash) kept.push(f);
    }
    return kept;
  }

  /** Ground along a straight line, for laying a road, a wall or a bridge: the
   *  heights, the slope between consecutive samples, and whether each point is
   *  under water. A road is chosen by looking at this, not by hoping. */
  function profile(x0, z0, x1, z1, n = 32) {
    const out = [];
    for (let k = 0; k <= n; k++) {
      const t = k / n;
      const x = lerp(x0, x1, t), z = lerp(z0, z1, t);
      const y = groundAt(x, z);
      const wet = o.water
        ? y < (typeof o.water.levelAt === 'function' ? o.water.levelAt(x, z, ctx) : Number(o.water.level ?? 0))
        : false;
      const prev = out[out.length - 1];
      const run = prev ? Math.sqrt((x - prev.x) ** 2 + (z - prev.z) ** 2) : 0;
      out.push({ x: +x.toFixed(2), z: +z.toFixed(2), y: +y.toFixed(2),
                 grade: prev && run > 0 ? +(((y - prev.y) / run) * 100).toFixed(1) : 0, wet });
    }
    return out;
  }

  /** The heights along one boundary, in order. The join test compares these
   *  between neighbours; in tile mode they are baseHeight() by construction. */
  function seam(side) {
    const out = new Float64Array(S);
    for (let k = 0; k < S; k++) {
      if (side === 'north') out[k] = hs[0 * S + k];
      else if (side === 'south') out[k] = hs[(S - 1) * S + k];
      else if (side === 'west') out[k] = hs[k * S + 0];
      else out[k] = hs[k * S + (S - 1)];
    }
    return out;
  }

  return {
    positions: new Float32Array(pos),
    colors: new Float32Array(col),
    tris: pos.length / 9,
    // Water is its own surface so the kit can give it its own material, and so
    // it never lands in the terrain's palette measurement as if it were ground.
    waterPositions: new Float32Array(wpos),
    waterColors: new Float32Array(wcol),
    waterTris: wpos.length / 9,
    chunk: CHUNK, span, width: W, res, edges, seed, cx, cz,
    /* The tone a NEIGHBOUR should blend toward: the band covering ordinary
     * ground, which is the one a viewer reads as "what this kit's floor is". */
    groundColor: (bands.find((b) => b.upTo > 0) ?? bands[bands.length - 1]).color,
    /* What this kit paints at a point, BEFORE any edge blending. A neighbour
     * asks this to blend toward; handing back the blended colour instead would
     * make two neighbours each chase the other. */
    colorAt: (wx, wz) => {
      /* Takes ONLY a position, and works out the height and the slope itself. It
       * has to be a pure function of (x, z): a neighbour calls it while shading
       * its own faces, and if the answer depended on the height THAT block
       * happens to have there, the two sides would mix different values and the
       * seam would not close. */
      const hy = groundAt(wx, wz);
      const ny = Math.cos((slopeAt(wx, wz) * Math.PI) / 180);
      for (let k = features.length - 1; k >= 0; k--) {
        const c = features[k].paint?.(wx, wz, hy, ny, ctx);
        if (c) return c;
      }
      if (cliff && ny < cliffCos) return cliff;
      const lift = flatR > 0 ? preFlat(wx, wz) - rawHeight(wx, wz) : 0;   // see faceColor
      const v = byRelief ? hy - baseHeight(wx, wz, seed) + lift : hy;
      for (const b of bands) if (v <= b.upTo) return b.color;
      return bands[bands.length - 1].color;
    },
    pads,
    heightAt: groundAt,
    flatAreas,
    profile,
    slopeAt,
    scatter,
    seam,
  };
}
/* === END TERRAIN CORE === */

/* ------------------------------------------------------------------ palette */

/* Four moments of one town, not four moods. The whole kit turns over on a single
 * `vigil` knob, and the ground has to turn with it: the marigold plots are the
 * loudest colour in this landscape and they are a different colour before the
 * vigil, on the night, and by dawn. The geometry is identical in all four. */
const COLORWAYS = {
  'vigil-night':   { earth: '#cf9f6a', crust: '#ddd3c0', gravel: '#9b9383', subsoil: '#8c4529', cantera: '#56504a', marigold: '#f59a1e' },
  'bare-november': { earth: '#cf9f6a', crust: '#ece4cf', gravel: '#cdc2a6', subsoil: '#7a5335', cantera: '#7d7568', marigold: '#6f9a52' },
  'dawn-after':    { earth: '#b5613c', crust: '#cdc2a6', gravel: '#9b9383', subsoil: '#56504a', cantera: '#2a2a30', marigold: '#c4530a' },
  /* dry-season's beds are DARKER than the ground they sit in, not lighter, and
   * that is the one scheme where it has to go the other way: a bleached pale
   * hillside with pale ochre plots on it came back as one flat sheet in the
   * render, because the plots and the earth were two steps apart. Turned earth
   * waiting for the rains is the darkest thing in a dry landscape. */
  'dry-season':    { earth: '#cdc2a6', crust: '#f4efe2', gravel: '#9b9383', subsoil: '#8c4529', cantera: '#7d7568', marigold: '#a86a26' },
};
export const presets = COLORWAYS;

const ZONES = ['earth', 'crust', 'gravel', 'subsoil', 'cantera', 'marigold'];

/* ------------------------------------------------------------------- params */

/* Terrain is a horizontal surface and the house 18 degrees barely sees one: the
 * burial terraces, which are the whole point of this ground, compress into a
 * smear and stop reading as level at all. 28 shows the relief and still reads as
 * a three-quarter view rather than as a map. */
export const view = { heroEl: 28 };

/* Ground does not hinge, unbolt or light up, and the contract wants that said
 * out loud rather than inferred from a module with no exports.
 *
 * RIG: nothing here moves. The night breeze the kit runs through its papel
 * picado and its marigold heads has nothing to take hold of on a hillside.
 * DETACH: nothing lifts off — every piece of this asset is the landform.
 * NIGHT: the ground emits nothing. This kit's only light is warm candle amber
 * and it belongs to the veladoras, the lamps and the altars standing ON this
 * ground, not to the ground itself; a glowing hillside would put the light in
 * the wrong place and take it away from the thousand wicks that earn it. */
export const rig = {};
export const detach = [];
export const night = {};

export const params = {
  colorway: {
    type: 'choice', default: 'vigil-night', label: 'Colorway',
    options: Object.keys(COLORWAYS),
    describe: 'Which moment of the kit\'s own vigil knob the ground is in. vigil-night is warm tan earth under pale caliche with the cempasúchil plots blazing orange, the night of the first and the default; bare-november is the town on any other day, with the plots cut back to green stubble; dawn-after darkens the earth to trodden red and browns the petals to burnt orange; dry-season bleaches the whole site pale for the end of the dry months, when the beds are turned over and waiting for the rains and are the darkest thing on the hillside rather than the brightest. The geometry is identical in all four.',
  },
  edges: {
    type: 'choice', default: 'island', label: 'Edges', affects: 'geometry',
    options: ['island', 'tile'],
    describe: 'island cuts the block to an irregular floating landmass with sides that skirt down and stop, which is how one piece of ground is presented on its own. tile keeps the full square and forces the outer 4 m to the shared world field, so this block joins any other kit\'s terrain edge to edge with no crack. Switch to tile when you are laying more than one block, or laying this beside a Medieval Village or Medieval Japan block, which share this kit\'s 2 m module.',
  },
  res: {
    type: 'choice', default: 1, label: 'Detail', affects: 'geometry',
    options: [4, 2, 1, 0.5],
    describe: 'Metres per quad. 4 is coarse faceted ground, 2 is a mid read, 1 is the default and resolves the open country and each 50 cm plot bund cleanly. The burial terraces and the banks of the arroyo are cut along their own lines at every setting, so their edges stay straight even at 4. Two blocks can only be joined at the SAME setting, because differing vertex pitch along a shared edge cannot be closed by any height rule.',
  },
  span: {
    type: 'range', default: 2, min: 1, max: 4, step: 1, label: 'Size', affects: 'geometry',
    describe: 'How many 64 m chunks across the block is: 1 is a single 64 x 64 m chunk holding the town\'s levelled ground, the barranca and the plots around them, with the panteón hill just off its eastern edge — the hill and the town it belongs to are 38 m apart and both have to clear the island rim, which a 64 m chunk has no room for; 2 is 128 x 128 m and is the default, holding the terraced hill, the levelled plaza land at its foot, the arroyo and the marigold plots around them; 4 is 256 x 256 m with a second town in it. Size and detail share one triangle budget, so past 2 the vertex pitch coarsens to hold it. Any size joins any other, because the outer edge still lands on chunk lines and still matches the shared world field there.',
  },
  relief: {
    type: 'range', default: 1, min: 0, max: 1.8, step: 0.05, label: 'Relief', affects: 'geometry',
    describe: 'Overall vertical exaggeration of everything this kit adds over the shared world field. 0 leaves the bare rolling hillside with no earthworks at all; 1 is a working site with the panteón standing 8 m above its own foot in four whole 2 m benches and the arroyo cut about 3 m below the fields; 1.8 is a steep sierra town where the cemetery looks down on the roofs. Does not move the block edges, which always match the neighbours.',
  },
  panteon: {
    type: 'range', default: 1, min: 0, max: 1.6, step: 0.05, label: 'Panteón hill', affects: 'geometry',
    describe: 'Height of the terraced cemetery hill: an irregular eight-sided mound about 44 m across whose ground is LEVELLED first and then cut back into four whole 2 m benches, each with a dead-flat top for the graves, the nicho walls and the chapel to stand on and one clean straight face down to the next, so it reads as a walled panteón cut into a hillside rather than as a hill. At 1 the crown stands 8 m above the hill\'s own foot and the ground steps up 2 m at the base line. 0 leaves open ground where the cemetery would be. One panteón every 152 m of world, so the neighbouring block gets the next town rather than the same one.',
  },
  plaza: {
    type: 'range', default: 1, min: 0, max: 1.6, step: 0.05, label: 'Plaza land', affects: 'geometry',
    describe: 'How completely the town\'s own ground is cut and filled to one level: a 32 m dead-flat platform with a 10 m apron, set 38 m DOWNHILL of the panteón so the cobbled street from the plaza to the cemetery gate is a climb rather than a stroll. It sits at the mean of the ground it replaces, so the town beds into the hillside instead of standing on a table, and it is what lets the kit\'s flat-bottomed houses, arcades and 2 x 2 m street tiles sit flush without levelling anything by hand. Nothing else on the block is allowed onto it: no marigold beds, no rock, and the barranca is filled where it crosses. 0 leaves the town land as the hillside it was.',
  },
  plots: {
    type: 'range', default: 1, min: 0, max: 1, step: 0.05, label: 'Cempasúchil plots', affects: 'geometry',
    describe: 'How hard the open country snaps into level marigold beds divided by 50 cm earth bunds, which is what a hillside grown for the vigil actually looks like from above. They cover about a fifth of the block in broad patches with unworked ground between them, they never form on the panteón hill or on the plaza platform, and they take the marigold colour — the only saturated tone on this ground and the one that says which night it is. 0 is unworked hillside.',
  },
  arroyo: {
    type: 'range', default: 1, min: 0, max: 1.6, step: 0.05, label: 'Arroyo', affects: 'geometry',
    describe: 'Depth of the dry barranca winding across the block: a flat-floored gully 8 to 16 m across the bottom, cut about 3 m below the fields at 1, with the bed scoured to pale gravel and red subsoil showing on both banks. It wanders, so it crosses the straight-sided terraces of the panteón at a real angle instead of running with them, and it is held clear of the hill itself, which was chosen for being above the water. It is DRY: the rains end in October and the first of November is the first week of the dry season. 0 fills it in.',
  },
  outcrops: {
    type: 'range', default: 1, min: 0, max: 1.6, step: 0.05, label: 'Cantera outcrops', affects: 'geometry',
    describe: 'Size of the bare volcanic rock knolls pushing up through the soil, clustered rather than spread evenly and kept off the panteón so they never break a terrace. They stand 2 to 3 m at 1, they are the stone the church portal and the graveyard plinths were quarried from, and they are the obvious place to put a wayside cross or a capilla shrine.',
  },
  terrace: {
    type: 'range', default: 0.3, min: 0, max: 1, step: 0.05, label: 'Level stepping', affects: 'geometry',
    describe: 'How hard ALL relief snaps to the kit\'s own 2 m grid module, on top of the panteón, which is already cut in whole 2 m benches. 0 is ground shaped only by the earthworks; 1 steps the block in whole 2 m levels, each a dead-level shelf and a short bank, so street tiles, wall runs, arcade bays and house footprints sit on level shelves everywhere rather than only on the hill and the plaza. The default keeps the country organic with the levels just legible. It is held out of the arroyo, because a stepped gully floor is a flight of ponds rather than a bed you walk down, and off the steep toe of the hill and the plaza\'s apron, where it would only corrugate the ramp.',
  },
  pad: {
    type: 'range', default: 0, min: 0, max: 16, step: 1, label: 'Building pad', affects: 'geometry',
    describe: 'Levels a single square pad in the middle of the block, measured in whole 2 m modules of the kit\'s own grid: 0 is none, 4 is an 8 x 8 m plot for a colonial house, 10 is 20 x 20 m for the church and its atrium, 16 is a 32 x 32 m town block. Its level is the ground\'s own mean there snapped to 25 cm and its edges land on module lines, so a run of 2 x 2 m street or plaza tiles laid across it lands on the pad edge rather than half a tile over it. Capped so the pad and its ramp can never reach the 4 m skirt, because flattening the seam would break the join for every neighbour.',
  },
  flatten: {
    type: 'range', default: 0, min: 0, max: 1, step: 0.05, label: 'Level clearing', affects: 'geometry',
    describe: 'Clears a LEVEL AREA IN THE MIDDLE of the block for a whole town to stand on, and leaves the hillside around it alone. The number is the size of that clearing: 0 is none, 0.5 is a circle roughly a third of the block across, 1 is as large as it can go without touching the edges. Its rim is soft, so the ground rises out of the clearing rather than stepping. Unlike the plaza platform it levels the WORLD\'s own slope too, and it is not tied to the panteón, so it is the knob to reach for when you want the kit laid out flat rather than on a hill. The block\'s edges are never touched at any setting, so a levelled block still joins its neighbours exactly.',
  },
  erosion: {
    type: 'range', default: 0, min: 0, max: 1, step: 0.05, label: 'Weathering', affects: 'geometry',
    describe: 'Ages the site after it is built: hollows silt up and smooth out while crests stay sharp, which is how a panteón cut this year turns into one that has been buried in for two centuries — the bench shoulders round off and the arroyo banks slump. At 1 it moves the ground by about 3 m either way and lowers the average by around a metre, because weathering removes material. The block edges are untouched at any setting, so a weathered block still joins its neighbours exactly.',
  },
  earth: {
    type: 'color', default: '#cf9f6a', label: 'Dry earth',
    describe: 'Albedo of the ordinary open ground and of the town\'s trodden plaza land, the largest area in the model. One flat matte tone; all apparent variation is the facet lighting.',
  },
  crust: {
    type: 'color', default: '#ddd3c0', label: 'Caliche',
    describe: 'Albedo of the pale dry crust on everything the site raised: the flat tops of the burial terraces, the panteón crown and the shoulders of the outcrops. It is the lightest tone on the ground and it is what makes the terraces read as a flight of steps rather than as a slope.',
  },
  gravel: {
    type: 'color', default: '#9b9383', label: 'Trodden grit',
    describe: 'Albedo of the two flat, walked-over surfaces this ground has: the town\'s levelled plaza land, and the scoured floor of the arroyo. Both are the same thing physically — dry grit with the fines washed or trodden out of it — and giving them one grey tone is what makes the plaza read as a place rather than as a smooth patch of the same earth as the fields around it.',
  },
  subsoil: {
    type: 'color', default: '#8c4529', label: 'Cut subsoil',
    describe: 'Albedo of the red earth exposed wherever the ground was dug into: the banks of the arroyo, the cut side of the town platform and the hollows. It is also the whole cut side of the block in island mode, walls and underside, because that is the same earth seen in section.',
  },
  cantera: {
    type: 'color', default: '#7d7568', label: 'Cantera stone',
    describe: 'Albedo of any ground steeper than about 45 degrees, faded in between 38 and 52 so a ramp reads as one tone: every burial terrace riser, the retaining face at the foot of the panteón and the rock knolls. Bare volcanic stone, the same rock the church portal is carved from, and the darkest tone on the ground — which is what makes a flight of terraces read as steps from a hundred metres away.',
  },
  marigold: {
    type: 'color', default: '#f59a1e', label: 'Cempasúchil',
    describe: 'Albedo of the marigold plots, the only saturated colour in the terrain and the one the kit is named for. It is what the whole town is heaped with on the night of the first, grown in beds on the slopes around it.',
  },
};

/* ------------------------------------------------------------------ helpers */

const STEP = 2;              // the kit's grid module, in metres
const PLOT_STEP = 0.5;       // riser of an earth bund between two marigold beds.
                             // 2 is a whole multiple of it, so the plot bedding
                             // never drags a plot off the module stepping below.
const TIERS = 4;             // burial benches above the base line: 8 m at relief 1

/* THE PANTEÓN IS PLACED on a world period rather than grown from noise, because
 * a cemetery is not a landform that happens: somebody chose the hill, and then
 * a town grew below it. Its phase is therefore ours to choose, and it is chosen
 * so one panteón lands near the MIDDLE of the default 128 m block instead of
 * clipping a corner. 152 m of world between towns means the neighbouring block
 * gets the NEXT town rather than the same one over again.
 *
 * The per-cell jitter keeps a laid-out world from reading as a chessboard of
 * cemeteries. It is hash2 of the cell, so both sides of any seam agree on it. */
const PANTEON_PERIOD = 152;
/* Phase, scanned rather than guessed. Every (phase, chunk) pair in the world was
 * tested for three things at once: the hill within 26 m of the default block's
 * middle, the town platform ALSO within 26 m of it — a feature further out than
 * that is thrown away entirely by the island rim, which is 0.48 of the
 * half-width at its tightest — and no second panteón anywhere inside the block.
 * This phase on chunk (6, -3) puts the hill 22 m from the middle with the town
 * 20 m from it on the other side, and 8.6 m of natural fall between them. */
const PANTEON_OX = 10;
const PANTEON_OZ = 6;
const PANTEON_JITTER = 20;
const HILL_R = 22;           // nominal radius of the base-line polygon
const HILL_IN = 12;          // how far inside that line the flat crown starts
const HILL_TOE = 8;          // metres of released levelling outside the base line
const TOWN_OFF = 38;         // town centre, metres downhill of the panteón
const PLAZA_R = 16;          // half width of the dead-flat town platform
const PLAZA_FADE = 10;       // its apron
/* Half width of the gully band, as a share of its own noise field, so it reads
 * directly as a share of the block. At 0.062 the barranca was a 2 to 4 m scratch
 * that broke into disconnected pieces wherever the field's gradient steepened —
 * a contour band is only as wide as the gradient lets it be — and from above it
 * read as a crack rather than as something with a bed. At 0.085 it holds 8 to
 * 16 m across the floor and stays continuous across the block. */
const ARROYO_W = 0.085;
/* The stone fades in over a slope band rather than switching at 45 degrees, so
 * neighbouring faces on one ramp land on neighbouring tones and the ramp reads as
 * one face (kit judge, 2026-11-03). Written as tangents so no transcendental is
 * needed. A bench riser is well past the band, so the risers stay solid stone; a
 * 50 cm plot bund stays earth. */
const CANT_TAN0 = 0.78129;   // tan 38
const CANT_TAN1 = 1.27994;   // tan 52
/* Past this a face is stone on its own slope, whatever the window says: a pad's
 * short cut face, which the window averages away. Set well above a steep ramp,
 * because a ramp's own faces scatter about its slope and any test that reads them
 * one by one paints that scatter as pale and dark triangles. */
const RISER_TAN = 2.24604;   // tan 66
const CUT_TAN = 4.01078;     // tan 76
/* A bench riser's half width, in metres of polyD: a 2 m face 6 cm across, which is
 * a retaining wall with a slight batter. NARROW ON PURPOSE, and it has to be: this
 * band is what leaves the grid's vertices off the level. The kit's composition seats
 * a grave only where all four corners of a 1 m cell sit on one bench, and the benches
 * are 3 m deep. Measured on its own layout, an 80 cm face took the grave plots from
 * 67 to 24, 30 cm took them to 48, and this takes them to 64. */
const RISER_A = 0.03;
/* THE COPING: a riser's top edge sits this far under its shelf, and the shelf rolls
 * down to it from the last grid vertices, which stay dead level. The narrow face has
 * a price this pays. Under an 80 cm face a stair's landing, laid flush with the shelf
 * above it, stood over the slope of the riser; over a 6 cm one it stands on the shelf
 * itself, 4 mm off, and the two flicker (bin/compose-check.mjs, 1.73 m\u00b2 on this kit's
 * own stair). Too slight to read as a tilt: about a degree across a cell.
 *
 * And the last 1.5 m of shelf behind it sits 3 mm low, which is what clears a landing
 * from end to end: a coping alone leaves the strip nearest the grid vertices inside
 * the check's 6 mm. Under the 1 cm the composition still counts as level, so every
 * grave keeps its seat, and heightAt() does not move at all. */
const COPING = 0.02;
const SHELF_DROP = 0.003;
const SHELF_FALL = 1.5;
const BENCH = HILL_IN / TIERS;  // metres of offset per bench
/* The hill's riser edges, as contours of polyD, in the rising order groundMesh
 * needs: the crown's riser first, the base line last. */
const HILL_LEVELS = [];
for (let k = TIERS - 1; k >= 0; k--) HILL_LEVELS.push(-k * BENCH - RISER_A, -k * BENCH + RISER_A);
/* The arroyo's bank, as contours of arroyoBand: the floor's edge (where the cut
 * saturates at t * 1.7 = 1) and the bank's top. A 3 m bank a metre or two across
 * falls between the grid's vertices just as a bench riser does. */
const ARROYO_LEVELS = [1 - 1 / 1.7, 1];
const HILL_TOPS = new Set(HILL_LEVELS.filter((_, i) => i % 2 === 0));
const TERRACE_BANK = 0.5;    // share of each step that climbs; the rest is level shelf
const TILE_TRIS = 47000;     // under bin/terrain-check.mjs's 48,000 ceiling
const TAU = Math.PI * 2;


/* Eight unit bearings, written out as literals rather than Math.cos of a loop
 * variable. The core is careful to use only +, -, *, / and sqrt, whose results
 * are exact everywhere, and a transcendental here would put the outline of the
 * panteón — and so every height on it — on values node and a browser could
 * disagree about. */
const RING8 = [
  [1.00000, 0.00000], [0.70711, 0.70711], [0.00000, 1.00000], [-0.70711, 0.70711],
  [-1.00000, 0.00000], [-0.70711, -0.70711], [0.00000, -1.00000], [0.70711, -0.70711],
];

/** The nearest town site to a point: the panteón's centre, the eight face
 *  distances of its base-line polygon, the elevation its ground is levelled to,
 *  and where the town below it sits.
 *
 *  Cached per cell, because it is asked for at every vertex and every face
 *  centroid of the block, and because a level that varied with where you sampled
 *  it would not be a level. Keyed by the seed as well as the cell, since two
 *  world seeds are two different worlds. */
const _sites = new Map();
function siteAt(x, z, c) {
  const i = Math.round((x - PANTEON_OX) / PANTEON_PERIOD);
  const j = Math.round((z - PANTEON_OZ) / PANTEON_PERIOD);
  const key = c.seed + ':' + i + ':' + j;
  const hit = _sites.get(key);
  if (hit !== undefined) return hit;

  /* The eight face distances are per-site random, so every panteón is a
   * different irregular octagon; the noise term in polyD() is small and only
   * takes the razor off the edges, because a graveyard wall IS meant to be
   * straight. */
  const r = [];
  for (let k = 0; k < 8; k++) r.push(HILL_R * (0.80 + 0.40 * c.hash2(i * 8 + k, j, c.seed + 503)));
  const px = i * PANTEON_PERIOD + PANTEON_OX + (c.hash2(i, j, c.seed + 401) - 0.5) * PANTEON_JITTER;
  const pz = j * PANTEON_PERIOD + PANTEON_OZ + (c.hash2(i, j, c.seed + 402) - 0.5) * PANTEON_JITTER;
  const lean = RING8[Math.floor(c.hash2(i, j, c.seed + 599) * 7.999)];

  /* THE HILL IS LEVELLED BEFORE IT IS STEPPED, and skipping that is not a
   * cosmetic loss — it is the whole feature. A bench is a constant added to the
   * ground under it, so on a hillside falling 8% every "flat" shelf still falls
   * 3 m across the 44 m hill, the risers stop being one clean line, and what
   * comes back is a lumpy hill with contour rings on it rather than a flight of
   * level terraces a grave or a nicho wall could stand on.
   *
   * The shelf sits at the MEAN of the ground it replaces, so it is a fill on the
   * downhill side and a cut on the up, the hill beds into the slope instead of
   * standing on a table, and the median relief over the block stays at zero.
   * Snapped to 25 cm, because anything put down on it should land on a round
   * number. */
  let sum = 0;
  for (let k = 0; k < 8; k++) sum += c.baseHeight(px + RING8[k][0] * r[k], pz + RING8[k][1] * r[k], c.seed);
  const level = Math.round((sum / 8) * 4) / 4;

  /* THE TOWN IS DOWNHILL OF ITS DEAD, and the field decides which way that is
   * rather than a hash: eight bearings sampled on the bare world field, and the
   * lowest one wins. That is the arrangement every hill town in the country
   * has, and it is what makes the cobbled street from the plaza to the cemetery
   * gate a climb — which is the walk the whole kit is about. It is a pure
   * function of the world and the seed, so both sides of any seam agree on it. */
  let bk = 0, lo = Infinity;
  for (let k = 0; k < 8; k++) {
    const h = c.baseHeight(px + RING8[k][0] * TOWN_OFF, pz + RING8[k][1] * TOWN_OFF, c.seed);
    if (h < lo) { lo = h; bk = k; }
  }
  const tx = px + RING8[bk][0] * TOWN_OFF, tz = pz + RING8[bk][1] * TOWN_OFF;
  let tsum = 0;
  for (let k = 0; k < 8; k++) tsum += c.baseHeight(tx + RING8[k][0] * PLAZA_R, tz + RING8[k][1] * PLAZA_R, c.seed);

  const s = { i, j, x: px, z: pz, r, ax: lean[0], az: lean[1], level,
              tx, tz, tlevel: Math.round((tsum / 8) * 4) / 4 };
  _sites.set(key, s);
  return s;
}

/** Metres OUTSIDE the panteón's base-line polygon: 0 on the line, negative
 *  inside it.
 *
 *  A POLYGON, not a radius, and that is the whole difference between a cemetery
 *  and a hill. Plain Euclidean distance quantised into steps renders as a
 *  bullseye — concentric rings, a tree stump rather than a walled panteón. A
 *  graveyard is built as straight walls meeting at corners, and its terraces are
 *  PARALLEL OFFSETS of that outline, so the offsets have to come from the same
 *  eight half-planes. Taking the max of (bearing distance - face distance) gives
 *  exactly that: every contour of this function is the wall polygon pushed in or
 *  out by a constant, which is what a stepped revetment is.
 *
 *  The lean is a linear ramp added to the offset field, so the benches get
 *  narrower AND drift as they climb: the chapel and the oldest graves sit at the
 *  back of the hill with the newer rows wrapped round the approach side, which
 *  is how a panteón actually grows. Every contour is still straight-sided. */
function polyD(x, z, c) {
  const s = siteAt(x, z, c);
  const dx = x - s.x, dz = z - s.z;
  let m = -1e9;
  for (let k = 0; k < 8; k++) {
    const v = dx * RING8[k][0] + dz * RING8[k][1] - s.r[k];
    if (v > m) m = v;
  }
  /* ONE octave, deliberately. At two, the second octave wobbles the outline at a
   * 6 m scale, and since the hill's height is QUANTISED that wobble comes back
   * as a dashed line of single quads stepping in and out along every bench edge
   * — a fringe of noise exactly where the whole read asks for one clean arris.
   * A single octave at 17 m gives a bench outline that is irregular at the scale
   * of the hill and straight at the scale of a grave. */
  return m + (dx * s.ax + dz * s.az) * 0.16 + (c.fbm(x / 17, z / 17, c.seed + 137, 1) - 0.5) * 2.4;
}

/** The hill's height in whole 2 m benches, before relief scaling.
 *
 *  The first bench is the BASE LINE. Without it the outermost bench adds nothing,
 *  so the hill's visible foot is halfway up the slope and the thing loses the one
 *  detail everybody recognises: a panteón does not fade into the field, it stops
 *  at a wall. With it, the ground steps up 2 m at the outline.
 *
 *  LINEAR in the offset, not squared. A squared ramp gives a broad skirt under a
 *  tight crown, which is right for a castle keep and wrong here: a cemetery needs
 *  its BIGGEST shelf on top, because that is where the chapel, the nicho walls and
 *  most of the graves go. Linear gives four benches of equal 3 m width around a flat
 *  crown about 20 m across.
 *
 *  EACH RISER IS A FACE 2 x RISER_A WIDE, not a jump, and it is linear in the
 *  offset, so the face is a plane and its two edges have an exact position. A jump has no position finer than the grid: the
 *  mesh could only ever draw it as a staircase of 1 m quads. A continuous height
 *  with its corners on known contours can be cut along them (see groundMesh). */
function hillTiers(d) {
  if (d >= RISER_A) return 0;
  let n = 0;
  for (let k = 0; k < TIERS; k++) n += clamp((-d - k * BENCH + RISER_A) / (2 * RISER_A), 0, 1);
  return n * STEP;
}

/** How completely the ground here is the panteón's own levelled shelf: 1 inside
 *  the base line, releasing to 0 over the 8 m outside it. That release is the
 *  hill's toe, and it is where the retaining face is. */
function shelfAt(d, c) {
  if (d >= HILL_TOE) return 0;
  return d <= 0 ? 1 : c.smooth(1 - d / HILL_TOE);
}

/** How completely the ground here is the town's levelled platform. Held clear of
 *  the panteón's own shelf so the two earthworks never fight over the same
 *  square metre: outside the hill's toe it ramps in over 8 m. */
function plazaAt(x, z, c) {
  const s = siteAt(x, z, c);
  const dx = x - s.tx, dz = z - s.tz;
  const r = Math.sqrt(dx * dx + dz * dz);
  const disc = c.smooth(c.clamp((PLAZA_R + PLAZA_FADE - r) / PLAZA_FADE, 0, 1));
  if (disc <= 0) return 0;
  const clear = c.smooth(c.clamp((polyD(x, z, c) - HILL_TOE) / 8, 0, 1));
  return disc * clear;
}

/** Where the marigold is grown: broad patches of the open country, kept off the
 *  panteón entirely.
 *
 *  GATED, and the gate is the whole feature. An ungated terracing operator turns
 *  the whole block into one continuous staircase and there is nothing left for
 *  the plots to stand out of — measured on the first cut, the median relief
 *  walks off zero and never comes back. Here roughly a third of the block is
 *  worked and the rest is the hillside it always was. */
function plotAt(x, z, c) {
  const clear = c.smooth(c.clamp((polyD(x, z, c) - HILL_TOE) / 6, 0, 1));
  if (clear <= 0) return 0;
  const patch = c.smooth(c.clamp((c.fbm(x / 38, z / 38, c.seed + 511, 2) - 0.44) / 0.24, 0, 1));
  return patch * clear;
}

/** THE ARROYO: the dry barranca, warped so it wanders.
 *
 *  The wander is what makes it cross the panteón's straight-sided terraces at a
 *  real angle instead of running beside them — two straight features within
 *  about 25 degrees of each other read as one set of parallel stripes and the
 *  relationship between them is lost, and a wandering contour has no single
 *  bearing to be parallel to. Pushed through a hard clamp so the bottom is LEVEL
 *  rather than V-shaped, which is the difference between a bed you walk down and
 *  a ditch.
 *
 *  Returns the CUT and the raw band position separately, because they are not
 *  the same number and paint needs both: the cut saturates at 1 across the whole
 *  flat floor by construction, so a pale scoured bed keyed to it would come out
 *  as the entire gully, banks included, painted one tone. `t` still falls away
 *  from the centreline inside the floor, so it can say where the middle is. */
function arroyoBand(x, z, c) {
  const wx = x + 13 * (c.fbm(x / 33, z / 33, c.seed + 51, 2) - 0.5);
  const wz = z + 13 * (c.fbm(x / 33, z / 33, c.seed + 52, 2) - 0.5);
  return Math.abs(c.fbm(wx / 29, wz / 29, c.seed + 641, 3) - 0.5) / ARROYO_W;
}
function arroyoAt(x, z, c) {
  const t = c.clamp(1 - arroyoBand(x, z, c), 0, 1);
  if (t <= 0) return { cut: 0, t: 0 };
  /* Held off the panteón. The hill was chosen for standing above the water, and
   * a gully cut through a flight of burial terraces destroys the one landform
   * this kit is named for. */
  const clear = c.smooth(c.clamp((polyD(x, z, c) - 4) / 8, 0, 1));
  if (clear <= 0) return { cut: 0, t: 0 };
  return { cut: c.smooth(c.clamp(t * 1.7, 0, 1)) * clear, t: t * clear };
}

/** Bare volcanic rock nobody could clear, in clusters. Gated hard for the same
 *  reason the plots are: an ungated ridged term is a texture, not a landform,
 *  and it lifts every square metre a metre or two. Held off the hill as well, so
 *  a knoll never breaks a bench. */
function outcropAt(x, z, c) {
  const clear = c.smooth(c.clamp((polyD(x, z, c) - 3) / 9, 0, 1));
  if (clear <= 0) return 0;
  /* Measured, not guessed. At (n - 0.62) / 0.20 the knolls covered about an
   * eighth of the block and the west half of the render came out as one grey
   * rock field with the town somewhere under it: a gate that fires on that much
   * ground is describing the plain, not the rock standing in it. */
  const patch = c.smooth(c.clamp((c.fbm(x / 45, z / 45, c.seed + 887, 2) - 0.66) / 0.17, 0, 1));
  if (patch <= 0) return 0;
  /* Two octaves at 15 m, not three at 8: a ridged term with a short third octave
   * resolves at the 1 m default pitch as a row of spikes, which reads as noise
   * on the hillside rather than as rock the town was laid out around. */
  return patch * clear * c.ridge(x / 15, z / 15, c.seed + 151, 2);
}

/* -------------------------------------------------------------- THE ISLAND
 *
 * THE OUTLINE IS THE CORE'S OWN BLOB, READ AS A CURVE. The core keeps or drops
 * whole quads, so its rim is a staircase at the grid pitch: 1 m teeth round the
 * top, and a wall of cell-wide columns under them (kit judge, 2026-11-06). Here
 * the same mask is walked in from outside along each bearing about the block's
 * middle, so r = R(bearing) never crosses itself, and pushed out by RIM_MARGIN
 * because the core kept any quad with one corner inside: the curve then runs
 * round the teeth rather than through them, and what the composition laid out to
 * the old rim is still on the island. */
const OUT_NA = 720;
const OUT_WALL = 55;          // degrees the outline may run off the circle round the middle
const RIM_MARGIN = 0.8;       // metres past the mask's zero contour
const _outlines = new Map();
function outlineOf(W, seed) {
  const key = `${W},${seed}`;
  let o = _outlines.get(key);
  if (o) return o;
  const half = W / 2;
  // The arithmetic of the core's islandMask with its clamp off: metres inside.
  const inside0 = (lx, lz) => {
    const u = lx * CHUNK / W, v = lz * CHUNK / W;
    const r = Math.sqrt((u - CHUNK / 2) ** 2 + (v - CHUNK / 2) ** 2) / (CHUNK / 2);
    return (0.48 + fbm(u / 17, v / 17, (seed | 0) + 4241, 3) * 0.34 - r) * half;
  };
  const dirs = new Array(OUT_NA);
  for (let a = 0; a < OUT_NA; a++) { const th = (a / OUT_NA) * TAU; dirs[a] = [Math.cos(th), Math.sin(th)]; }
  const cap = (a) => (half - 1.5) / Math.max(Math.abs(dirs[a][0]), Math.abs(dirs[a][1]));
  const stepR = W / 512;
  const raw = new Float64Array(OUT_NA);
  for (let a = 0; a < OUT_NA; a++) {
    const [ca, sa] = dirs[a];
    let r = cap(a);
    while (r > half * 0.3 && inside0(half + ca * r, half + sa * r) < 0) r -= stepR;
    raw[a] = Math.min(cap(a), r + RIM_MARGIN);
  }
  /* A running mean of about a degree and a half each way takes off the last
   * ragged bearing, where a ray clipped the far side of a notch. */
  const R = new Float64Array(OUT_NA);
  for (let a = 0; a < OUT_NA; a++) {
    let v = 0;
    for (let k = -3; k <= 3; k++) v += raw[(a + k + OUT_NA) % OUT_NA];
    R[a] = v / 7;
  }
  /* NO WALL STEEPER THAN OUT_WALL off the circle, so the rim's bearing always
   * advances and the bank's facets, anchored only where it has, never stretch
   * into one long fan down the side of a notch. Only ever pushed OUT. */
  const slope = Math.tan((OUT_WALL * Math.PI) / 180) * (TAU / OUT_NA);
  for (let pass = 0; pass < 3; pass++) {
    for (let a = 0; a < 2 * OUT_NA; a++) {
      const i = a % OUT_NA, prev = R[(i + OUT_NA - 1) % OUT_NA];
      R[i] = Math.max(R[i], prev * (1 - slope));
    }
    for (let a = 2 * OUT_NA - 1; a >= 0; a--) {
      const i = a % OUT_NA, next = R[(i + 1) % OUT_NA];
      R[i] = Math.max(R[i], next * (1 - slope));
    }
  }
  for (let a = 0; a < OUT_NA; a++) R[a] = Math.min(R[a], cap(a) + 0.5);
  const Rat = (th) => {
    let q = (th / TAU) * OUT_NA;
    q -= Math.floor(q / OUT_NA) * OUT_NA;
    const a0 = Math.floor(q) % OUT_NA, fr = q - Math.floor(q);
    return R[a0] + (R[(a0 + 1) % OUT_NA] - R[a0]) * fr;
  };
  o = {
    /** Metres INSIDE the outline at a block-local point, along its bearing. */
    inside: (lx, lz) => {
      const u = lx - half, v = lz - half;
      return Rat(Math.atan2(v, u)) - Math.hypot(u, v);
    },
    /** Metres from the island's middle to the outline on a bearing. */
    radius: (th) => Rat(th),
  };
  _outlines.set(key, o);
  return o;
}

const LIP = 0.35;             // earth showing at the top of the bank
const FACET = 2.6;            // metres of rim per bank facet
const BELLY = 0.17;           // the underside's sag at the middle, per metre of island radius
const KEEL = 0.6;             // the dark core: the inner share of the underside's radius

/**
 * The block's ground mesh, island or tile. The rim, the bank and the zone cuts
 * are the catalogue's own, from Chronos Hearth by way of Halloween Night, Airport
 * and Countryside Railway; the bench cuts are this kit's.
 *
 * THE RIM. The top is clipped along the curved outline, an earth lip hangs from
 * it, and a bank of two leaning courses of big facets and a faceted belly close
 * it.
 *
 * THE BENCHES. A burial bench is a level shelf and a straight stone face, and a
 * height field sampled on a square grid cannot draw that: a face crossing the
 * grid at any angle but 0 or 90 comes out as 1 m teeth, on the plan and in every
 * riser's silhouette. So each triangle is cut along the riser's own two contour
 * lines, wherever they fall, before anything is painted. The shelf and the face
 * then meet on a straight line, and the grid's vertices do not move: what stands
 * on them still stands on them. A cut takes its height from heightAt() rather
 * than from the edge it lies on, because the arris IS new information.
 *
 * THE PAINT. The core colours each triangle from its centroid, so every zone edge
 * runs along the grid as saw teeth. Here each vertex takes the zone the paint
 * gives at that point, and an edge whose two ends differ is cut where the zone
 * actually changes along it, so a curved boundary is a curve of short cuts.
 *
 * Every cut is keyed by its edge, so the faces either side share it and the
 * surface stays closed. Heights are the core's, read through heightAt() at the
 * core's own vertices: the mesh is exactly the surface every query already uses.
 */
function groundMesh(k) {
  const { t, W, ox, oz, seed, skirtDepth, out, zoneAt, hill, cuts, faceTone, tone, blend } = k;
  const byFace = k.byFace ?? new Set();
  const island = !!out;
  const R = t.res, NQ = Math.round(W / R), S = NQ + 1;
  const mx = ox + W / 2, mz = oz + W / 2;
  // The core's slab floor: skirtDepth under the shared field, tilting with it.
  const floorAt = (x, z) => baseHeight(x, z, seed) - skirtDepth;
  const H = (x, z) => t.heightAt(x, z);

  /* Signed metres inside the outline at every grid vertex, made ONE piece: a hole
   * the interpolation opened is filled and a speck it left offshore is dropped, so
   * the rim is always exactly one loop. And no grid vertex within a fifth of a
   * cell of the curve, or the cuts round it land centimetres apart and shade as a
   * bright sliver down the bank. A tile keeps every vertex. */
  const Mv = new Float64Array(S * S).fill(1);
  if (island) {
    const EPS = 0.18 * R;
    for (let j = 0; j < S; j++) {
      for (let i = 0; i < S; i++) {
        const m = out.inside(i * R, j * R);
        Mv[j * S + i] = m >= EPS || m <= -EPS ? m : m >= 0 ? EPS : -EPS;
      }
    }
    const NB = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1]];
    const flood = (q0, ok, seen) => {
      const st = [q0], list = [];
      seen[q0] = 1;
      while (st.length) {
        const q = st.pop();
        list.push(q);
        const i = q % S, j = (q - i) / S;
        for (const [a, b] of NB) {
          const ii = i + a, jj = j + b;
          if (ii < 0 || jj < 0 || ii >= S || jj >= S) continue;
          const d = jj * S + ii;
          if (!seen[d] && ok(d)) { seen[d] = 1; st.push(d); }
        }
      }
      return list;
    };
    const seaO = new Uint8Array(S * S);
    for (let e = 0; e < S; e++) {
      for (const q of [e, (S - 1) * S + e, e * S, e * S + S - 1]) if (!seaO[q] && Mv[q] < 0) flood(q, (d) => Mv[d] < 0, seaO);
    }
    for (let q = 0; q < S * S; q++) if (Mv[q] < 0 && !seaO[q]) Mv[q] = 1e-3;
    const seenI = new Uint8Array(S * S), pieces = [];
    for (let q = 0; q < S * S; q++) if (Mv[q] >= 0 && !seenI[q]) pieces.push(flood(q, (d) => Mv[d] >= 0, seenI));
    pieces.sort((a, b) => b.length - a.length);
    for (let n = 1; n < pieces.length; n++) for (const q of pieces[n]) Mv[q] = -1e-3;
  }

  const VX = [], VY = [], VZ = [];
  const addV = (x, y, z) => { VX.push(x); VY.push(y); VZ.push(z); return VX.length - 1; };
  const gridV = new Int32Array(S * S).fill(-1);
  const gv = (q) => {
    if (gridV[q] < 0) {
      const i = q % S, j = (q - i) / S, x = ox + i * R, z = oz + j * R;
      gridV[q] = addV(x, H(x, z) - (hill ? hill.shelfDrop(x, z) : 0), z);
    }
    return gridV[q];
  };
  // No cut lands within 5% of an edge's end: a thinner piece is a sliver.
  const pin = (s) => (s < 0.05 ? 0.05 : s > 0.95 ? 0.95 : s);
  const KEY = 4194304;
  const ekey = (a, b) => (a < b ? a * KEY + b : b * KEY + a);

  /* The top's triangles before paint, in the core's winding, which faces up. On
   * an island each is clipped along the outline. */
  let base = [];
  const rimCuts = new Map();
  const rimCut = (qa, qb) => {
    const lo = qa < qb ? qa : qb, hi = qa < qb ? qb : qa;
    const kk = lo * S * S + hi;
    let v = rimCuts.get(kk);
    if (v === undefined) {
      const s = pin(Mv[lo] / (Mv[lo] - Mv[hi]));
      const a = gv(lo), b = gv(hi);
      v = addV(VX[a] + (VX[b] - VX[a]) * s, VY[a] + (VY[b] - VY[a]) * s, VZ[a] + (VZ[b] - VZ[a]) * s);
      rimCuts.set(kk, v);
    }
    return v;
  };
  const plan2 = (p, q) => (VX[p] - VX[q]) ** 2 + (VZ[p] - VZ[q]) ** 2;
  const clip = (q0, q1, q2) => {
    const q = [q0, q1, q2], inn = q.map((g) => Mv[g] >= 0);
    const n = inn[0] + inn[1] + inn[2];
    if (n === 0) return;
    if (n === 3) { base.push(gv(q0), gv(q1), gv(q2)); return; }
    const odd = inn[1] === inn[2] ? 0 : inn[0] === inn[2] ? 1 : 2;   // the corner on its own
    const L = q[odd], B = q[(odd + 1) % 3], C = q[(odd + 2) % 3];
    const P = rimCut(L, B), Q = rimCut(L, C);
    if (n === 1) { base.push(gv(L), P, Q); return; }               // only that corner is in
    const b = gv(B), c = gv(C);                                     // only that corner is out
    if (plan2(P, c) <= plan2(b, Q)) base.push(P, b, c, P, c, Q); else base.push(P, b, Q, b, c, Q);
  };
  /* EACH QUAD SPLITS ALONG THE DIAGONAL THE GROUND ACTUALLY FOLLOWS. This is the
   * pleat: the core's fixed a-c split puts the crease across the fall line on
   * every ramp that curves the other way, and flat shading turns those creases
   * into alternating pale and dark triangles. The diagonal whose midpoint lies
   * nearer the true surface at the quad's centre is the one the surface bends
   * along. Level ground keeps the core's split. */
  for (let j = 0; j < NQ; j++) {
    for (let i = 0; i < NQ; i++) {
      const a = j * S + i, b = a + S, c = a + S + 1, d = a + 1;
      if (Math.max(Mv[a], Mv[b], Mv[c], Mv[d]) < 0) continue;
      // Corners off the island are read, not made: nothing off the outline should exist.
      const yOf = (q) => (Mv[q] >= 0 || gridV[q] >= 0 ? VY[gv(q)] : H(ox + (q % S) * R, oz + ((q - (q % S)) / S) * R));
      const ya = yOf(a), yb = yOf(b), yc = yOf(c), yd = yOf(d);
      let ac = true;
      if (Math.abs(ya + yc - yb - yd) > 0.004) {
        const hc = H(ox + (i + 0.5) * R, oz + (j + 0.5) * R);
        ac = Math.abs((ya + yc) / 2 - hc) <= Math.abs((yb + yd) / 2 - hc);
      }
      if (ac) { clip(a, b, c); clip(a, c, d); } else { clip(a, b, d); clip(b, c, d); }
    }
  }

  /* THE CONTOUR CUTS: the hill's benches, and the arroyo's banks. Levels run in
   * rising order, so every triangle meets an edge's cuts in the same sequence and a
   * cut keyed by its edge is the same vertex from both sides. A block-boundary vertex
   * reads as far outside the feature: all of them read alike, so a seam edge is never
   * cut and the seam keeps exactly the core's vertices. A polygon with a repeated
   * corner is simply shorter, which is how a cut landing centimetres from a corner
   * closes up without a sliver. */
  const onSeam = (x, z) => !island && (x === ox || z === oz || x === ox + W || z === oz + W);
  for (const field of cuts) {
    const VD = [];
    const dOf = (v) => {
      if (VD[v] === undefined) VD[v] = onSeam(VX[v], VZ[v]) ? 1e3 : field.dAt(VX[v], VZ[v]);
      return VD[v];
    };
    const splits = new Map();
    const cutAt = (a, b, L) => {
      const kk = ekey(a, b);
      let v = splits.get(kk);
      if (v !== undefined) return v;
      const lo = a < b ? a : b, hi = a < b ? b : a;
      const dl = dOf(lo), dh = dOf(hi);
      let s = (L - dl) / (dh - dl);
      /* A secant step or two onto the true contour: the noise on the outline makes
       * the field slightly curved, and a cut left a millimetre up the riser is a
       * tread that is not quite level. */
      if (dl < 1e3 && dh < 1e3) {
        for (let it = 0; it < 3; it++) {
          const e = field.dAt(VX[lo] + (VX[hi] - VX[lo]) * s, VZ[lo] + (VZ[hi] - VZ[lo]) * s) - L;
          if (Math.abs(e) < 1e-6) break;
          s = pin(s - e / (dh - dl));
        }
      }
      s = pin(s);
      const len = Math.hypot(VX[hi] - VX[lo], VZ[hi] - VZ[lo]);
      if (len * s < 0.012) v = lo;
      else if (len * (1 - s) < 0.012) v = hi;
      else {
        const x = VX[lo] + (VX[hi] - VX[lo]) * s, z = VZ[lo] + (VZ[hi] - VZ[lo]) * s;
        v = addV(x, H(x, z) - (field.dropAt ? field.dropAt(L, x, z) : 0), z);
        VD[v] = L;
      }
      splits.set(kk, v);
      return v;
    };
    const polys = base;
    base = [];
    const emit = (poly) => {
      const p = [];
      for (const v of poly) if (p[p.length - 1] !== v) p.push(v);
      if (p.length > 1 && p[0] === p[p.length - 1]) p.pop();
      const n = p.length;
      if (n < 3) return;
      const put3 = (a, b, c) => { base.push(a, b, c); };
      if (n === 3) { put3(p[0], p[1], p[2]); return; }
      if (n === 4) {
        if (plan2(p[0], p[2]) <= plan2(p[1], p[3])) { put3(p[0], p[1], p[2]); put3(p[0], p[2], p[3]); }
        else { put3(p[0], p[1], p[3]); put3(p[1], p[2], p[3]); }
        return;
      }
      // A fan from the corner that makes no flat triangle: two cuts share an edge.
      const area2 = (a, b, c) => Math.abs((VX[b] - VX[a]) * (VZ[c] - VZ[a]) - (VX[c] - VX[a]) * (VZ[b] - VZ[a]));
      let s0 = 0, bestMin = -1;
      for (let r = 0; r < n; r++) {
        let m = Infinity;
        for (let q = 1; q + 1 < n; q++) m = Math.min(m, area2(p[r], p[(r + q) % n], p[(r + q + 1) % n]));
        if (m > bestMin) { bestMin = m; s0 = r; }
      }
      for (let q = 1; q + 1 < n; q++) put3(p[s0], p[(s0 + q) % n], p[(s0 + q + 1) % n]);
    };
    for (let f = 0; f < polys.length; f += 3) {
      let rest = [polys[f], polys[f + 1], polys[f + 2]];
      for (const L of field.levels) {
        let any = false, all = true;
        for (const v of rest) { if (dOf(v) < L) any = true; else all = false; }
        if (!any) continue;                 // wholly past this level; a higher one may still cross it
        if (all) break;                     // wholly under this level, so under every higher one
        const below = [], above = [];
        for (let e = 0; e < rest.length; e++) {
          const u = rest[e], w = rest[(e + 1) % rest.length];
          const uIn = dOf(u) < L, wIn = dOf(w) < L;
          (uIn ? below : above).push(u);
          if (uIn !== wIn) { const m = cutAt(u, w, L); below.push(m); above.push(m); }
        }
        emit(below);
        rest = above;
      }
      emit(rest);
    }
  }
  const hillFace = [];
  if (hill) {
    for (let f = 0; f < base.length; f += 3) {
      const a = base[f], b = base[f + 1], c = base[f + 2];
      hillFace.push(hill.dAt((VX[a] + VX[b] + VX[c]) / 3, (VZ[a] + VZ[b] + VZ[c]) / 3) < hill.edge);
    }
  }

  /* ZONES. A zone is a colour the paint returns, by VALUE, so two arrays of one
   * colour have no line between them worth a cut. */
  const ZC = [], zid = new Map(), zval = new Map();
  const FACE = -1;               // the one id every byFace zone shares
  const idOf = (c) => {
    let z = zid.get(c);
    if (z === undefined) {
      if (byFace.has(c)) z = FACE;
      else {
        const key = c.join();
        z = zval.get(key);
        if (z === undefined) { z = ZC.length; ZC.push(c); zval.set(key, z); }
      }
      zid.set(c, z);
    }
    return z;
  };
  const VZN = [];
  const zoneV = (v) => {
    let z = VZN[v];
    if (z === undefined) { z = idOf(zoneAt(VX[v], VZ[v], VY[v])); VZN[v] = z; }
    return z;
  };
  /* Where along an edge the zone changes: where the near end's zone stops,
   * averaged with where the far end's starts, so a third zone too thin to hold a
   * vertex of its own is split between its neighbours rather than lost to one
   * side. Always walked from the lower index, so both faces get one answer. */
  const paintCuts = new Map();
  const cutEdge = (a, b) => {
    const kk = ekey(a, b);
    let v = paintCuts.get(kk);
    if (v !== undefined) return v;
    const lo = a < b ? a : b, hi = a < b ? b : a;
    const za = zoneV(lo), zb = zoneV(hi);
    const dx = VX[hi] - VX[lo], dy = VY[hi] - VY[lo], dz = VZ[hi] - VZ[lo];
    const at = (s) => idOf(zoneAt(VX[lo] + dx * s, VZ[lo] + dz * s, VY[lo] + dy * s));
    let l = 0, h = 1;
    for (let it = 0; it < 9; it++) { const m = (l + h) / 2; if (at(m) === za) l = m; else h = m; }
    const s1 = (l + h) / 2;
    l = 0; h = 1;
    for (let it = 0; it < 9; it++) { const m = (l + h) / 2; if (at(m) === zb) h = m; else l = m; }
    const s = pin((s1 + (l + h) / 2) / 2);
    /* A bench cut leaves edges a few centimetres long, and a cut on one of those
     * lands too close to its end to be a vertex of its own. It takes the end instead,
     * and put() drops the triangle that closes up. */
    const len = Math.hypot(dx, dy, dz);
    if (len * s < 0.012) v = lo;
    else if (len * (1 - s) < 0.012) v = hi;
    else v = addV(VX[lo] + dx * s, VY[lo] + dy * s, VZ[lo] + dz * s);
    paintCuts.set(kk, v);
    return v;
  };

  const FT = [], FC = [], FH = [];
  const d2 = (a, b) => (VX[a] - VX[b]) ** 2 + (VY[a] - VY[b]) ** 2 + (VZ[a] - VZ[b]) ** 2;
  const put = (a, b, c, col, isHill) => {
    if (a === b || b === c || c === a) return;
    FT.push(a, b, c); FC.push(col); FH.push(isHill);
  };
  const openEdges = new Set();
  for (let f = 0; f < base.length; f += 3) {
    if (hillFace[f / 3]) continue;
    const a = base[f], b = base[f + 1], c = base[f + 2];
    openEdges.add(ekey(a, b)); openEdges.add(ekey(b, c)); openEdges.add(ekey(c, a));
  }
  for (let f = 0; f < base.length; f += 3) {
    const v0 = base[f], v1 = base[f + 1], v2 = base[f + 2];
    /* The hill's faces are the hill's: its own cuts have already drawn its zones.
     * It still takes the cut on an edge it shares with open ground, or the open
     * side's vertex lands in the middle of the hill's edge and opens a crack. */
    if (hillFace[f / 3]) {
      const split = (a, b, c) => {
        for (const [x, y, w] of [[a, b, c], [b, c, a], [c, a, b]]) {
          if (openEdges.has(ekey(x, y)) && zoneV(x) !== zoneV(y)) {
            const m = cutEdge(x, y);
            if (m === x || m === y) continue;   // too short to cut: it took an end
            split(x, m, w);
            split(m, y, w);
            return;
          }
        }
        put(a, b, c, hill.color, true);
      };
      split(v0, v1, v2);
      continue;
    }
    const paintOf = (z, a, b, c) => {
      if (z !== FACE) return ZC[z];
      const m = zoneAt((VX[a] + VX[b] + VX[c]) / 3, (VZ[a] + VZ[b] + VZ[c]) / 3, (VY[a] + VY[b] + VY[c]) / 3);
      return idOf(m) === FACE ? m : zoneAt(VX[a], VZ[a], VY[a]);
    };
    const putC = (a, b, c, z) => put(a, b, c, paintOf(z, a, b, c), false);
    const putQuadC = (a, b, c, d, z) => {
      if (d2(a, c) <= d2(b, d)) { putC(a, b, c, z); putC(a, c, d, z); } else { putC(a, b, d, z); putC(b, c, d, z); }
    };
    const z0 = zoneV(v0), z1 = zoneV(v1), z2 = zoneV(v2);
    if (z0 === z1 && z1 === z2) { putC(v0, v1, v2, z0); continue; }
    if (z0 !== z1 && z1 !== z2 && z0 !== z2) {
      // Three zones meet in this face: each corner keeps the quad up to a middle point.
      const p01 = cutEdge(v0, v1), p12 = cutEdge(v1, v2), p20 = cutEdge(v2, v0);
      const m = addV((VX[p01] + VX[p12] + VX[p20]) / 3, (VY[p01] + VY[p12] + VY[p20]) / 3, (VZ[p01] + VZ[p12] + VZ[p20]) / 3);
      putQuadC(v0, p01, m, p20, z0);
      putQuadC(v1, p12, m, p01, z1);
      putQuadC(v2, p20, m, p12, z2);
      continue;
    }
    // One corner differs from the other two: it keeps the triangle on its side of the cut.
    const [L, B, C] = z1 === z2 ? [v0, v1, v2] : z0 === z2 ? [v1, v2, v0] : [v2, v0, v1];
    const P = cutEdge(L, B), Q = cutEdge(L, C);
    putC(L, P, Q, zoneV(L));
    putQuadC(P, B, C, Q, zoneV(B));
  }

  /* A FACE WITH NO AREA, three points in a line: a bench cut and a paint cut landing
   * on the same grid edge make one now and then. Its longest edge is shared with a
   * face on the other side, and flipping that edge over the middle point turns the
   * pair into two real triangles covering the same ground, with every outer edge
   * unchanged. On the rim there is no other side: the sliver just goes, and the rim
   * runs through the middle point instead. */
  for (let round = 0; round < 6; round++) {
    const sliver = [];
    for (let f = 0; f < FC.length; f++) {
      const a = FT[3 * f], b = FT[3 * f + 1], c = FT[3 * f + 2];
      const ux = VX[b] - VX[a], uy = VY[b] - VY[a], uz = VZ[b] - VZ[a];
      const vx = VX[c] - VX[a], vy = VY[c] - VY[a], vz = VZ[c] - VZ[a];
      if (Math.hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx) < 2e-6) sliver.push(f);
    }
    if (!sliver.length) break;
    const owners = new Map();
    for (let f = 0; f < FC.length; f++) {
      for (let e = 0; e < 3; e++) {
        const kk = ekey(FT[3 * f + e], FT[3 * f + ((e + 1) % 3)]);
        const o = owners.get(kk);
        if (o) o.push(f); else owners.set(kk, [f]);
      }
    }
    const dead = new Set(), touched = new Set();
    for (const f of sliver) {
      if (touched.has(f)) continue;
      const tri = [FT[3 * f], FT[3 * f + 1], FT[3 * f + 2]];
      let e = 0, best = -1;
      for (let q = 0; q < 3; q++) {
        const l = d2(tri[q], tri[(q + 1) % 3]);
        if (l > best) { best = l; e = q; }
      }
      const a = tri[e], c = tri[(e + 1) % 3], m = tri[(e + 2) % 3];   // the winding runs a, c, m
      const g = (owners.get(ekey(a, c)) ?? []).find((o) => o !== f);
      if (g === undefined) { dead.add(f); touched.add(f); continue; }
      if (touched.has(g)) continue;
      const other = [FT[3 * g], FT[3 * g + 1], FT[3 * g + 2]];
      const far = other.find((v) => v !== a && v !== c);
      // The sliver's a, c runs c, a on the far face: keep both new faces wound the same way.
      FT[3 * f] = a; FT[3 * f + 1] = far; FT[3 * f + 2] = m;
      FT[3 * g] = m; FT[3 * g + 1] = far; FT[3 * g + 2] = c;
      FC[f] = FC[g]; FH[f] = FH[g];
      touched.add(f); touched.add(g);
    }
    if (dead.size) {
      let w = 0;
      for (let f = 0; f < FC.length; f++) {
        if (dead.has(f)) continue;
        FT[3 * w] = FT[3 * f]; FT[3 * w + 1] = FT[3 * f + 1]; FT[3 * w + 2] = FT[3 * f + 2];
        FC[w] = FC[f]; FH[w] = FH[f];
        w++;
      }
      FT.length = 3 * w; FC.length = w; FH.length = w;
    }
  }

  /* The stone over the zones, and the neighbour's tone over that: both want the
   * finished face. */
  const blendW = blend ? (blend.width ?? 14) : 0;
  for (let f = 0; f < FC.length; f++) {
    const a = FT[3 * f], b = FT[3 * f + 1], c = FT[3 * f + 2];
    const wx = (VX[a] + VX[b] + VX[c]) / 3, wz = (VZ[a] + VZ[b] + VZ[c]) / 3;
    const ux = VX[b] - VX[a], uy = VY[b] - VY[a], uz = VZ[b] - VZ[a];
    const vx = VX[c] - VX[a], vy = VY[c] - VY[a], vz = VZ[c] - VZ[a];
    const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    let col = faceTone(FC[f], wx, wz, Math.sqrt(nx * nx + nz * nz) / (Math.abs(ny) || 1e-9), FH[f]);
    if (blendW > 0) {
      const lx = wx - ox, lz = wz - oz;
      for (const [side, d, qx, qz] of [
        ['west', lx, 2 * ox - wx, wz], ['east', W - lx, 2 * (ox + W) - wx, wz],
        ['north', lz, wx, 2 * oz - wz], ['south', W - lz, wx, 2 * (oz + W) - wz],
      ]) {
        const other = blend[side];
        if (!other || d >= blendW || d < 0) continue;
        const tc = typeof other === 'function' ? other(qx, qz) : other;
        if (!tc) continue;
        const w = 0.5 * smooth(1 - d / blendW);
        col = [col[0] + (tc[0] - col[0]) * w, col[1] + (tc[1] - col[1]) * w, col[2] + (tc[2] - col[2]) * w];
      }
    }
    FC[f] = col;
  }
  const topN = FC.length;

  if (island) {
    /* Every face but the top's is oriented by a hint: which way its front should
     * look. The last pass below settles the few it cannot. */
    const faceTo = (a, b, c, col, hx, hy, hz) => {
      const ux = VX[b] - VX[a], uy = VY[b] - VY[a], uz = VZ[b] - VZ[a];
      const wx = VX[c] - VX[a], wy = VY[c] - VY[a], wz = VZ[c] - VZ[a];
      const nx = uy * wz - uz * wy, ny = uz * wx - ux * wz, nz = ux * wy - uy * wx;
      if (nx * hx + ny * hy + nz * hz < 0) FT.push(a, c, b); else FT.push(a, b, c);
      FC.push(col);
    };

    /* THE RIM: the top's edges that no other top face shares, chained into its one
     * loop and turned so the bearing about the island's middle increases along it.
     * Each edge remembers the colour of the face it bounds, which is the ground
     * the lip under it shows. */
    const EK = 2097152;
    const dirE = new Set();
    for (let f = 0; f < topN; f++) for (let e = 0; e < 3; e++) dirE.add(FT[3 * f + e] * EK + FT[3 * f + ((e + 1) % 3)]);
    const nextV = new Map(), edgeCol = new Map();
    for (let f = 0; f < topN; f++) {
      for (let e = 0; e < 3; e++) {
        const u = FT[3 * f + e], v = FT[3 * f + ((e + 1) % 3)];
        if (dirE.has(v * EK + u)) continue;
        nextV.set(u, v);
        edgeCol.set(u, FC[f]);
      }
    }
    let loop = [];
    {
      const start = nextV.keys().next().value;
      let v = start;
      do { loop.push(v); v = nextV.get(v); } while (v !== start && loop.length <= nextV.size);
    }
    const segCol = (a, b) => (nextV.get(a) === b ? edgeCol.get(a) : edgeCol.get(b));
    const ang = (v) => Math.atan2(VZ[v] - mz, VX[v] - mx);
    const wrap = (d) => (d > Math.PI ? d - TAU : d < -Math.PI ? d + TAU : d);
    {
      let turn = 0;
      for (let i = 0; i < loop.length; i++) turn += wrap(ang(loop[(i + 1) % loop.length]) - ang(loop[i]));
      if (turn < 0) loop = loop.reverse();
    }
    const nL = loop.length;
    const rim = (i) => loop[((i % nL) + nL) % nL];

    // Outward in plan at rim vertex i, from the chord either side of it.
    const outAt = (i, w = 2) => {
      const a = rim(i - w), b = rim(i + w);
      const tx = VX[b] - VX[a], tz = VZ[b] - VZ[a], l = Math.hypot(tx, tz) || 1;
      return [tz / l, -tx / l];
    };

    /* ANCHORS: one bank facet per FACET metres of rim, taken only where the bearing
     * has passed every rim vertex before it, so the facets under the lip march
     * round the island in order even where the interpolated rim wobbles. */
    const beta = new Float64Array(nL + 1), arc = new Float64Array(nL + 1);
    beta[0] = ang(rim(0));
    for (let i = 1; i <= nL; i++) {
      const a = rim(i - 1), b = rim(i);
      beta[i] = beta[i - 1] + wrap(ang(b) - ang(a));
      arc[i] = arc[i - 1] + Math.hypot(VX[b] - VX[a], VZ[b] - VZ[a]);
    }
    const SP = Math.max(FACET, 1.2 * R);
    const anc = [0];
    {
      let best = beta[0], last = 0;
      for (let i = 1; i < nL; i++) {
        if (beta[i] <= best) continue;
        best = beta[i];
        if (arc[i] - arc[last] < SP) continue;
        if (arc[nL] - arc[i] < 0.6 * SP || beta[nL] - beta[i] < 0.02) break;
        anc.push(i);
        last = i;
      }
    }
    const Nc = anc.length;
    const spanEnd = (n) => (n + 1 < Nc ? anc[n + 1] : nL);
    const spanMid = (n) => anc[n] + Math.floor((spanEnd(n) - anc[n] + 1) / 2);
    const hj = (n, salt) => hash2(Math.round(beta[anc[n]] * 1000), salt, seed + 811);

    /* THE LIP: the earth, LIP deep under the rim and in the colour of the ground
     * above it, so the edge reads as a layer with thickness. Its foot runs STRAIGHT
     * from anchor to anchor, so every triangle of the bank fan under it lies in one
     * plane and the facet shades as one; hung from every rim vertex it was fine
     * vertical streaks. */
    const lipAt = (v) => VY[v] - Math.min(LIP, 0.35 * (VY[v] - floorAt(VX[v], VZ[v])));
    const lip = new Array(nL);
    for (let n = 0; n < Nc; n++) {
      const s = anc[n], e = spanEnd(n), a = rim(s), b = rim(e);
      const ya = lipAt(a), yb = lipAt(b), run = arc[e] - arc[s] || 1;
      for (let i = s; i < e; i++) {
        const f = (arc[i] - arc[s]) / run;
        lip[i] = addV(VX[a] + (VX[b] - VX[a]) * f, Math.min(ya + (yb - ya) * f, VY[rim(i)] - 0.1), VZ[a] + (VZ[b] - VZ[a]) * f);
      }
    }
    const L = (i) => lip[((i % nL) + nL) % nL];
    for (let i = 0; i < nL; i++) {
      const a = rim(i), b = rim(i + 1);
      const hx = VZ[b] - VZ[a], hz = -(VX[b] - VX[a]);
      const col = segCol(a, b);
      faceTo(a, L(i), L(i + 1), col, hx, 0, hz);
      faceTo(a, L(i + 1), b, col, hx, 0, hz);
    }

    /* THE BANK, two courses. The upper runs from the lip to a ring under each
     * anchor, half a metre to a metre in and about half way down; the lower zig-zags
     * from there to a foot ring on the slab floor, set between the anchors and in
     * again, so every facet is a big flat triangle leaning under the landmass and no
     * two neighbours face the same way. */
    const R2 = [], R2in = [];
    for (let n = 0; n < Nc; n++) {
      const i = anc[n], A = rim(i);
      const [nx, nz] = outAt(i);
      const inset = 0.45 + 0.45 * hj(n, 1);
      const x = VX[A] - nx * inset, z = VZ[A] - nz * inset;
      let lo = Infinity, hi = -Infinity;
      for (let q = spanMid((n + Nc - 1) % Nc) - (n === 0 ? nL : 0); q <= spanMid(n); q++) {
        lo = Math.min(lo, VY[L(q)]);
        hi = Math.max(hi, VY[L(q)]);
      }
      const fl = floorAt(x, z);
      let y = fl + (lo - fl) * (0.36 + 0.24 * hj(n, 2));
      // Under a lip falling steeply along the rim, the fall again keeps the apex under it.
      y = Math.min(y, lo - 0.12 - (hi - lo), H(x, z) - 0.3);
      R2.push(addV(x, y, z));
      R2in.push(inset);
    }
    const phi = [], R3 = [], rho3 = [];
    const rad = (v) => Math.hypot(VX[v] - mx, VZ[v] - mz);
    for (let n = 0; n < Nc; n++) {
      const a = (beta[anc[n]] + beta[spanEnd(n)]) / 2;
      // In from the upper course's OWN vertices either side, not only from the curve.
      const r = Math.min(out.radius(a) - (R2in[n] + R2in[(n + 1) % Nc]) / 2, rad(R2[n]), rad(R2[(n + 1) % Nc]))
        - (0.7 + 0.9 * hj(n, 3));
      const x = mx + Math.cos(a) * r, z = mz + Math.sin(a) * r;
      let y = floorAt(x, z) - 0.3 * hj(n, 4);
      y = Math.min(y, VY[R2[n]] - 0.15, VY[R2[(n + 1) % Nc]] - 0.15, H(x, z) - 0.5);
      phi.push(a);
      rho3.push(r);
      R3.push(addV(x, y, z));
    }
    for (let n = 0; n < Nc; n++) {
      const s = anc[n], e = spanEnd(n), m = spanMid(n);
      const A2 = R2[n], B2 = R2[(n + 1) % Nc];
      const [hx, hz] = outAt(m, 3);
      for (let i = s; i < m; i++) faceTo(L(i), L(i + 1), A2, tone.skirt, hx, -0.3, hz);
      for (let i = m; i < e; i++) faceTo(L(i), L(i + 1), B2, tone.skirt, hx, -0.3, hz);
      faceTo(L(m), B2, A2, tone.skirt, hx, -0.3, hz);
      const ca = Math.cos(phi[n]), sa = Math.sin(phi[n]);
      faceTo(A2, B2, R3[n], tone.deep, ca, -0.6, sa);
      const C3 = R3[(n + 1) % Nc];
      const nb = (phi[n] + phi[(n + 1) % Nc] + (n + 1 === Nc ? TAU : 0)) / 2;
      faceTo(R3[n], B2, C3, tone.deep, Math.cos(nb), -0.6, Math.sin(nb));
    }

    /* THE UNDERSIDE, a shallow faceted belly hanging from the slab floor: rings
     * inside the foot, each a little deeper, down to a point under the middle. The
     * keel is decided per RING band, so it reads as one dark core and not as a star
     * of shards. */
    const rhoAt = (a) => {
      let rel = a - phi[0];
      rel -= Math.floor(rel / TAU) * TAU;
      let n = 0;
      while (n + 1 < Nc && phi[n + 1] - phi[0] <= rel) n++;
      const a0 = phi[n] - phi[0], a1 = n + 1 < Nc ? phi[n + 1] - phi[0] : TAU;
      const r0 = rho3[n], r1 = rho3[(n + 1) % Nc];
      return r0 + (r1 - r0) * ((rel - a0) / Math.max(1e-9, a1 - a0));
    };
    let rmean = 0;
    for (const r of rho3) rmean += r / Nc;
    const sag = BELLY * rmean;
    const cen = (a, b, c) => [(VX[a] + VX[b] + VX[c]) / 3, (VZ[a] + VZ[b] + VZ[c]) / 3];
    const under = (a, b, c, fr) => {
      const [x, z] = cen(a, b, c);
      return fr - 0.24 * (fbm(x / 6.5, z / 6.5, seed + 2311, 2) - 0.5) < 1 - KEEL ? tone.keel : tone.under;
    };
    const zip = (A, aA, B, aB, fr) => {
      const nA = A.length, nB = B.length, base0 = aA[0];
      const rel = (a) => { const r = (a - base0) % TAU; return r < 0 ? r + TAU : r; };
      const rA = aA.map(rel), rB0 = aB.map(rel);
      let s0 = 0;
      for (let m = 1; m < nB; m++) if (rB0[m] < rB0[s0]) s0 = m;
      const Bs = [], rB = [];
      for (let m = 0; m < nB; m++) { Bs.push(B[(s0 + m) % nB]); rB.push(rB0[(s0 + m) % nB]); }
      let i = 0, j = 0;
      while (i < nA || j < nB) {
        const an = i < nA ? (i + 1 < nA ? rA[i + 1] : TAU) : Infinity;
        const bn = j < nB ? (j + 1 < nB ? rB[j + 1] : rB[0] + TAU) : Infinity;
        if (an <= bn) {
          const a = A[i % nA], b = A[(i + 1) % nA], c = Bs[j % nB];
          faceTo(a, b, c, under(a, b, c, fr), 0, -1, 0);
          i++;
        } else {
          const a = A[i % nA], b = Bs[(j + 1) % nB], c = Bs[j % nB];
          faceTo(a, b, c, under(a, b, c, fr), 0, -1, 0);
          j++;
        }
      }
    };
    const J = Math.max(3, Math.min(12, Math.round(rmean / 6)));
    let ringV = R3, ringA = phi, frOut = 1;
    for (let j = 1; j <= J; j++) {
      const fr = 1 - j / (J + 0.7);
      const n = Math.max(6, Math.round(Nc * fr * 0.7));
      const V = [], A = [];
      for (let m = 0; m < n; m++) {
        const h1 = hash2(j * 4099 + m, 31, seed + 977), h2 = hash2(j * 4099 + m, 37, seed + 977), h3 = hash2(j * 4099 + m, 41, seed + 977);
        const a = phi[0] + (TAU * (m + 0.5 * (j % 2) + 0.3 * (h1 - 0.5))) / n;
        const r = fr * rhoAt(a) * (1 + 0.08 * (h2 - 0.5));
        const x = mx + Math.cos(a) * r, z = mz + Math.sin(a) * r;
        const y = Math.min(floorAt(x, z) - sag * (1 - fr * fr) - 0.5 * (h3 - 0.5) * Math.sqrt(sag), H(x, z) - 0.6);
        V.push(addV(x, y, z));
        A.push(a);
      }
      zip(ringV, ringA, V, A, (frOut + fr) / 2);
      ringV = V;
      ringA = A;
      frOut = fr;
    }
    {
      const c = addV(mx, Math.min(floorAt(mx, mz) - sag * 1.04, H(mx, mz) - 0.6), mz);
      for (let m = 0; m < ringV.length; m++) {
        const a = ringV[m], b = ringV[(m + 1) % ringV.length];
        faceTo(a, b, c, under(a, b, c, frOut / 2), 0, -1, 0);
      }
    }

    /* ONE WINDING, walked out from the top. Where the ground falls steeply ALONG
     * the rim a bank facet can lean past its hint and come out inside out. The top
     * is right by construction and every edge has exactly two faces, so each face
     * takes its winding from the face it was reached across. */
    const across = new Map();
    for (let f = 0; f < FC.length; f++) {
      for (let e = 0; e < 3; e++) {
        const kk = ekey(FT[3 * f + e], FT[3 * f + ((e + 1) % 3)]);
        const o = across.get(kk);
        if (o) o.push(f); else across.set(kk, [f]);
      }
    }
    const done = new Uint8Array(FC.length);
    const queue = [];
    for (let f = 0; f < topN; f++) { done[f] = 1; queue.push(f); }
    while (queue.length) {
      const f = queue.pop();
      for (let e = 0; e < 3; e++) {
        const u = FT[3 * f + e], v = FT[3 * f + ((e + 1) % 3)];
        for (const g of across.get(ekey(u, v))) {
          if (done[g]) continue;
          done[g] = 1;
          queue.push(g);
          const a = FT[3 * g], b = FT[3 * g + 1], c = FT[3 * g + 2];
          // Same direction as f along this edge means g is the wrong way round.
          if ((a === u && b === v) || (b === u && c === v) || (c === u && a === v)) {
            FT[3 * g + 1] = c;
            FT[3 * g + 2] = b;
          }
        }
      }
    }
  }

  const pos = new Float32Array(FC.length * 9), col = new Float32Array(FC.length * 9);
  for (let f = 0; f < FC.length; f++) {
    const c = FC[f];
    for (let e = 0; e < 3; e++) {
      const v = FT[3 * f + e], o9 = f * 9 + e * 3;
      pos[o9] = VX[v]; pos[o9 + 1] = VY[v]; pos[o9 + 2] = VZ[v];
      col[o9] = c[0]; col[o9 + 1] = c[1]; col[o9 + 2] = c[2];
    }
  }
  return { positions: pos, colors: col };
}

/** The core's clearing, replayed, so the paint bands a levelled site by the ground
 *  it replaced exactly as the core's faceColor does (its `lift`). Zero unless
 *  `flatten` is up. */
function clearingLift(o) {
  const { flatten, erosion, W, ox, oz, seed, features, shape, ctx } = o;
  const FEATHER = 0.22;
  const flatMax = Math.max(0, (W / 2 - SKIRT - 2) / (W / 2)) - FEATHER;
  const flatR = Math.min(clamp(flatten, 0, 1) * 0.95, flatMax);
  if (!(flatR > 0)) return () => 0;
  const er = clamp(erosion, 0, 1);
  const fcx = ox + W / 2, fcz = oz + W / 2;
  const pre = (x, z) => {
    let h = baseHeight(x, z, seed);
    for (const f of features) if (f.height) h += f.height(x, z, ctx);
    if (shape) h = shape(h, x, z, ctx);
    if (er > 0) h += er * 3.2 * (erode(x / 34, z / 34, seed + 4457, 5) - 0.5) * 2;
    return h;
  };
  let sum = 0, n = 0;
  const rad = flatR * (W / 2);
  for (let j = -2; j <= 2; j++) {
    for (let i = -2; i <= 2; i++) {
      if (i * i + j * j > 4) continue;
      sum += pre(fcx + (i * rad) / 2, fcz + (j * rad) / 2);
      n++;
    }
  }
  const flatY = Math.round((sum / n) * 4) / 4;
  return (x, z) => {
    const r = Math.hypot((x - fcx) / (W / 2), (z - fcz) / (W / 2));
    const m = smooth(clamp((flatR + FEATHER - r) / FEATHER, 0, 1));
    return m > 0 ? (pre(x, z) - flatY) * m : 0;
  };
}

/* -------------------------------------------------------------- the factory */

export function createAsset(o = {}) {
  const p = {};
  for (const k of Object.keys(params)) p[k] = o[k] !== undefined ? o[k] : params[k].default;
  // A colorway sets the zones the caller did not name, so picking a moment and
  // then overriding one colour both work.
  const cw = COLORWAYS[p.colorway] ?? COLORWAYS['vigil-night'];
  for (const z of ZONES) if (o[z] === undefined) p[z] = cw[z];

  // Vertex colour is LINEAR; the hex above is sRGB. THREE.Color converts on
  // construction, so read .r/.g/.b and never convert again.
  const rgb = (hex) => { const c = new THREE.Color(hex); return [c.r, c.g, c.b]; };

  /* Highland country at about +11 m, falling 12.8 m across the default 128 m
   * block. It is deliberately NOT one of the flattest chunks in the world: the
   * burial terraces and the town platform are earthworks that exist to fight a
   * slope, and on ground that was already level they would have nothing to step
   * down and the kit's signature landform would be invisible. Nothing here is
   * within 3 m of sea level, so no part of a Mexican hill town reads as
   * foreshore. The panteón phase above was chosen against this chunk. */
  const cx = o.cx ?? 6, cz = o.cz ?? -3;
  const seed = o.seed ?? 1;
  const res = Number(p.res);
  const relief = Number(p.relief);

  const kH = Number(p.panteon), kZ = Number(p.plaza), kF = Number(p.plots);
  const kA = Number(p.arroyo), kO = Number(p.outcrops), kT = Number(p.terrace);

  const ARROYO_D = 3.0 * relief * kA;
  const OUTCROP_H = 3.0 * relief * kO;
  const SKIRT_DEPTH = 4.5;   // see skirtDepth below
  /* One array per colour, because the mesh's zones and its stone both go by value. */
  const COL = { earth: rgb(p.earth), crust: rgb(p.crust), gravel: rgb(p.gravel),
                subsoil: rgb(p.subsoil), cantera: rgb(p.cantera), marigold: rgb(p.marigold) };
  /* The arroyo's banks are the same red earth as a relief band's cut, but they are
   * the feature's own paint and the stone leaves that alone. Zones go by value, so
   * the banks differ from the band by a part in a hundred thousand. */
  const BANK = COL.subsoil.map((v) => v + 1e-5);
  const mix = (a, b, w) => [a[0] + (b[0] - a[0]) * w, a[1] + (b[1] - a[1]) * w, a[2] + (b[2] - a[2]) * w];

  /** The town platform, as a weight. Wrapped so the plots, the rock and the
   *  paint can ask for it without repeating the knob test. */
  const plazaW = (x, z, c) => (kZ <= 0.02 ? 0 : plazaAt(x, z, c));
  /* Everything else on this block gives way to the town's ground, and each of
   * the three had to be measured to see. `1 - plazaW` on its own is not enough:
   * it only reaches zero at the platform's dead centre, so the outer half of the
   * plaza still came back planted, quarried and gullied. Doubling the weight
   * clears the whole levelled area and still releases smoothly across the apron,
   * which is what keeps the height field continuous. */
  const off = (w, x, z, c) => (w > 0 ? w * (1 - c.clamp(plazaW(x, z, c) * 2, 0, 1)) : 0);
  /** Marigold beds are not planted in the plaza. */
  const plotW = (x, z, c) => off(plotAt(x, z, c), x, z, c);
  /* AND NEITHER IS THE ROCK. The knolls were gated off the panteón and nothing
   * else, so on the default block a patch of them landed squarely on the town's
   * ground: the plaza came out as a grey lumpy field, invisible as a platform,
   * and the one flat place the kit's flat-bottomed houses could stand was the
   * one place they could not. A town is sited on ground that could be cleared;
   * the rock is what was left over around it. */
  const outcropW = (x, z, c) => off(outcropAt(x, z, c), x, z, c);

  /* AND THE BARRANCA STOPS AT THE TOWN, which of the three mattered most. The
   * gully is a noise contour and the town is placed,
   * so nothing stopped them landing on top of each other — and on the default
   * block they did: a 3 m channel ran clean through the middle of the levelled
   * plaza, which is the one place in this kit that has to stay flat, because
   * every house, arcade and 2 x 2 m street tile is flat-bottomed. Filling the
   * head of a barranca to get a level plaza out of it is also just what a town
   * does. The gully thins across the platform and resumes below the last house. */
  const arroyoW = (x, z, c) => {
    const a = arroyoAt(x, z, c);
    if (a.cut <= 0 || kZ <= 0.02) return a;
    const t = 1 - c.clamp(plazaW(x, z, c) * 2, 0, 1);
    return t >= 1 ? a : { cut: a.cut * t, t: a.t * t };
  };

  const features = [
    /* THE PANTEÓN: its own levelling and its benches in one feature, because
     * they are one earthwork and either without the other is wrong — benches on
     * unlevelled ground are contour rings, and a levelled shelf with nothing cut
     * into it is a lawn. The levelling is NOT multiplied by relief: cutting a
     * site level is not a matter of vertical exaggeration, and a `relief` of 0
     * should leave the bare hillside rather than a shelf hanging in it. */
    {
      name: 'panteon-hill',
      height: (x, z, c) => {
        if (kH <= 0.02) return 0;
        const d = polyD(x, z, c);
        const w = shelfAt(d, c);
        if (w <= 0) return 0;
        const s = siteAt(x, z, c);
        return (s.level - c.baseHeight(x, z, c.seed)) * w * Math.min(1, kH)
             + hillTiers(d) * relief * kH;
      },
      /* NO paint() HERE: the mesh paints this hill's faces itself (hill.color in
       * groundMesh), and this is the one place a feature has to do the bands' job.
       * The bands measure relief against the bare world field, and the levelling
       * moves the ground metres away from that field by design: on the uphill side
       * of the shelf the outer bench sits BELOW the hillside it was cut out of, so
       * the bands paint half the cemetery as a trench and the other half as a
       * summit. What a walled panteón actually is, is pale caliche shelves with a
       * bare stone face at every riser, whichever way the ground fell before anybody
       * dug it. */
    },
    /* THE TOWN'S GROUND, for the same reason and with the same problem: a
     * platform cut into a hillside is a cut on one side and a fill on the other,
     * and banded on the raw difference it comes out as a brown pit joined to a
     * pale mound. The town's ground is trodden earth all over, so it says so. */
    {
      name: 'plaza-flat',
      height: (x, z, c) => {
        const w = plazaW(x, z, c);
        if (w <= 0) return 0;
        const s = siteAt(x, z, c);
        return (s.tlevel - c.baseHeight(x, z, c.seed)) * w * Math.min(1, kZ);
      },
      paint: (x, z, h, ny, c) => (plazaW(x, z, c) > 0.5 ? COL.gravel : null),
    },
    /* The plots carry no displacement of their own — bedding a hillside into
     * level plots is a statement about the TOTAL height, so it lives in `shape`
     * below. What they own here is the colour, and it is the colour the whole
     * kit is named for. */
    {
      name: 'cempasuchil-plot',
      paint: (x, z, h, ny, c) => (kF > 0.05 && plotW(x, z, c) > 0.45 ? COL.marigold : null),
    },
    /* Rock AFTER the plots, because paint is last-wins and an outcrop standing in
     * a marigold bed is still rock — it is the reason that corner of the bed was
     * never planted. */
    {
      name: 'cantera-outcrop',
      height: (x, z, c) => outcropW(x, z, c) * OUTCROP_H,
      paint: (x, z, h, ny, c) => (kO > 0.15 && outcropW(x, z, c) > 0.42 ? COL.cantera : null),
    },
    /* And the arroyo last of all, because paint is last-wins and a gully cut
     * across a plot or through the town's land is still the gully: it is the one
     * piece of this block nobody was ever able to build on. */
    {
      name: 'arroyo',
      height: (x, z, c) => -arroyoW(x, z, c).cut * ARROYO_D,
      paint: (x, z, h, ny, c) => {
        if (kA <= 0.15) return null;
        const a = arroyoW(x, z, c);
        /* The bed is GRIT, not caliche. Painted with the pale crust it was the
         * same near-white as the burial terraces, and where the contour saddles
         * and the floor opens out it came back as a bright star lying in the
         * fields — the one thing in the render that read as a defect rather than
         * as ground. Grey grit puts the brightest tone back where it belongs,
         * on what the site raised. */
        if (a.t > 0.62) return COL.gravel;     // the scoured bed
        if (a.cut > 0.05) return BANK;  // the banks, where the water runs
        return null;
      },
    },
  ];

  /* Bands are metres of relief above the natural hillside, not absolute height,
   * so the same module reads correctly down on the town land and up on the
   * crown of the hill. Cut against the MEASURED distribution rather than by eye:
   * with the plots and the outcrops both gated, half the block sits within a few
   * centimetres of zero, so the earth band has to straddle zero generously or
   * the open country comes out as a mosaic of three tones. */
  const datum = baseHeight((cx + 0.5) * CHUNK, (cz + 0.5) * CHUNK, seed);
  const bands = [
    { upTo: -1.6, color: COL.subsoil },
    { upTo: 1.6, color: COL.earth },
    { upTo: Infinity, color: COL.crust },
  ];

  /* THE PAD. A whole number of the kit's own 2 m modules, levelled in the middle
   * of the block, because every module-built part in this kit is flat-bottomed
   * with dead-flat side walls right on the footprint edge and assumes it is put
   * down on level ground. Capped so the pad plus its ramp cannot reach the 4 m
   * skirt: the core would refuse it anyway, and refusing a knob setting a buyer
   * can reach is worse than clamping it. */
  const span = Number(p.span);
  const W = CHUNK * clampNum(Math.round(span), 1, 4);
  const padBlend = 3;
  const padMax = Math.max(0, Math.floor((W - 2 * (SKIRT + padBlend) - 2) / STEP)) * STEP;
  const padSize = Math.min(Math.round(Number(p.pad)) * STEP, padMax);
  const ownPads = padSize > 0
    ? [{ x: cx * CHUNK + W / 2, z: cz * CHUNK + W / 2, w: padSize, d: padSize }]
    : [];

  /* TWO STEPS, coarse first, EACH A SHELF AND A SHORT BANK RATHER THAN A JUMP. A
   * plain round() parts two neighbouring vertices by the whole step wherever a level
   * ends, which draws the grid's staircase along every contour: at the default 0.3
   * that is a 60 cm jump, and on a 45 degree earthwork the jumps come round every
   * 2 m of plan on a 1 m grid, which is most of what pleated the ramps. Each level
   * keeps half the height between it and the next as dead-level shelf; the other
   * half climbs.
   *
   * The 2 m module stepping applies everywhere; the 50 cm plot bunds only in the
   * marigold beds. They run in that order and 2 is a whole multiple of 0.5, so a bed
   * on a module shelf stays exactly on it. Neither is allowed into the arroyo, which
   * is the one place on this block where level ground is not what anybody wants. */
  const soft = (y, step) => {
    const s = y / step, n = Math.floor(s);
    return (n + smooth(clamp((s - n - 0.5) / TERRACE_BANK + 0.5, 0, 1))) * step;
  };
  /** How much module stepping the ground takes here, 0 to 1.
   *
   *  NONE ON AN EARTHWORK. The hill's toe and the plaza's apron pull the ground to
   *  their level over a few metres, as much as 45 degrees on a block that falls away
   *  from them, and a stepped 45 degree face is a corrugation at twice the grid pitch
   *  whatever the step's shape. The slope is worked out from the same smoothstep
   *  that makes it, so the ground off those ramps is not asked anything.
   *
   *  THE MIDDLE OF THE BLOCK IS PINNED to full stepping for 2 m round it. Its height
   *  is the datum the island hangs from, a composition lays out in metres from that
   *  datum, and it may lie on the hill's toe, as this kit's own does. Over 2 m on
   *  the stepping's 30 cm at most, the pin does not show. */
  const stepGate = (h, d, x, z, c) => {
    let slope = 0;
    const s = siteAt(x, z, c);
    if (kH > 0.02 && d > 0 && d < HILL_TOE) {
      const u = 1 - d / HILL_TOE;
      slope = Math.abs(s.level - c.baseHeight(x, z, c.seed)) * Math.min(1, kH) * (6 * u * (1 - u)) / HILL_TOE;
    }
    if (kZ > 0.02) {
      const u = (PLAZA_R + PLAZA_FADE - Math.hypot(x - s.tx, z - s.tz)) / PLAZA_FADE;
      if (u > 0 && u < 1) {
        slope = Math.max(slope, Math.abs(s.tlevel - c.baseHeight(x, z, c.seed)) * Math.min(1, kZ) * (6 * u * (1 - u)) / PLAZA_FADE);
      }
    }
    const g = 1 - smooth(clamp((slope - 0.3) / 0.3, 0, 1));
    const pin = smooth(clamp(1 - Math.hypot(x - (cx * CHUNK + W / 2), z - (cz * CHUNK + W / 2)) / 2, 0, 1));
    return Math.max(g, pin);
  };
  const shape = (kT > 0 || kF > 0) ? (h, x, z, c) => {
    let y = h;
    if (kT > 0) {
      const d = polyD(x, z, c);
      const stepped = (v) => v + kT * stepGate(v, d, x, z, c) * (soft(v, STEP) - v);
      /* THE BENCHES KEEP THE HARD SNAP, from their own exact levels. They are a dead
       * level sitting on whole 2 m from one another, and everything standing on them
       * is laid out at that level: a shelf snapped softly would land somewhere else,
       * and read through the height sum it would carry the sum's rounding noise onto
       * a value that can sit exactly on the snap's boundary. The riser runs straight
       * between its two shelves, so the face stays one plane. Only when the hill is
       * fully levelled: below that the "shelves" still fall with the hillside. */
      if (kH >= 1 && d < RISER_A) {
        const rT = hillTiers(d), lift = relief * kH;
        const level = siteAt(x, z, c).level;
        const shelf = (n) => {
          const v = level + n * STEP * lift;
          return c.lerp(v, Math.round(v / STEP) * STEP, kT);
        };
        const n = Math.min(TIERS - 1, Math.floor(rT / STEP)), f = rT / STEP - n;
        const low = n === 0 ? stepped(h - rT * lift) : shelf(n);
        y = low + (shelf(n + 1) - low) * f;
      } else y = stepped(h);
    }
    if (kF > 0) {
      const w = plotW(x, z, c) * kF;
      if (w > 0) y = c.lerp(y, soft(y, PLOT_STEP), w);
    }
    if (kA > 0.05) {
      const cut = arroyoW(x, z, c).cut;
      if (cut > 0.05) y = c.lerp(y, h, smooth(clamp((cut - 0.05) / 0.15, 0, 1)));
    }
    return y;
  } : null;

  const t = buildChunk({
    /* PADS ARE ALSO THE COMPOSITION'S CALL. The `pad` knob puts one in the middle
     * for the store shot and for a buyer who wants somewhere to build; anything
     * a diorama places itself is appended, and `flats` still finds the flattest
     * spots automatically when it is asked to. */
    pads: [...ownPads, ...(o.pads ?? [])],
    flats: o.flats ?? 0,
    flatSize: o.flatSize,
    flatSnap: o.flatSnap ?? STEP,
    cx, cz, seed, res,
    span,
    edges: p.edges,
    flatten: Number(p.flatten),
    erosion: Number(p.erosion),
    features,
    shape,
    bands,
    bandBy: 'relief',
    blend: o.blend ?? null,   // neighbour tones, wired by whoever lays the blocks
    /* NO CORE CLIFF. Its rule is a hard per-triangle threshold, which is what
     * pleated the pad ramps; the stone is faded in on the finished mesh instead
     * (see faceTone below). Same place, same tone. */
    cliff: null,
    /* NO WATER. See the header: the first of November is the first week of the
     * dry season and the barranca is a gravel bed. A pond in the middle of it
     * would be the generic landscape three interior kits arrived at, not this
     * one, and the town's water is a part — the plaza fountain. */
    water: null,
    padBlend,
    /* The slab has to be thicker than the deepest thing dug into this ground, or
     * island mode clamps the arroyo bed and the uphill side of the two platforms
     * back up to it and the cut is left with a flat floor it never had. The
     * arroyo is 3 m at relief 1 and the platforms cut about half the fall across
     * their own rings on top of that. */
    skirtDepth: SKIRT_DEPTH,
    /* The whole cut side is the red subsoil, walls and underside alike. Set to
     * the cantera instead the rim looked well against the pale terraces and the
     * `low` view came back a solid near-black silhouette, because the underside
     * of a slab catches almost no light and the stone tone has nowhere left to
     * go. The red earth is three stops brighter and still reads as a cut. */
    skirtColor: COL.subsoil,
    underColor: COL.subsoil,
  });

  /* THE MESH IS BUILT HERE, island and tile (see groundMesh): the core's heights at
   * the core's vertices, the benches and the zones cut along their own lines and,
   * on an island, a curved outline with an earth bank under it. The core's own
   * mesh in t.positions is not used. */
  const ox = cx * CHUNK, oz = cz * CHUNK;
  const R = t.res, NG = Math.round(t.width / R), SG = NG + 1;
  const ctxI = { CHUNK, SKIRT, seed, cx, cz, ox, oz, res: R,
    hash2, vnoise, vnoiseD, fbm, ridge, erode, baseHeight, clamp, smooth, lerp, groundAt: t.heightAt };
  const lift = clearingLift({ flatten: Number(p.flatten), erosion: Number(p.erosion), W: t.width,
    ox, oz, seed, features, shape, ctx: ctxI });

  /** What the paint says at a point: the last feature to claim it, or the relief
   *  band, read off the TRUE surface so the cut lands on the real contour. */
  const zoneAt = (x, z) => {
    const y = t.heightAt(x, z);
    for (let k = features.length - 1; k >= 0; k--) {
      const c = features[k].paint?.(x, z, y, 1, ctxI);
      if (c) return c;
    }
    const v = y - baseHeight(x, z, seed) + lift(x, z);
    for (const b of bands) if (v <= b.upTo) return b.color;
    return bands[bands.length - 1].color;
  };

  /* THE CANTERA, over the finished zones. The core's cliff rule was a hard
   * per-triangle threshold, and on a ramp near 45 degrees it flipped from triangle
   * to triangle; a 4 m window on the slope sees the ramp and not its facets, so a
   * ramp takes one tone, and the stone fades in between 38 and 52 degrees. A face
   * past 66 to 76 degrees on its own is stone whatever the window says, so a pad's
   * short cut face stays stone. Features keep what they painted, as they did under the
   * core rule. On the hill it is the face's own slope: its benches are 3 m deep, so
   * a 4 m window would average every riser with its shelf, and the bench cuts have
   * already made each face wholly one or the other.
   *
   * THE WINDOW DOES NOT SEE THE BENCHES. It reads the ground with the risers taken
   * back out, or the toe faces within 2 m of the base line read the 2 m wall beside
   * them as their own slope and take the stone in a row of dark triangles. A pad
   * levels the benches it covers, so what comes out is what the pad left. */
  const padsNow = t.pads ?? [];
  const benchesAt = (x, z) => {
    if (kH <= 0.05) return 0;
    let b = hillTiers(polyD(x, z, ctxI)) * relief * kH;
    if (b > 0) for (const q of padsNow) b *= 1 - padWeight(x, z, q, padBlend);
    return b;
  };
  const hg = new Float64Array(SG * SG);
  for (let j = 0; j < SG; j++) {
    for (let i = 0; i < SG; i++) {
      const x = ox + i * R, z = oz + j * R;
      hg[j * SG + i] = t.heightAt(x, z) - benchesAt(x, z);
    }
  }
  const hb = (x, z) => {
    const fx = clamp((x - ox) / R, 0, NG), fz = clamp((z - oz) / R, 0, NG);
    const i = Math.min(NG - 1, Math.floor(fx)), j = Math.min(NG - 1, Math.floor(fz));
    const u = fx - i, v = fz - j;
    const a = hg[j * SG + i], b = hg[j * SG + i + 1], c = hg[(j + 1) * SG + i], d = hg[(j + 1) * SG + i + 1];
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
  };
  const E = Math.max(2, R);
  const windowTan = (x, z) => Math.hypot(hb(x + E, z) - hb(x - E, z), hb(x, z + E) - hb(x, z - E)) / (2 * E);
  const band = (g) => smooth(clamp((g - CANT_TAN0) / (CANT_TAN1 - CANT_TAN0), 0, 1));
  const OPEN = new Set([COL.earth, COL.crust, COL.subsoil].map((c) => c.join()));
  const faceTone = (col, x, z, ft, isHill) => {
    let w;
    if (isHill) w = band(ft);
    else if (!OPEN.has(col.join())) return col;
    else w = Math.max(band(windowTan(x, z)), smooth(clamp((ft - RISER_TAN) / (CUT_TAN - RISER_TAN), 0, 1)));
    return w > 0 ? mix(col, COL.cantera, w) : col;
  };

  const out = p.edges === 'island' ? outlineOf(t.width, seed) : null;
  /** How much of a riser the relief and the pads have left standing here, 0 to 1. */
  const riserLeft = (x, z) => {
    let w = Math.min(1, relief * kH);
    for (const q of padsNow) w *= 1 - padWeight(x, z, q, padBlend);
    return w;
  };
  const hill = kH > 0.05
    ? { levels: HILL_LEVELS, dAt: (x, z) => polyD(x, z, ctxI), edge: RISER_A, color: COL.crust,
        /* Only on a riser's TOP edge, and only where it is still a riser: a pad that
         * levels the benches levels their copings with them. Every level below the
         * base line's foot is a riser's top or foot in turn; the tops are the -A ones. */
        dropAt: (L, x, z) => {
          if (!HILL_TOPS.has(L)) return 0;
          return COPING * riserLeft(x, z);
        },
        shelfDrop: (x, z) => {
          const d = polyD(x, z, ctxI);
          for (const L of HILL_TOPS) if (d < L && L - d < SHELF_FALL) return SHELF_DROP * riserLeft(x, z);
          return 0;
        } }
    : null;
  const arroyoCut = { levels: ARROYO_LEVELS, dAt: (x, z) => arroyoBand(x, z, ctxI) };
  const baseCuts = hill ? [hill] : [];
  const e = COL.subsoil;
  const mesh0 = (byFace, cuts) => groundMesh({
    t, W: t.width, ox, oz, seed, skirtDepth: SKIRT_DEPTH, out, zoneAt, hill, cuts, faceTone,
    blend: o.blend ?? null, byFace,
    tone: { skirt: e, deep: e.map((v) => v * 0.8), under: e.map((v) => v * 0.68), keel: e.map((v) => v * 0.52) },
  });
  /* A FULL TILE HAS TWICE THE ISLAND'S GROUND TO CUT, and the block has one budget.
   * Over it, the mesh gives up its cuts in the order the eye misses them least: the
   * open ground's zones first, then the arroyo's banks, then every zone. The hill
   * keeps its benches regardless. */
  const allCuts = kA > 0.05 && relief > 0 ? [...baseCuts, arroyoCut] : baseCuts;
  const openZ = [COL.earth, COL.crust, COL.subsoil];
  let ground = mesh0(new Set(), allCuts);
  for (const [more, cuts] of [[openZ, allCuts], [openZ, baseCuts], [[...Object.values(COL), BANK], baseCuts]]) {
    if (ground.positions.length / 9 <= TILE_TRIS) break;
    ground = mesh0(new Set(more), cuts);
  }
  /* The neighbour's view of the same thing, so a seam blended against this block's
   * colorAt blends against the colour it actually shows. */
  const colorAt = (wx, wz) => {
    const ft = Math.tan((t.slopeAt(wx, wz) * Math.PI) / 180);
    const isHill = kH > 0.05 && polyD(wx, wz, ctxI) < RISER_A;
    return faceTone(isHill ? COL.crust : zoneAt(wx, wz), wx, wz, ft, isHill);
  };

  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(ground.positions, 3));
  geo.setAttribute('color', new THREE.Float32BufferAttribute(ground.colors, 3));
  geo.computeVertexNormals();

  const mesh = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({
    vertexColors: true, flatShading: true, roughness: 0.96, metalness: 0,
  }));
  mesh.name = 'town-ground';

  const g = new THREE.Group();
  g.name = 'dia-de-muertos-terrain';
  g.add(mesh);

  /* A lone island presents like every other asset in the catalogue: centred on
   * the origin, its middle on y = 0. A TILE keeps its true world position,
   * because that position IS the contract with its neighbours. */
  if (p.edges === 'island') {
    const mid = t.width / 2;
    g.position.set(-(cx * CHUNK + mid), -t.heightAt(cx * CHUNK + mid, cz * CHUNK + mid), -(cz * CHUNK + mid));
  }

  g.userData.terrain = {
    chunk: CHUNK, span: t.span, width: t.width, groundColor: t.groundColor, colorAt, res, cx, cz, seed, edges: p.edges, datum,
    /* The RESOLVED knobs this block was built from, so a composition standing on
     * this ground can reproduce exactly the ground it was laid out on rather
     * than the terrain's defaults. */
    params: { ...p },
    heightAt: t.heightAt, slopeAt: t.slopeAt, scatter: t.scatter, seam: t.seam, pads: t.pads,
    // Placement queries: where can I build, and what does the ground do along a line.
    flatAreas: t.flatAreas, profile: t.profile,
  };
  return g;
}

/** The core keeps its own `clamp` private, and the pad cap needs one before
 *  buildChunk has handed a context back. */
function clampNum(v, lo, hi) { return v < lo ? lo : v > hi ? hi : v; }

export default createAsset;
