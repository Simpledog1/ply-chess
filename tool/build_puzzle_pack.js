// Builds Ply's starter puzzle pack from the official Lichess puzzle CSV
// (CC0). Usage:
//   node tool/build_puzzle_pack.js <lichess_db_puzzle.csv.zst> <out.csv>
//   node tool/build_puzzle_pack.js <lichess_db_puzzle.csv.zst> <out.csv> --extend <existing_pack.csv>
// Needs Node 22.15+ (zstd). The 1.4.0 pack was built from the 2026-11-01
// export (sha256 7b0d235fa40cfd7fdb7df1fec56a96b3b6ee1496b32ed2eb05be90d0ebf94253).
// Selection is deterministic (fixed seed) for a given export and version of
// this script.
//
// WARNING: the plain (non --extend) build no longer reproduces the 1.4.0
// pack. It now spreads puzzles by the app's motif priority (MOTIF_PRIORITY),
// not by the first listed theme, so it picks different puzzles and ids. Use
// --extend to grow the shipped pack; a plain build makes a different pack.
//
// --extend keeps every row of the existing pack, unchanged and first, then
// adds puzzles only for the themes the pack holds too few of (MIN_PER_THEME),
// from the same export and quality filters; when a theme cannot be filled
// that way, looser filters are used for that theme alone. Puzzle ids stay
// put, so progress saved against them is not disturbed.
const fs = require('fs');
const zlib = require('zlib');
const readline = require('readline');
const argv = process.argv.slice(2);
const extendAt = argv.indexOf('--extend');
const extendFile = extendAt >= 0 ? argv[extendAt + 1] : null;
if (extendAt >= 0 && !extendFile) throw new Error('--extend needs the existing pack file');
const [input, output] = argv.filter((a, i) => !a.startsWith('--') && i !== (extendAt < 0 ? -1 : extendAt + 1));

const BANDS = []; for (let r = 600; r < 2800; r += 100) BANDS.push(r);
const PER_BAND = 370, PER_THEME = 45;
const NON_MOTIF = new Set(['opening','middlegame','endgame','short','long','veryLong','oneMove','advantage','crushing','equality','mate','master','masterVsMaster','superGM','mateIn1','mateIn2','mateIn3','mateIn4','mateIn5']);
// Tactical motifs from most to least telling. Keep in step with
// `motifPriority` in lib/training/puzzle.dart (test/pack_coverage_test.dart
// checks it), so the pack is spread by the same main idea the app shows.
const MOTIF_PRIORITY = [
  'fork',
  'pin',
  'skewer',
  'discoveredAttack',
  'discoveredCheck',
  'doubleCheck',
  'deflection',
  'attraction',
  'clearance',
  'interference',
  'intermezzo',
  'xRayAttack',
  'capturingDefender',
  'sacrifice',
  'trappedPiece',
  'hangingPiece',
  'backRankMate',
  'smotheredMate',
  'defensiveMove',
  'quietMove',
  'zugzwang',
  'promotion',
  'underPromotion',
  'advancedPawn',
  'enPassant',
  'castling',
  'exposedKing',
  'attackingF2F7',
  'kingsideAttack',
  'queensideAttack',
];
// Same rule as `primaryThemeOf` in the app.
function primaryTheme(themes) {
  for (const t of MOTIF_PRIORITY) if (themes.includes(t)) return t;
  const other = themes.find((t) => !NON_MOTIF.has(t));
  if (other) return other;
  return themes.includes('mate') ? 'mate' : 'other';
}
// --extend: the fewest puzzles the pack should hold per theme.
const MAX_ADDED = 4500, PER_THEME_BAND = 12;
const MIN_PER_THEME = {};
for (const t of ['fork','pin','skewer','discoveredAttack','discoveredCheck','doubleCheck','deflection','attraction','clearance','interference','intermezzo','xRayAttack','capturingDefender','trappedPiece','hangingPiece','sacrifice','quietMove','defensiveMove','zugzwang','backRankMate','smotheredMate','anastasiaMate','arabianMate','bodenMate','operaMate','pillsburysMate','morphysMate','equality']) MIN_PER_THEME[t] = 150;
for (const t of ['promotion','enPassant','castling','advancedPawn','exposedKing']) MIN_PER_THEME[t] = 100;
MIN_PER_THEME.underPromotion = 20;
let seed = 20261102;
const rand = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
// Per band: reservoir per primary theme.
const res = BANDS.map(() => new Map());
let seen = 0, kept = 0;
// --extend: the existing pack, and per theme and band the rows to add
// (strict filters first; looser ones only where those fall short).
const existing = [], have = new Set(), haveCount = {};
if (extendFile) {
  for (const line of fs.readFileSync(extendFile, 'utf8').split(/\r?\n/).slice(1)) {
    if (!line) continue;
    existing.push(line);
    const f = line.split(',');
    have.add(f[0]);
    for (const t of f[7].split(' ')) haveCount[t] = (haveCount[t] || 0) + 1;
  }
}
const pool = { strict: new Map(), loose: new Map() };
function offer(kind, theme, band, row) {
  const key = theme + '|' + band;
  let r = pool[kind].get(key); if (!r) { r = { n: 0, items: [] }; pool[kind].set(key, r); }
  r.n++;
  if (r.items.length < PER_THEME_BAND) r.items.push(row);
  else { const j = Math.floor(rand() * r.n); if (j < PER_THEME_BAND) r.items[j] = row; }
}

// The file is pzstd output: each zstd frame is preceded by a skippable
// frame holding its size. Node's decoder rejects skippable frames, so feed
// only the real frames.
const { Readable } = require('stream');
let pending = 0;
function* frames2(buf) {
  let o = 0;
  while (o < buf.length) {
    const magic = buf.readUInt32LE(o);
    if ((magic & 0xFFFFFFF0) === 0x184D2A50) {
      const size = buf.readUInt32LE(o + 4);
      if (size === 4) { pending = buf.readUInt32LE(o + 8); }
      o += 8 + size; continue;
    }
    if (!pending) throw new Error('frame without size at ' + o);
    const end = o + pending; pending = 0;
    for (let i = o; i < end; i += 1 << 20) yield buf.subarray(i, Math.min(i + (1 << 20), end));
    o = end;
  }
}
const rl = readline.createInterface({ input: Readable.from(frames2(fs.readFileSync(input))).pipe(zlib.createZstdDecompress()), crlfDelay: Infinity });
rl.on('line', (line) => {
  if (line.startsWith('PuzzleId')) return;
  seen++;
  const f = line.split(',');
  const rating = +f[3], rd = +f[4], pop = +f[5], plays = +f[6];
  const moves = f[2].split(' ');
  // Strong puzzles are rarer: accept a little more rating uncertainty there.
  const strong = rating >= 2500;
  const band = Math.floor((rating - 600) / 100);
  if (band < 0 || band >= BANDS.length || moves.length > 10) return;
  const themes = f[7].split(' ');
  const row = [f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[8], ''].join(',');
  const strict = rd <= (strong ? 100 : 80) && pop >= (strong ? 80 : 85) && plays >= (strong ? 300 : 1000);
  if (extendFile) {
    if (have.has(f[0])) return;
    const loose = rd <= 120 && pop >= 50 && plays >= 100;
    for (const t of themes) {
      if (!(t in MIN_PER_THEME)) continue;
      if (strict) offer('strict', t, band, row);
      else if (loose) offer('loose', t, band, row);
    }
    return;
  }
  if (!strict) return;
  const motif = primaryTheme(themes);
  kept++;
  const m = res[band];
  let r = m.get(motif); if (!r) { r = { n: 0, items: [] }; m.set(motif, r); }
  r.n++;
  if (r.items.length < PER_THEME) r.items.push(row);
  else { const j = Math.floor(rand() * r.n); if (j < PER_THEME) r.items[j] = row; }
});
rl.on('close', () => {
  if (extendFile) return extend();
  const out = ['PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags'];
  const perBand = [];
  res.forEach((m) => {
    // Round-robin over themes so no single motif dominates a band.
    const lists = [...m.values()].map((r) => r.items.slice());
    const picked = [];
    while (picked.length < PER_BAND && lists.some((l) => l.length)) {
      for (const l of lists) { if (l.length && picked.length < PER_BAND) picked.push(l.pop()); }
    }
    perBand.push(picked.length);
    out.push(...picked);
  });
  fs.writeFileSync(output, out.join('\n') + '\n');
  console.log(JSON.stringify({ seen, eligible: kept, written: out.length - 1, perBand }));
});

// --extend: keep the existing rows, then fill each theme that is short, one
// puzzle per rating band in turn so the additions spread over all levels.
function extend() {
  const added = [], addedIds = new Set();
  const count = { ...haveCount };
  const take = (kind, t) => {
    const lists = BANDS.map((_, b) => (pool[kind].get(t + '|' + b) || { items: [] }).items.slice());
    while ((count[t] || 0) < MIN_PER_THEME[t] && added.length < MAX_ADDED && lists.some((l) => l.length)) {
      for (const l of lists) {
        if ((count[t] || 0) >= MIN_PER_THEME[t] || added.length >= MAX_ADDED) break;
        while (l.length) {
          const row = l.pop(), f = row.split(',');
          if (addedIds.has(f[0])) continue;
          addedIds.add(f[0]); added.push(row);
          for (const x of f[7].split(' ')) count[x] = (count[x] || 0) + 1;
          break;
        }
      }
    }
  };
  // Rarest themes first, so a shared puzzle goes where it is needed most.
  const order = Object.keys(MIN_PER_THEME).sort((a, b) => (haveCount[a] || 0) - (haveCount[b] || 0));
  for (const t of order) take('strict', t);
  const loosened = [];
  for (const t of order) {
    if ((count[t] || 0) < MIN_PER_THEME[t]) { loosened.push(t); take('loose', t); }
  }
  const header = 'PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags';
  fs.writeFileSync(output, [header, ...existing, ...added].join('\n') + '\n');
  const short = order.filter((t) => (count[t] || 0) < MIN_PER_THEME[t]).map((t) => t + ':' + (count[t] || 0));
  console.log(JSON.stringify({ seen, existing: existing.length, added: added.length, loosenedFor: loosened, stillShort: short }));
  console.log(order.map((t) => t + '=' + (count[t] || 0)).join(' '));
}
