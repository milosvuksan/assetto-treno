"""Screen local Assetto Corsa v7 racing lines for a train prototype, read-only."""

import argparse
import math
import struct
from bisect import bisect_right
from pathlib import Path
from statistics import median


def read_line(data):
    # CSP AISplineEditor layout. Ignore driving hints and the trailing search grid.
    if len(data) < 8:
        raise ValueError("missing header")
    version, count = struct.unpack_from("<ii", data)
    if version != 7 or count < 3:
        raise ValueError(f"unsupported v{version}, {count} points")
    start = 16 + 20 * count
    if len(data) < start + 4:
        raise ValueError("truncated point list")
    payloads, = struct.unpack_from("<i", data, start)
    if payloads < 0 or len(data) < start + 4 + 72 * payloads:
        raise ValueError("invalid payload list")
    points, margins = [], []
    for x, y, z, _, index in struct.iter_unpack("<4fi", data[16:start]):
        if not 0 <= index < payloads:
            raise ValueError("invalid payload index")
        left, right = struct.unpack_from("<ff", data, start + 4 + 72 * index + 20)
        if not all(map(math.isfinite, (x, y, z, left, right))):
            raise ValueError("non-finite point or margin")
        points.append((x, y, z))
        margins.append(min(left, right))
    return points, margins


def audit(points, margins, span=16.0):
    """Estimate bend severity over a fixed arc span, not a swept-body clearance."""
    steps = [math.dist(a, b) for a, b in zip(points, points[1:])]
    if min(steps) <= 0 or not math.isfinite(span) or span <= 0:
        raise ValueError("duplicate points or invalid span")
    seam = math.dist(points[-1], points[0])
    # A small endpoint gap suggests a loop. Confirm heading in-game before wrapping.
    loop = seam <= 2 * median(steps)
    if loop and seam > 0:
        points = points + [points[0]]
        steps.append(seam)
    distances = [0.0]
    for step in steps:
        distances.append(distances[-1] + step)
    length = distances[-1]
    if length <= span:
        raise ValueError("route shorter than analysis window")

    def sample(s):
        if loop:
            s %= length
        i = min(bisect_right(distances, s) - 1, len(steps) - 1)
        t = (s - distances[i]) / steps[i]
        return tuple(a + t * (b - a) for a, b in zip(points[i], points[i + 1]))

    bend = grade = 0.0
    half = span / 2
    # Use evenly spaced stations so the result is insensitive to AI point density.
    start, end = (0.0, length) if loop else (half, length - half)
    for i in range(math.ceil(end - start)):
        s = start + i
        x0, y0, z0 = sample(s - half)
        x1, y1, z1 = sample(s + half)
        x, _, z = sample(s)
        dx, dz = x1 - x0, z1 - z0
        run = math.hypot(dx, dz)
        if run < 1e-6:
            raise ValueError("degenerate horizontal chord")
        bend = max(bend, abs(dx * (z - z0) - dz * (x - x0)) / run)
        grade = max(grade, abs(y1 - y0) / run)

    # Missing widths are common at endpoints. Keep unknowns separate.
    unknown = sum(w <= 0 for w in margins)
    narrow = sum(0 < w < 1.41 for w in margins)
    return loop, length, bend, grade, narrow, unknown


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracks", type=Path, help="content/tracks or one layout folder")
    parser.add_argument("--span", type=float, default=16, help="arc window in metres")
    args = parser.parse_args()
    files = sorted(args.tracks.glob("**/ai/fast_lane.ai"))
    if not files:
        parser.error("no ai/fast_lane.ai files found")
    print(f"{'Layout':40} Type  Length(m)  Bend(m)   Grade  Narrow/Points  Unknown")
    for path in files:
        name = path.parent.parent.relative_to(args.tracks).as_posix()
        try:
            points, margins = read_line(path.read_bytes())
            loop, length, bend, grade, narrow, unknown = audit(points, margins, args.span)
        except (OSError, ValueError) as error:
            print(f"{name:40} skip  {error}")
            continue
        kind = "loop" if loop else "open"
        print(f"{name:40} {kind} {length:10.1f} {bend:8.2f} {grade:7.1%}"
              f" {narrow:6}/{len(points):<6} {unknown:7}")


if __name__ == "__main__":
    main()
