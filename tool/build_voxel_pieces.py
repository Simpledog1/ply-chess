"""Draws kiv's own voxel and shogun piece sets.

    python tool/build_voxel_pieces.py

Each piece is a small model of coloured cubes, seen from the front corner and
written to assets/pieces/<set>/<code>.svg. Only what can be seen is kept:
every colour becomes one flat shape, so the files are small and sharp at any
size. Models use x to the right, y to the left front (where the faces look)
and z up; a box names its first and last cube on each axis.
"""

from collections import defaultdict
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / 'assets' / 'pieces'
SIZE = 100.0  # the drawing's width and height
UNIT = 3.6  # a cube's edge
FLOOR = 92.5  # where the front corner of a piece stands
OUTLINE = '#2A2638'
OUTLINE_WIDTH = 4.2

# The light comes from the top left. Each material: the colour of its top, its
# left and its right side, and of the edges that catch the light.
LIGHT = {
    'body': ('#F5F4FB', '#D9D3EC', '#A79FC8', '#FFFFFF'),
    'soft': ('#DCD6F0', '#B9B1DA', '#8C84B4', '#F5F4FB'),
    'trim': ('#FFF3D3', '#F9E2AF', '#D3A95F', '#FFFBEF'),
    'accent': ('#CBA6F7', '#A47FDD', '#7657B0', '#E4DEF7'),
    'skin': ('#FFF1E6', '#FBDDCB', '#D9A995', '#FFFFFF'),
    'hair': ('#5B5876', '#45415E', '#2F2C44', '#8A86AB'),
    'dark': ('#4A4564', '#363149', '#2A2638', '#6E688F'),
    'eye': ('#221E30',) * 3 + ('#221E30',),
    'blush': ('#F2A0B8',) * 4,
    'wood': ('#C08D66', '#A06E4B', '#744C34', '#DDB08B'),
    'steel': ('#FFFFFF', '#E9ECF8', '#A9B0CF', '#FFFFFF'),
}
DARK = {
    'body': ('#494B63', '#313244', '#232136', '#CBA6F7'),
    'soft': ('#62647F', '#45475A', '#313244', '#E4DEF7'),
    'trim': ('#E4DEF7', '#CBA6F7', '#9A74D0', '#FFFFFF'),
    'accent': ('#A684DA', '#7F5DB8', '#5C4290', '#E4DEF7'),
    'skin': ('#E6C2AA', '#D3A78E', '#A0745F', '#FBE3D3'),
    'hair': ('#3A3850', '#27253A', '#1A1828', '#9A80C8'),
    'dark': ('#2C2A40', '#1E1C2C', '#171522', '#6E688F'),
    'eye': ('#FBF7FF',) * 4,
    'blush': ('#CBA6F7',) * 4,
    'wood': ('#B98A6C', '#96694D', '#6A4735', '#DDB08B'),
    'steel': ('#FFFFFF', '#E4DEF7', '#A9A2CC', '#FFFFFF'),
}


class Model:
    def __init__(self, dark):
        self.dark = dark
        self.cubes = {}

    def box(self, x0, x1, y0, y1, z0, z1, m):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                for z in range(z0, z1 + 1):
                    self.cubes[x, y, z] = m

    def layer(self, inset, z0, z1, m):
        """A block in the middle, [inset] cubes in from a 12 by 12 floor."""
        self.box(inset, 11 - inset, inset, 11 - inset, z0, z1, m)

    def dots(self, m, *cubes):
        for c in cubes:
            self.cubes[c] = m

    def ring(self, inset, z, m):
        a, b = inset, 11 - inset
        for i in range(a, b + 1):
            self.dots(m, (i, a, z), (i, b, z), (a, i, z), (b, i, z))

    def face(self, y, z, big=True, mouth=True):
        """A face on the side at [y], with its mouth in row [z]."""
        for x in (4, 7):
            self.box(x, x, y, y, z + 1, z + (3 if big else 2), 'eye')
        if mouth:
            self.box(5, 6, y, y, z, z, 'eye')
        self.dots('blush', (3, y, z), (8, y, z))
        if big:
            self.dots('blush', (2, y, z), (9, y, z))


# --- voxel -------------------------------------------------------------------


def base(p, inset=1):
    p.layer(inset, 0, 0, 'trim')


def voxel_pawn(p):
    base(p)
    p.layer(3, 1, 3, 'body')
    p.box(3, 8, 3, 8, 3, 3, 'trim')  # collar
    p.layer(2, 4, 10, 'body')
    p.layer(3, 11, 11, 'body')
    p.face(9, 5)


def voxel_rook(p):
    base(p)
    p.layer(2, 1, 7, 'body')
    p.layer(1, 8, 8, 'body')
    p.layer(3, 8, 8, 'soft')
    p.ring(1, 9, 'body')
    for a in (1, 5, 9):
        for b in (1, 5, 9):
            if (a, b) != (5, 5):
                p.box(a, a + 1, b, b + 1, 10, 10, 'body')
    p.box(9, 9, 5, 6, 1, 4, 'dark')  # gate
    p.face(9, 3)


def horse(p):
    """A horse looking to the left front, on a floor of its own."""
    p.box(3, 8, 2, 9, 1, 3, 'body')
    p.box(3, 8, 2, 7, 4, 5, 'body')
    p.box(3, 8, 2, 6, 6, 12, 'body')
    p.box(3, 8, 5, 10, 8, 12, 'body')  # head
    p.box(3, 8, 9, 11, 7, 9, 'soft')  # muzzle
    p.box(3, 4, 4, 5, 13, 14, 'body')  # ears
    p.box(7, 8, 4, 5, 13, 14, 'body')
    p.box(5, 6, 1, 1, 4, 13, 'trim')  # mane
    p.box(5, 6, 1, 3, 13, 13, 'trim')
    p.dots('dark', (4, 11, 8), (7, 11, 8))
    for x in (3, 8):  # eyes on the corners, seen from both sides
        p.box(x, x, 9, 10, 10, 11, 'eye')
    p.dots('blush', (8, 7, 9), (8, 8, 9))


def voxel_knight(p):
    base(p)
    horse(p)
    p.box(5, 6, 4, 8, 13, 13, 'trim')  # forelock


def voxel_bishop(p):
    base(p)
    p.layer(2, 1, 1, 'body')
    p.layer(3, 2, 2, 'body')
    p.layer(2, 3, 3, 'trim')
    p.layer(3, 4, 8, 'body')
    p.face(8, 5, big=False)
    p.layer(2, 9, 9, 'trim')
    p.layer(3, 10, 11, 'body')  # mitre, with a slit
    p.layer(4, 12, 13, 'body')
    p.box(5, 6, 8, 8, 10, 11, 'accent')
    p.box(5, 6, 7, 7, 12, 13, 'accent')
    p.layer(5, 14, 15, 'trim')


def voxel_queen(p):
    base(p)
    p.layer(1, 1, 1, 'body')  # a wide gown and a slim waist
    p.layer(2, 2, 2, 'body')
    p.layer(3, 3, 3, 'accent')
    p.box(2, 9, 2, 8, 4, 10, 'accent')  # long hair
    p.box(2, 9, 2, 4, 2, 3, 'accent')
    p.box(2, 9, 9, 9, 4, 9, 'body')
    p.box(2, 9, 9, 9, 10, 10, 'accent')
    p.face(9, 5)
    p.layer(3, 11, 11, 'trim')  # an open crown, a pearl on every point
    for a in (2, 9):
        for b in (2, 9):
            p.box(a, a, b, b, 11, 13, 'trim')
            p.dots('accent', (a, b, 14))
    p.layer(5, 12, 14, 'trim')
    p.layer(5, 15, 15, 'accent')


def voxel_king(p):
    base(p)
    p.layer(2, 1, 3, 'accent')  # cloak
    p.box(3, 8, 9, 9, 1, 3, 'body')
    p.box(5, 6, 9, 9, 1, 3, 'trim')
    p.layer(2, 4, 9, 'body')
    p.face(9, 5, mouth=False)
    p.box(3, 8, 10, 10, 4, 5, 'soft')  # beard
    p.box(4, 7, 10, 10, 3, 3, 'soft')
    p.layer(2, 10, 11, 'trim')  # a closed crown under a tall cross
    for a, b in ((2, 2), (2, 9), (9, 2), (9, 9)):
        p.dots('trim', (a, b, 12))
    p.layer(3, 12, 12, 'accent')
    p.layer(4, 13, 13, 'accent')
    p.layer(5, 14, 18, 'trim')
    p.box(3, 8, 5, 6, 16, 17, 'trim')
    p.box(5, 6, 9, 9, 10, 11, 'accent')  # jewel


# --- shogun ------------------------------------------------------------------


def shogun_pawn(p):
    base(p)
    p.box(3, 4, 4, 8, 1, 1, 'dark')  # feet
    p.box(7, 8, 4, 8, 1, 1, 'dark')
    p.layer(3, 2, 4, 'body')
    p.box(2, 9, 4, 7, 3, 4, 'soft')  # sleeves
    p.box(3, 8, 8, 8, 2, 2, 'accent')  # skirt plates
    p.box(3, 8, 8, 8, 3, 3, 'trim')  # sash
    p.box(4, 7, 9, 9, 4, 4, 'accent')  # chest plate
    p.box(3, 8, 3, 8, 5, 9, 'skin')
    p.box(3, 8, 3, 6, 5, 9, 'hair')
    p.face(8, 5, big=False)
    p.layer(1, 10, 10, 'body')  # jingasa with a bright rim
    p.ring(1, 10, 'trim')
    p.layer(2, 11, 11, 'body')
    p.layer(3, 12, 12, 'body')
    p.layer(4, 13, 13, 'body')
    p.layer(5, 14, 14, 'accent')
    p.box(12, 12, 4, 4, 0, 13, 'wood')  # spear
    p.box(12, 12, 4, 4, 14, 14, 'accent')
    p.box(12, 12, 3, 5, 15, 16, 'steel')
    p.box(12, 12, 4, 4, 17, 18, 'steel')


def shogun_rook(p):
    p.layer(1, 0, 1, 'soft')  # stone foot
    for i in (2, 5, 8):
        p.dots('dark', (i, 10, 0), (10, i, 0), (i + 1, 10, 1), (10, i + 1, 1))
    p.layer(2, 2, 6, 'body')
    p.face(9, 2)
    p.box(9, 9, 5, 6, 2, 4, 'dark')  # gate
    p.layer(0, 7, 7, 'accent')  # first roof
    p.ring(0, 7, 'trim')
    p.layer(2, 8, 8, 'accent')
    p.layer(3, 9, 11, 'body')
    for i in (4, 7):
        p.dots('dark', (i, 8, 10), (8, i, 10), (i, 8, 9), (8, i, 9))
    p.layer(1, 12, 12, 'accent')  # second roof
    p.ring(1, 12, 'trim')
    p.layer(3, 13, 13, 'accent')
    p.box(3, 8, 5, 6, 14, 14, 'trim')
    p.box(3, 3, 5, 6, 15, 15, 'trim')  # the golden fish on the ridge
    p.box(8, 8, 5, 6, 15, 15, 'trim')
    for i, z in ((0, 8), (1, 13)):  # turned-up corners
        for a, b in ((i, i), (i, 11 - i), (11 - i, i), (11 - i, 11 - i)):
            p.dots('trim', (a, b, z))


def shogun_knight(p):
    base(p)
    horse(p)
    p.box(2, 9, 2, 8, 2, 3, 'accent')  # blanket with a bright hem
    p.box(2, 9, 2, 8, 1, 1, 'trim')
    p.box(4, 7, 5, 9, 13, 13, 'trim')  # chamfron with a crest
    p.box(5, 6, 10, 10, 10, 12, 'trim')
    p.box(5, 6, 8, 8, 14, 15, 'trim')
    p.box(10, 10, 2, 2, 1, 17, 'wood')  # banner
    p.box(10, 10, -2, 1, 11, 17, 'steel')
    p.box(10, 10, -1, 0, 13, 15, 'accent')


def shogun_bishop(p):
    base(p)
    p.layer(2, 1, 1, 'body')
    p.layer(3, 2, 3, 'body')
    p.box(2, 9, 4, 8, 2, 3, 'soft')  # wide sleeves
    p.box(4, 7, 9, 9, 1, 1, 'accent')  # stole
    p.box(4, 7, 9, 9, 2, 3, 'skin')  # folded hands
    p.layer(3, 4, 8, 'skin')
    p.box(3, 4, 8, 8, 6, 6, 'eye')  # at peace
    p.box(7, 8, 8, 8, 6, 6, 'eye')
    p.box(5, 6, 8, 8, 4, 4, 'eye')
    p.dots('blush', (3, 8, 5), (8, 8, 5))
    p.layer(2, 9, 9, 'trim')
    p.layer(3, 10, 13, 'body')  # tall hat
    p.layer(4, 14, 15, 'body')
    p.box(5, 6, 8, 8, 10, 13, 'accent')
    p.box(5, 6, 7, 7, 14, 15, 'accent')
    p.box(12, 12, 4, 4, 0, 12, 'wood')  # ringed staff
    p.box(12, 12, 3, 5, 13, 13, 'trim')
    p.box(12, 12, 2, 2, 14, 15, 'trim')
    p.box(12, 12, 6, 6, 14, 15, 'trim')
    p.box(12, 12, 3, 5, 16, 16, 'trim')


def shogun_queen(p):
    base(p)
    p.layer(1, 1, 1, 'accent')  # layered kimono
    p.layer(1, 2, 2, 'body')
    p.layer(2, 3, 3, 'body')
    p.box(5, 6, 10, 10, 1, 2, 'trim')
    p.box(4, 7, 9, 9, 3, 3, 'trim')  # obi
    p.box(2, 9, 2, 8, 4, 10, 'hair')
    p.box(2, 9, 2, 3, 3, 3, 'hair')
    p.box(2, 9, 9, 9, 4, 9, 'skin')
    p.box(2, 9, 9, 9, 9, 10, 'hair')
    p.face(9, 5, mouth=False)
    p.box(5, 6, 9, 9, 5, 5, 'blush')  # painted lips
    p.layer(4, 11, 13, 'hair')  # bun
    p.layer(3, 11, 11, 'trim')  # hairpin crown
    p.box(4, 7, 8, 8, 12, 12, 'trim')
    p.dots('accent', (5, 8, 12), (6, 8, 12), (8, 5, 12), (8, 6, 12))
    p.box(2, 2, 9, 9, 11, 13, 'trim')  # a pin on either side
    p.box(9, 9, 2, 2, 11, 13, 'trim')
    p.dots('accent', (2, 9, 14), (9, 2, 14))
    p.layer(5, 14, 14, 'trim')
    p.layer(5, 15, 15, 'accent')


def shogun_king(p):
    base(p)
    p.layer(2, 1, 3, 'body')
    p.ring(2, 1, 'trim')  # laced plates
    p.box(1, 2, 3, 8, 3, 4, 'accent')  # shoulder guards
    p.box(9, 10, 3, 8, 3, 4, 'accent')
    p.box(5, 6, 10, 10, 1, 3, 'accent')
    p.layer(3, 4, 9, 'skin')
    p.box(2, 9, 2, 6, 5, 9, 'accent')  # neck guard
    p.face(8, 5, big=False, mouth=False)
    p.box(4, 7, 8, 8, 5, 5, 'hair')  # moustache
    p.box(5, 6, 8, 8, 4, 4, 'hair')
    p.layer(2, 9, 10, 'body')  # helmet
    p.ring(2, 9, 'trim')
    p.layer(3, 11, 11, 'body')
    p.layer(4, 12, 12, 'body')
    # The crescent moon stands across the helmet, facing us.
    for x, low, high in ((5, 11, 13), (4, 11, 12), (3, 11, 12), (2, 11, 13),
                         (1, 12, 15), (0, 14, 18)):
        for a in (x, 11 - x):
            p.box(a, a, 11 - a, 11 - a, low, high, 'trim')
    p.box(11, 11, 6, 7, 1, 2, 'wood')  # fan
    p.box(11, 11, 5, 8, 3, 3, 'trim')
    p.box(11, 11, 4, 9, 4, 5, 'trim')
    p.box(11, 11, 5, 8, 6, 6, 'trim')
    p.box(11, 11, 6, 7, 4, 5, 'accent')


SETS = {
    'voxel': dict(P=voxel_pawn, N=voxel_knight, B=voxel_bishop, R=voxel_rook,
                  Q=voxel_queen, K=voxel_king),
    'shogun': dict(P=shogun_pawn, N=shogun_knight, B=shogun_bishop,
                   R=shogun_rook, Q=shogun_queen, K=shogun_king),
}

# --- drawing -----------------------------------------------------------------

# Looking along (1, 1, 1), a point is seen at (x - z, y - z). There the three
# axes point like this, and every side of a cube is two triangles of one grid.
AXES = ((1, 0), (0, 1), (-1, -1))


def visible(p):
    """The front triangle at every place: (material, side, plane,
    cube)."""
    seen = {}
    for (x, y, z), m in p.cubes.items():
        near = x + y + z
        for side, axis in ((0, 2), (1, 1), (2, 0)):  # top, left, right
            step = [0, 0, 0]
            step[axis] = 1
            if (x + step[0], y + step[1], z + step[2]) in p.cubes:
                continue
            o = (x + step[0], y + step[1], z + step[2])
            a = (o[0] - o[2], o[1] - o[2])
            u, v = (AXES[i] for i in range(3) if i != axis)
            far = (a[0] + u[0] + v[0], a[1] + u[1] + v[1])
            for w in (u, v):
                t = frozenset((a, (a[0] + w[0], a[1] + w[1]), far))
                if t not in seen or seen[t][0] < near:
                    seen[t] = (near, m, side, o[axis], (x, y, z))
    return {t: v[1:] for t, v in seen.items()}


def loops(triangles):
    """The outlines around [triangles], as closed lists of points."""
    edges = {}
    for t in triangles:
        a, b, c = t
        if (b[0] - a[0]) * (c[1] - a[1]) < (b[1] - a[1]) * (c[0] - a[0]):
            b, c = c, b
        for e in ((a, b), (b, c), (c, a)):
            if (e[1], e[0]) in edges:
                del edges[e[1], e[0]]
            else:
                edges[e] = True
    after = defaultdict(list)
    for a, b in sorted(edges):
        after[a].append(b)
    out = []
    while after:
        start = min(after)
        path, at = [start], start
        while True:
            nexts = after[at]
            to = nexts.pop()
            if not nexts:
                del after[at]
            if to == start:
                break
            path.append(to)
            at = to
        # Drop the points along straight lines.
        n = len(path)
        out.append([
            q for i, q in enumerate(path)
            if (q[0] - path[i - 1][0]) * (path[(i + 1) % n][1] - q[1])
            != (q[1] - path[i - 1][1]) * (path[(i + 1) % n][0] - q[0])
        ])
    return out


def spot(q):
    a, b = q
    # The middle of the floor, (6, 6, 0), is in the middle of the drawing.
    return ((a - b) * 0.866 * UNIT + SIZE / 2,
            (a + b) * 0.5 * UNIT + FLOOR - 11 * UNIT)


def number(v):
    return f'{v:.1f}'.removesuffix('.0')


def path_of(all_loops):
    return ''.join(
        'M' + 'L'.join(' '.join(map(number, spot(q))) for q in loop) + 'Z'
        for loop in all_loops)


def lines_of(edges):
    """The path along [edges], with those in one line drawn as one."""
    edges = set(edges)
    out = ''
    for a, b in sorted(edges):
        d = (b[0] - a[0], b[1] - a[1])
        if ((a[0] - d[0], a[1] - d[1]), a) in edges:
            continue
        while (b, (b[0] + d[0], b[1] + d[1])) in edges:
            b = (b[0] + d[0], b[1] + d[1])
        out += 'M' + 'L'.join(' '.join(map(number, spot(q))) for q in (a, b))
    return out


def svg(p):
    seen = visible(p)
    outline = loops(seen)
    for loop in outline:
        for q in loop:
            assert all(2 <= v <= 98 for v in spot(q)), 'out of the drawing'
    palette = DARK if p.dark else LIGHT
    colours = defaultdict(list)
    beside = defaultdict(list)
    for t, (m, side, *_) in seen.items():
        colours[palette[m][side]].append(t)
        q = sorted(t)
        for e in ((q[0], q[1]), (q[0], q[2]), (q[1], q[2])):
            beside[e].append(seen[t])
    # Where one cube stands before another of the same colour, a dark line
    # keeps them apart; where a top meets a side, the edge catches the light.
    creases = []
    lit = defaultdict(list)
    for e, faces in beside.items():
        if len(faces) != 2:
            continue
        (m1, s1, plane1, c1), (m2, s2, plane2, c2) = faces
        if (m1, s1) == (m2, s2) and plane1 != plane2:
            creases.append(e)
        elif c1 == c2 and 0 in (s1, s2) and s1 != s2:
            lit[palette[m1][3]].append(e)
    # The soft shadow falls a little to the right, away from the light.
    cx, cy = 53, FLOOR - 4 * UNIT
    return '\n'.join([
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">',
        '<defs><radialGradient id="s" gradientUnits="userSpaceOnUse" cx="0" '
        'cy="0" r="44" gradientTransform="matrix(1 0 0 0.5 '
        f'{cx} {number(cy)})">'
        '<stop offset="0" stop-color="#181525" stop-opacity="0.5"/>'
        '<stop offset="0.66" stop-color="#181525" stop-opacity="0.34"/>'
        '<stop offset="1" stop-color="#181525" stop-opacity="0"/>'
        '</radialGradient></defs>',
        f'<ellipse cx="{cx}" cy="{number(cy)}" rx="44" ry="22" '
        'fill="url(#s)"/>',
        f'<path d="{path_of(outline)}" fill="{OUTLINE}" stroke="{OUTLINE}" '
        f'stroke-width="{OUTLINE_WIDTH}" stroke-linejoin="round"/>',
        # Each part also has a hairline of its own colour, which closes the
        # gaps that smoothing leaves between neighbours.
        *(f'<path d="{path_of(loops(ts))}" fill="{c}" stroke="{c}" '
          'stroke-width="0.3" stroke-linejoin="round" fill-rule="evenodd"/>'
          for c, ts in sorted(colours.items())),
        f'<path d="{lines_of(creases)}" fill="none" stroke="{OUTLINE}" '
        'stroke-opacity="0.45" stroke-width="0.8" stroke-linecap="round"/>',
        *(f'<path d="{lines_of(es)}" fill="none" stroke="{c}" '
          'stroke-width="0.8" stroke-linecap="round"/>'
          for c, es in sorted(lit.items())),
        '</svg>', ''])


def build(name, role, dark):
    p = Model(dark)
    SETS[name][role](p)
    # A dark face shines; one with skin has dark eyes, also for Black.
    if dark and 'skin' in p.cubes.values():
        for c, m in p.cubes.items():
            if m == 'eye':
                p.cubes[c] = 'dark'
    return p


def main():
    for name, roles in SETS.items():
        (OUT / name).mkdir(parents=True, exist_ok=True)
        for role in roles:
            for colour in 'wb':
                f = OUT / name / f'{colour}{role}.svg'
                f.write_text(svg(build(name, role, colour == 'b')),
                             encoding='utf-8', newline='\n')
    print('wrote', sum(len(r) for r in SETS.values()) * 2, 'pieces')


if __name__ == '__main__':
    main()
