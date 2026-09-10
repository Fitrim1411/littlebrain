// littlebrain hi-fi builder
//
// Draws the ten screens as native, editable Figma layers and wires the
// click-through prototype between them. Run once; everything it makes is
// ordinary Figma — auto-layout frames, real text, real vectors — so it can be
// edited by hand afterwards without going back to this file.
//
// Every string here is copied from the shipped app (SampleNotes,
// ReviewSettings, and the views themselves), not written for the mockup.

const W = 393, H = 852;

const C = {
  ground: "#F2F2F7", card: "#FFFFFF", sep: "#C6C6C8",
  ink: "#000000", sec: "#6C6C70", ter: "#8E8E93", chev: "#C4C4C7",
  blue: "#007AFF", green: "#34C759", gray: "#8E8E93",
  bar: "#F9F9F9", field: "#E4E4E6", fill: "#E9E9EB",
  night1: "#2A3742", night2: "#0D1116", brand: "#3F6C8C"
};

const warnings = [];

// ---------------------------------------------------------------- utilities

function num(v, fallback) { return v === undefined || v === null ? fallback : v; }

function rgb(hex) {
  const h = hex.replace("#", "");
  return {
    r: parseInt(h.substring(0, 2), 16) / 255,
    g: parseInt(h.substring(2, 4), 16) / 255,
    b: parseInt(h.substring(4, 6), 16) / 255
  };
}

function solid(hex, opacity) {
  return [{ type: "SOLID", color: rgb(hex), opacity: num(opacity, 1) }];
}

/// An auto-layout frame. Children are appended before sizing, because a
/// fixed size on an auto-layout frame has to be applied after its content
/// exists or the frame collapses.
function stack(name, o, kids) {
  o = o || {};
  const f = figma.createFrame();
  f.name = name;
  f.layoutMode = o.dir || "VERTICAL";
  f.primaryAxisSizingMode = "AUTO";
  f.counterAxisSizingMode = "AUTO";
  f.itemSpacing = num(o.gap, 0);
  f.paddingTop = num(o.pt, num(o.py, num(o.p, 0)));
  f.paddingBottom = num(o.pb, num(o.py, num(o.p, 0)));
  f.paddingLeft = num(o.pl, num(o.px, num(o.p, 0)));
  f.paddingRight = num(o.pr, num(o.px, num(o.p, 0)));
  f.fills = o.bg ? solid(o.bg, o.bgO) : [];
  if (o.radius) f.cornerRadius = o.radius;
  if (o.stroke) {
    f.strokes = solid(o.stroke, o.strokeO);
    f.strokeWeight = num(o.sw, 1);
    f.strokeAlign = "INSIDE";
  }
  if (o.align) f.counterAxisAlignItems = o.align;
  if (o.justify) f.primaryAxisAlignItems = o.justify;
  f.clipsContent = o.clip === true;
  (kids || []).forEach(function (k) { if (k) f.appendChild(k); });

  const horizontal = f.layoutMode === "HORIZONTAL";
  if (o.w) {
    if (horizontal) f.primaryAxisSizingMode = "FIXED"; else f.counterAxisSizingMode = "FIXED";
    f.resize(o.w, f.height);
  }
  if (o.h) {
    if (horizontal) f.counterAxisSizingMode = "FIXED"; else f.primaryAxisSizingMode = "FIXED";
    f.resize(f.width, o.h);
  }
  if (o.stretch) f.layoutAlign = "STRETCH";
  if (o.grow) f.layoutGrow = 1;
  return f;
}

function row(name, o, kids) {
  o = Object.assign({ dir: "HORIZONTAL", align: "CENTER" }, o || {});
  return stack(name, o, kids);
}

function txt(chars, o) {
  o = o || {};
  const t = figma.createText();
  t.fontName = { family: "Inter", style: o.style || "Regular" };
  t.characters = chars;
  t.fontSize = num(o.size, 17);
  t.fills = solid(o.color || C.ink, o.op);
  if (o.lh) t.lineHeight = { value: o.lh, unit: "PIXELS" };
  if (o.ls) t.letterSpacing = { value: o.ls, unit: "PIXELS" };
  t.textAutoResize = o.wrap ? "HEIGHT" : "WIDTH_AND_HEIGHT";
  if (o.wrap) t.layoutAlign = "STRETCH";
  if (o.grow) t.layoutGrow = 1;
  if (o.center) t.textAlignHorizontal = "CENTER";
  if (o.right) t.textAlignHorizontal = "RIGHT";
  t.name = o.name || (chars.length > 28 ? chars.substring(0, 28) + "…" : chars);
  return t;
}

function box(name, w, h, hex, radius, opacity) {
  const r = figma.createRectangle();
  r.name = name;
  r.resize(w, h);
  r.fills = hex ? solid(hex, opacity) : [];
  if (radius) r.cornerRadius = radius;
  return r;
}

/// A hairline that starts 16pt in, the way a grouped list inset does.
function sep() {
  const line = box("Line", 100, 0.5, C.sep);
  line.layoutGrow = 1;
  return stack("Separator", { dir: "HORIZONTAL", pl: 16, stretch: true }, [line]);
}

function spacer(h) { return box("Spacer", 1, h, null); }

// ------------------------------------------------------------------- icons
// Bodies use CUR where the current colour belongs, so one definition serves
// every tint.

const ICONS = {
  gear: '<circle cx="12" cy="12" r="3.1"/><circle cx="12" cy="12" r="7.3"/><path d="M12 2.6v2.1M12 19.3v2.1M2.6 12h2.1M19.3 12h2.1M5.4 5.4l1.5 1.5M17.1 17.1l1.5 1.5M18.6 5.4l-1.5 1.5M6.9 17.1l-1.5 1.5"/>',
  tray: '<path d="M3 14h5l1.4 2.6h5.2L16 14h5M4.8 14L6.6 4.8h10.8L19.2 14v4.6a1.6 1.6 0 0 1-1.6 1.6H6.4a1.6 1.6 0 0 1-1.6-1.6z"/>',
  trayfull: '<path d="M3 14h5l1.4 2.6h5.2L16 14h5M4.8 14L6.6 4.8h10.8L19.2 14v4.6a1.6 1.6 0 0 1-1.6 1.6H6.4a1.6 1.6 0 0 1-1.6-1.6z"/><path d="M8.4 8.2h7.2M9.2 11.1h5.6"/>',
  share: '<path d="M12 3v12M8.2 6.8L12 3l3.8 3.8M5.2 11.5v7.9a1.6 1.6 0 0 0 1.6 1.6h10.4a1.6 1.6 0 0 0 1.6-1.6v-7.9"/>',
  shuffle: '<path d="M3 6.5h3.6l9.8 11h4.2M3 17.5h3.6l3-3.4M13.4 9.9l3-3.4h4.2M18.3 3.4l2.9 3.1-2.9 3.1M18.3 14.4l2.9 3.1-2.9 3.1"/>',
  note: '<path d="M5.4 4h13.2v11.4L14 20H5.4z"/><path d="M18.6 15.4H14V20"/><path d="M8.4 8.4h7.2M8.4 11.8h5.4"/>',
  stack: '<path d="M12 2.8l8.4 4-8.4 4-8.4-4z"/><path d="M3.6 11.4l8.4 4 8.4-4M3.6 15.8l8.4 4 8.4-4"/>',
  chevr: '<path d="M9 4.5l7.5 7.5L9 19.5"/>',
  chevl: '<path d="M15 4.5L7.5 12l7.5 7.5"/>',
  chevud: '<path d="M8 10l4-4 4 4M8 14l4 4 4-4"/>',
  search: '<circle cx="10.5" cy="10.5" r="6.8"/><path d="M15.6 15.6L21 21"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  refresh: '<path d="M20 12a8 8 0 1 1-2.6-5.9"/><path d="M20.2 4.2v4.6h-4.6"/>',
  undo: '<path d="M4 12a8 8 0 1 0 2.6-5.9"/><path d="M3.8 4.2v4.6h4.6"/>',
  check: '<path d="M4.5 12.6l5 5L20 6.8"/>',
  ellipsis: '<circle cx="12" cy="12" r="9.2"/><circle cx="7.9" cy="12" r="1.15" fill="CUR" stroke="none"/><circle cx="12" cy="12" r="1.15" fill="CUR" stroke="none"/><circle cx="16.1" cy="12" r="1.15" fill="CUR" stroke="none"/>',
  circ: '<circle cx="12" cy="12" r="9.2"/>',
  checkf: '<circle cx="12" cy="12" r="10" fill="CUR" stroke="none"/><path d="M7.2 12.3l3.2 3.2 6.4-6.6" stroke="#FFFFFF" stroke-width="2.1"/>',
  lock: '<rect x="5" y="10.6" width="14" height="10.2" rx="2.6"/><path d="M8.2 10.6V7.9a3.8 3.8 0 0 1 7.6 0v2.7"/>',
  wifi: '<path d="M2.4 8.6a15 15 0 0 1 19.2 0M5.6 12.4a10.2 10.2 0 0 1 12.8 0M8.9 16.2a5.2 5.2 0 0 1 6.2 0" stroke-width="2"/><circle cx="12" cy="19.4" r="1.4" fill="CUR" stroke="none"/>',
  cell: '<rect x="1.5" y="14" width="3.6" height="6" rx="1" fill="CUR" stroke="none"/><rect x="7.2" y="10.6" width="3.6" height="9.4" rx="1" fill="CUR" stroke="none"/><rect x="12.9" y="7.2" width="3.6" height="12.8" rx="1" fill="CUR" stroke="none"/><rect x="18.6" y="3.8" width="3.6" height="16.2" rx="1" fill="CUR" stroke="none"/>',
  batt: '<rect x="1" y="7.6" width="24" height="12.8" rx="4" stroke-width="1.6"/><rect x="3.2" y="9.8" width="17" height="8.4" rx="2.2" fill="CUR" stroke="none"/><path d="M27 12.4v3.2" stroke-width="3"/>',
  bullets: '<circle cx="4.4" cy="6.6" r="1.3" fill="CUR" stroke="none"/><circle cx="4.4" cy="12" r="1.3" fill="CUR" stroke="none"/><circle cx="4.4" cy="17.4" r="1.3" fill="CUR" stroke="none"/><path d="M9 6.6h11M9 12h11M9 17.4h11"/>',
  rects: '<rect x="3.2" y="7.4" width="12.6" height="10.2" rx="2"/><path d="M7.6 7.4V6.4a2 2 0 0 1 2-2h9.2a2 2 0 0 1 2 2v7.2a2 2 0 0 1-2 2h-1.2"/>',
  copy: '<rect x="8.4" y="3.4" width="12.2" height="15.2" rx="2.6"/><path d="M15.6 20.6H5.9a2.5 2.5 0 0 1-2.5-2.5V7.6"/>',
  msg: '<path d="M12 3.6c5 0 9 3.3 9 7.5s-4 7.5-9 7.5a11 11 0 0 1-2.6-.3l-4.4 2 1.2-3.3C3.9 15.6 3 13.5 3 11.1c0-4.2 4-7.5 9-7.5z" fill="CUR" stroke="none"/>',
  mail: '<rect x="2.5" y="5" width="19" height="14" rx="3" fill="CUR" stroke="none"/><path d="M4.5 8l7.5 5.4L19.5 8" stroke="#FFFFFF" stroke-width="1.8"/>'
};

const ICON_VIEWBOX = { batt: "0 0 30 24" };

function icon(name, size, color, weight) {
  const body = ICONS[name];
  if (!body) { warnings.push("Ikon tidak dikenal: " + name); return box("ic/" + name, size, size, null); }
  const vb = ICON_VIEWBOX[name] || "0 0 24 24";
  const ratio = name === "batt" ? 30 / 24 : 1;
  const svg =
    '<svg xmlns="http://www.w3.org/2000/svg" width="' + (size * ratio) + '" height="' + size +
    '" viewBox="' + vb + '" fill="none" stroke="' + color +
    '" stroke-width="' + num(weight, 1.7) + '" stroke-linecap="round" stroke-linejoin="round">' +
    body.split("CUR").join(color) + "</svg>";
  const node = figma.createNodeFromSvg(svg);
  node.name = "ic/" + name;
  return node;
}

// ------------------------------------------------------------- iOS chrome
// Absolute inside the screen, auto-layout inside themselves: the tab bar
// stays pinned to the bottom while a list still reflows when text is edited.

function place(parent, node, x, y, constraints) {
  parent.appendChild(node);
  node.x = x;
  node.y = y;
  if (constraints) node.constraints = constraints;
  return node;
}

function statusBar(time, onDark) {
  const tint = onDark ? "#FFFFFF" : C.ink;
  const f = figma.createFrame();
  f.name = "Status bar";
  f.layoutMode = "NONE";
  f.resize(W, 54);
  f.fills = [];
  place(f, txt(time, { size: 17, style: "Semi Bold", color: tint }), 34, 16);
  place(f, box("Dynamic Island", 125, 37, "#000000", 19), (W - 125) / 2, 11);
  const icons = row("Indicators", { gap: 7 }, [
    icon("cell", 15, tint), icon("wifi", 15, tint), icon("batt", 15, tint)
  ]);
  place(f, icons, W - 30 - icons.width, 19);
  return f;
}

function homeIndicator() {
  return box("Home indicator", 139, 5, "#000000", 2.5, 0.85);
}

function tabBar(active) {
  const item = function (name, iconName) {
    const on = name === active;
    const tint = on ? C.blue : C.ter;
    const f = stack("Tab · " + name, { gap: 3, align: "CENTER", grow: 1 }, [
      icon(iconName, 26, tint), txt(name, { size: 10, color: tint })
    ]);
    return f;
  };
  // Absolute, not auto-layout: a hairline appended to an auto-layout frame
  // becomes a layout item and pushes the tabs down instead of sitting on the
  // top edge.
  const bar = figma.createFrame();
  bar.name = "Tab bar";
  bar.layoutMode = "NONE";
  bar.resize(W, 83);
  bar.fills = solid(C.bar, 0.94);
  place(bar, box("Hairline", W, 0.5, "#3C3C43", 0, 0.29), 0, 0, { horizontal: "STRETCH", vertical: "MIN" });
  place(bar, row("Items", { gap: 0, w: W }, [item("Catatan", "note"), item("Leitner", "stack")]), 0, 9,
    { horizontal: "STRETCH", vertical: "MIN" });
  return bar;
}

/// Large-title navigation bar: a 44pt toolbar row, then the title under it.
function navLarge(title, trailing) {
  return stack("Nav · " + title, { w: W, px: 20, pb: 6 }, [
    row("Toolbar", { h: 44, stretch: true, justify: "MAX" }, trailing ? [trailing] : []),
    txt(title, { size: 34, style: "Bold", ls: 0.36 })
  ]);
}

function navInline(title, backLabel, trailing, out) {
  const bar = figma.createFrame();
  bar.name = "Nav · " + title;
  bar.layoutMode = "NONE";
  bar.resize(W, 44);
  bar.fills = solid(C.bar, 0.94);
  place(bar, box("Hairline", W, 0.5, "#3C3C43", 0, 0.29), 0, 43.5);
  const heading = txt(title, { size: 17, style: "Semi Bold", center: true });
  place(bar, heading, (W - heading.width) / 2, 12);
  if (backLabel) {
    const back = row("Kembali", { gap: 2 }, [icon("chevl", 17, C.blue, 2.4), txt(backLabel, { size: 17, color: C.blue })]);
    place(bar, back, 10, 11);
    if (out) out.back = back;
  }
  if (trailing) place(bar, trailing, W - 12 - trailing.width, 11);
  return bar;
}

function searchField() {
  return stack("Cari", { w: W - 32, h: 36, radius: 10, bg: C.field }, [
    row("Isi", { gap: 5, px: 8, stretch: true, grow: 1 }, [
      icon("search", 16, C.ter, 1.9), txt("Cari catatan", { size: 17, color: C.ter })
    ])
  ]);
}

// -------------------------------------------------------- list primitives

function group(name, kids) {
  return stack(name, { w: W - 40, radius: 12, bg: C.card, clip: true }, kids);
}

function header(text) {
  return txt(text, { size: 13, color: C.sec, name: "Header · " + text });
}

function footer(text) {
  return txt(text, { size: 13, color: C.sec, lh: 17.5, wrap: true, name: "Footer" });
}

function listRow(name, kids, opts) {
  opts = opts || {};
  return row(name, {
    stretch: true, px: 16, py: num(opts.py, 11), gap: num(opts.gap, 10), h: opts.h
  }, kids);
}

/// The left-hand column of a row: title on top, caption under it.
function rowText(title, caption, titleOpts) {
  const kids = [txt(title, Object.assign({ size: 17, wrap: true }, titleOpts || {}))];
  if (caption) kids.push(txt(caption, { size: 12, color: C.sec, wrap: true }));
  return stack("Teks", { gap: 4, grow: 1 }, kids);
}

function badge(text) {
  return stack("Badge", { radius: 20, px: 7, py: 2, bg: "#767680", bgO: 0.14 }, [
    txt(text, { size: 11, color: C.sec })
  ]);
}

function primaryButton(label, wide, gray) {
  return stack("Tombol · " + label, {
    radius: 14, py: 13, px: 16, bg: gray ? C.gray : C.blue,
    align: "CENTER", justify: "CENTER", stretch: wide
  }, [txt(label, { size: 17, style: "Semi Bold", color: "#FFFFFF" })]);
}

function smallButton(label) {
  return stack("Tombol · " + label, { radius: 10, py: 7, px: 16, bg: C.blue }, [
    txt(label, { size: 15, style: "Semi Bold", color: "#FFFFFF" })
  ]);
}

function tintedButton(name, kids, opacity) {
  const f = row(name, { radius: 12, px: 13, py: 9, gap: 10, bg: "#767680", bgO: 0.12, stretch: true, align: "MIN" }, kids);
  if (opacity !== undefined) f.opacity = opacity;
  return f;
}

function stepper() {
  return row("Stepper", { w: 94, h: 32, radius: 8, bg: "#767680", bgO: 0.12 }, [
    stack("−", { grow: 1, align: "CENTER", justify: "CENTER" }, [txt("−", { size: 17 })]),
    box("Pemisah", 0.5, 32, "#3C3C43", 0, 0.2),
    stack("+", { grow: 1, align: "CENTER", justify: "CENTER" }, [txt("+", { size: 17 })])
  ]);
}

function toggle(on) {
  const knob = box("Knob", 27, 27, "#FFFFFF", 13.5);
  const t = stack("Toggle", {
    w: 51, h: 31, radius: 16, bg: on ? C.green : C.fill, p: 2,
    justify: on ? "MAX" : "MIN", align: "CENTER", dir: "HORIZONTAL"
  }, [knob]);
  return t;
}

function progressBar(fraction) {
  const track = stack("Progress", { w: W - 72, h: 4, radius: 2, bg: "#787880", bgO: 0.2, clip: true, dir: "HORIZONTAL" }, [
    box("Isi", Math.max(2, (W - 72) * fraction), 4, C.blue, 2)
  ]);
  track.layoutAlign = "STRETCH";
  return track;
}

function screen(name, bg) {
  const f = figma.createFrame();
  f.name = name;
  f.resize(W, H);
  f.layoutMode = "NONE";
  f.clipsContent = true;
  f.fills = solid(bg || C.ground);
  return f;
}

const TOP = { horizontal: "STRETCH", vertical: "MIN" };
const BOTTOM = { horizontal: "STRETCH", vertical: "MAX" };

// =========================================================== the ten screens
// Each builder returns { f: <frame>, hits: { … } }. `hits` are the layers the
// prototype links hang off, so the wiring at the bottom names real buttons
// rather than invisible hotspots — a link stays attached when the button is
// moved or restyled.

function screenKosong() {
  const f = screen("02 · Kosong");
  const hits = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  const gear = icon("gear", 22, C.blue);
  place(f, navLarge("littlebrain", gear), 0, 54, TOP);
  place(f, searchField(), 16, 158, TOP);

  const empty = stack("Belum ada catatan", { gap: 8, align: "CENTER", w: 300 }, [
    icon("tray", 56, "#B9B9BE", 1.2),
    txt("Belum ada catatan", { size: 20, style: "Semi Bold" }),
    txt("Blok teks di app lain, lalu bagikan ke littlebrain.", {
      size: 15, color: C.sec, lh: 20, wrap: true, center: true
    })
  ]);
  place(f, empty, (W - 300) / 2, 330);
  hits.hint = empty;

  place(f, tabBar("Catatan"), 0, H - 83, BOTTOM);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

function screenShare() {
  const f = screen("01 · Share sheet", "#FFFFFF");
  const hits = {};

  const article = stack("Artikel Safari", { w: W - 44, gap: 12 }, [
    txt("id.wikipedia.org", { size: 15, color: C.ter }),
    txt("Jaringan nirkabel", { size: 26, style: "Bold", lh: 31, wrap: true }),
    txt("WiFi mengirim data lewat gelombang radio, bukan lewat kabel. Router menerima data dari internet melalui kabel, lalu memancarkannya sebagai gelombang ke sekitarnya, dan perangkatmu menangkapnya dengan antena kecil di dalamnya. Gelombang itu bekerja di dua frekuensi utama. Frekuensi 2,4 GHz merambat lebih jauh dan lebih tahan menembus tembok, tetapi lebih lambat dan lebih ramai karena banyak alat lain memakainya.",
      { size: 16, lh: 25, wrap: true, color: "#1C1C1E" })
  ]);
  place(f, article, 22, 60);
  place(f, box("Scrim", W, H, "#000000", 0, 0.32), 0, 0, { horizontal: "STRETCH", vertical: "STRETCH" });
  place(f, statusBar("9:41", true), 0, 0, TOP);

  const appIcon = function (label, bg, iconName, selected) {
    const tile = stack("Ikon", { w: 60, h: 60, radius: 15, bg: bg, align: "CENTER", justify: "CENTER" },
      [iconName === null ? txt("m.b", { size: 20, style: "Bold", color: "#FFFFFF" }) : icon(iconName, 27, "#FFFFFF")]);
    if (selected) {
      tile.strokes = solid(C.blue);
      tile.strokeWeight = 2.5;
      tile.strokeAlign = "OUTSIDE";
    }
    return stack("App · " + label, { gap: 6, align: "CENTER", w: 60 }, [
      tile, txt(label, { size: 11, center: true, style: selected ? "Semi Bold" : "Regular" })
    ]);
  };

  const littlebrain = appIcon("littlebrain", C.brand, null, true);
  hits.littlebrain = littlebrain;

  const sheet = stack("Share sheet", { w: W, radius: 14, bg: C.ground, pt: 10, pb: 34, gap: 0 }, [
    stack("Pegangan", { w: W, align: "CENTER", pb: 14 }, [box("Grabber", 36, 5, C.sep, 2.5)]),
    row("Sumber", { px: 16, gap: 12, stretch: true, pb: 18 }, [
      stack("Thumb", { w: 40, h: 40, radius: 9, bg: C.field, align: "CENTER", justify: "CENTER" }, [icon("note", 22, C.ter)]),
      stack("Judul", { gap: 2, grow: 1 }, [
        txt("Jaringan nirkabel", { size: 16, style: "Semi Bold" }),
        txt("Teks dipilih · Safari", { size: 13, color: C.sec })
      ])
    ]),
    row("Aplikasi", { px: 16, gap: 20, pb: 18, align: "MIN", stretch: true }, [
      appIcon("Pesan", C.green, "msg", false),
      appIcon("Mail", "#1D8FF5", "mail", false),
      littlebrain
    ]),
    stack("Aksi", { px: 16, stretch: true }, [
      group("Kartu aksi", [
        listRow("Salin", [rowText("Salin"), icon("copy", 22, C.sec)]),
        sep(),
        listRow("Tambah ke Bacaan", [rowText("Tambah ke Bacaan"), icon("tray", 22, C.sec)])
      ])
    ])
  ]);
  place(f, sheet, 0, H - sheet.height, BOTTOM);
  return { f: f, hits: hits };
}

function screenBeranda() {
  const f = screen("03 · Beranda");
  const hits = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  const gear = icon("gear", 22, C.blue);
  hits.gear = gear;
  place(f, navLarge("littlebrain", gear), 0, 54, TOP);
  place(f, searchField(), 16, 158, TOP);

  const mulai = smallButton("Mulai");
  hits.mulai = mulai;

  const noteRow = function (title, caption) {
    return listRow("Catatan · " + title, [
      stack("Teks", { gap: 4, grow: 1 }, [
        row("Judul", { gap: 6 }, [txt(title, { size: 17 }), badge("Contoh")]),
        txt(caption, { size: 12, color: C.sec })
      ]),
      icon("chevr", 16, C.chev, 2.2)
    ]);
  };
  const wifiRow = noteRow("Cara kerja WiFi", "2 kartu · box 1-2 · 2 hari lalu");
  hits.catatan = wifiRow;

  const leitnerTab = tabBar("Catatan");
  hits.tabLeitner = leitnerTab.findOne(function (n) { return n.name === "Tab · Leitner"; });

  const list = stack("Daftar", { w: W, px: 20, gap: 0 }, [
    group("Jatuh tempo", [
      listRow("Ringkasan", [
        stack("Isi", { gap: 12, grow: 1 }, [
          row("Judul", { gap: 8 }, [icon("trayfull", 22, C.ink), txt("4 kartu siap direview", { size: 17, style: "Semi Bold" })]),
          row("Aksi", { gap: 0 }, [mulai])
        ])
      ])
    ]),
    spacer(22),
    group("Cara menambah materi", [
      listRow("Petunjuk", [
        stack("Isi", { gap: 6, grow: 1 }, [
          row("Judul", { gap: 7 }, [icon("share", 16, C.blue, 1.9), txt("Menambah materi sendiri", { size: 15, style: "Semi Bold" })]),
          txt("Blok teks di app mana pun — Safari, Notes, chat — lalu Bagikan → littlebrain. Screenshot juga bisa; tulisannya dibaca otomatis.",
            { size: 13, color: C.sec, lh: 17.5, wrap: true })
        ])
      ])
    ]),
    spacer(24), header("Catatan"), spacer(7),
    group("Kartu catatan", [
      noteRow("Cara kerja sistem Leitner", "2 kartu · box 1 · 2 hari lalu"), sep(),
      wifiRow, sep(),
      noteRow("Beda RAM dan penyimpanan", "2 kartu · box 1 · 2 hari lalu")
    ]),
    spacer(22),
    group("Latihan", [
      listRow("Latihan bebas", [icon("shuffle", 22, C.blue), txt("Latihan bebas", { size: 17, color: C.blue })])
    ]),
    spacer(7),
    stack("Catatan kaki", { px: 16, stretch: true }, [
      footer("Jawab kartu apa pun, termasuk yang belum jatuh tempo. Jadwal Leitner-nya tidak bergeser.")
    ])
  ]);
  place(f, list, 0, 212, TOP);
  place(f, leitnerTab, 0, H - 83, BOTTOM);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

function screenDetail() {
  const f = screen("04 · Detail catatan");
  const hits = {};
  const out = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  place(f, navInline("Cara kerja WiFi", "littlebrain", null, out), 0, 54, TOP);
  hits.back = out.back;

  const cardRow = function (question, format, formatIcon, boxNumber) {
    return listRow("Kartu", [
      stack("Isi", { gap: 4, grow: 1 }, [
        txt(question, { size: 17, lh: 22, wrap: true }),
        row("Meta", { gap: 5 }, [icon(formatIcon, 13, C.sec, 2), txt(format + " · box " + boxNumber, { size: 12, color: C.sec })])
      ])
    ]);
  };

  const list = stack("Daftar", { w: W, px: 20, gap: 0 }, [
    spacer(18), header("Ringkasan"), spacer(7),
    group("Ringkasan", [listRow("Isi", [rowText("Cara kerja WiFi")])]),
    spacer(24), header("Kartu"), spacer(7),
    group("Kartu", [
      cardRow("Kenapa sinyal WiFi melemah di ruangan yang jauh dari router?", "Pilihan ganda", "bullets", 2), sep(),
      cardRow("Apa bedanya frekuensi 2,4 GHz dan 5 GHz pada WiFi?", "Flashcard", "rects", 1), sep(),
      listRow("Tambah kartu", [icon("plus", 16, C.blue, 2), txt("Tambah kartu", { size: 17, color: C.blue })]), sep(),
      listRow("Buat kartu lagi", [icon("refresh", 16, C.blue, 2), txt("Buat kartu lagi", { size: 17, color: C.blue })])
    ]),
    spacer(24), header("Teks asli"), spacer(7),
    group("Teks asli", [
      listRow("Isi", [txt("WiFi mengirim data lewat gelombang radio, bukan lewat kabel. Router menerima data dari internet melalui kabel, lalu memancarkannya sebagai gelombang ke sekitarnya…",
        { size: 16, lh: 22, wrap: true, color: "#1C1C1E", grow: 1 })])
    ]),
    spacer(7),
    stack("Catatan kaki", { px: 16, stretch: true }, [
      footer("Kalau teksnya salah dengar atau kepotong, betulkan di sini lalu buat kartunya lagi. Kartu lama tetap ada — hapus yang tidak kamu pakai.")
    ])
  ]);
  place(f, list, 0, 98, TOP);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

/// The lock screen. Shared by the unanswered and answered states, because the
/// only difference between them is what the extension is showing inside.
function lockScreen(name, cardBody) {
  const f = screen(name, C.night2);
  place(f, box("Langit", W, 520, C.night1, 0, 1), 0, 0, TOP);
  place(f, statusBar("18.00", true), 0, 0, TOP);

  const clock = stack("Jam", { w: W, gap: 0, align: "CENTER" }, [
    icon("lock", 22, "#FFFFFF"),
    spacer(6),
    txt("Rabu, 9 September", { size: 15, color: "#FFFFFF", op: 0.8, center: true }),
    txt("18.00", { size: 76, style: "Semi Bold", color: "#FFFFFF", ls: -1, center: true })
  ]);
  place(f, clock, 0, 62, TOP);

  const card = stack("Notifikasi", { w: W - 24, radius: 20, bg: "#FFFFFF", bgO: 0.94, clip: true }, [
    row("Kepala", { px: 16, pt: 11, pb: 6, gap: 7, stretch: true }, [
      stack("Ikon app", { w: 19, h: 19, radius: 5, bg: C.brand, align: "CENTER", justify: "CENTER" },
        [txt("mb", { size: 8, style: "Bold", color: "#FFFFFF" })]),
      txt("ME.BOOST", { size: 12.5, color: C.sec, ls: 0.5 }),
      stack("Kanan", { grow: 1, align: "MAX" }, [txt("sekarang", { size: 12.5, color: C.sec })])
    ]),
    cardBody
  ]);
  place(f, card, 12, 300, TOP);
  const indicator = homeIndicator();
  indicator.fills = solid("#FFFFFF", 0.9);
  place(f, indicator, (W - 139) / 2, H - 14, BOTTOM);
  return f;
}

function screenNotifikasi() {
  const hits = {};
  const options = [
    "Gelombang radionya melemah karena jarak dan dinding",
    "Kecepatan internet dari provider ikut menurun",
    "Router membagi kuota ke tiap ruangan",
    "Perangkat yang jauh diberi prioritas lebih rendah"
  ].map(function (label, i) {
    const b = tintedButton("Opsi " + (i + 1), [txt(label, { size: 15, lh: 20, color: C.blue, wrap: true, grow: 1 })]);
    if (i === 0) hits.jawab = b;
    return b;
  });

  const body = stack("Isi kartu", { px: 16, pb: 16, pt: 2, gap: 0, stretch: true }, [
    txt("Kartu 1 dari 3", { size: 12, color: C.sec }),
    spacer(7),
    txt("Kenapa sinyal WiFi melemah di ruangan yang jauh dari router?",
      { size: 17, style: "Semi Bold", lh: 22, wrap: true }),
    spacer(14),
    stack("Opsi", { gap: 8, stretch: true }, options)
  ]);
  return { f: lockScreen("05 · Notifikasi", body), hits: hits };
}

function screenNotifikasiDijawab() {
  const hits = {};
  const lanjut = tintedButton("Tombol · Lanjut", [
    txt("Lanjut", { size: 15, style: "Semi Bold", color: C.blue, grow: 1, center: true })
  ]);
  hits.lanjut = lanjut;

  const body = stack("Isi kartu", { px: 16, pb: 16, pt: 2, gap: 0, stretch: true }, [
    txt("Kartu 1 dari 3", { size: 12, color: C.sec }),
    spacer(7),
    txt("Kenapa sinyal WiFi melemah di ruangan yang jauh dari router?",
      { size: 17, style: "Semi Bold", lh: 22, wrap: true }),
    spacer(14),
    row("Vonis", { gap: 8, stretch: true }, [
      icon("checkf", 20, C.green),
      txt("Benar", { size: 16, style: "Semi Bold" })
    ]),
    spacer(8),
    txt("Yang melemah gelombangnya, bukan kecepatan internetnya.",
      { size: 15, color: C.sec, lh: 20, wrap: true }),
    spacer(14),
    lanjut
  ]);
  return { f: lockScreen("05b · Notifikasi dijawab", body), hits: hits };
}

function screenFlashcard() {
  const f = screen("06 · Flashcard", "#FFFFFF");
  const hits = {};
  const out = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  const nav = navInline("Kartu 2 dari 4", null, icon("ellipsis", 22, C.blue), out);
  nav.fills = solid("#FFFFFF");
  place(f, nav, 0, 54, TOP);
  const tutup = txt("Tutup", { size: 17, color: C.blue });
  place(nav, tutup, 16, 11);
  hits.tutup = tutup;

  const lupa = primaryButton("Lupa", false, true);
  const ingat = primaryButton("Ingat", false, false);
  lupa.layoutGrow = 1;
  ingat.layoutGrow = 1;
  hits.lupa = lupa;
  hits.ingat = ingat;

  const body = stack("Isi", { w: W, p: 20, gap: 24 }, [
    row("Sumber", { gap: 6 }, [icon("note", 14, C.sec, 2), txt("Cara kerja WiFi", { size: 12, color: C.sec })]),
    txt("Apa bedanya frekuensi 2,4 GHz dan 5 GHz pada WiFi?", { size: 20, style: "Semi Bold", lh: 26, wrap: true }),
    stack("Jawaban", { gap: 16, stretch: true }, [
      txt("2,4 GHz jangkauannya lebih jauh dan tahan menembus tembok, 5 GHz lebih cepat tapi jangkauannya pendek.",
        { size: 17, lh: 24, wrap: true }),
      txt("Selalu ada pertukaran antara jarak dan kecepatan.", { size: 16, color: C.sec, lh: 22, wrap: true })
    ]),
    txt("Tadi kamu ingat jawabannya?", { size: 16, color: C.sec }),
    row("Aksi", { gap: 12, stretch: true }, [lupa, ingat])
  ]);
  place(f, body, 0, 98, TOP);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

function screenPilihanGanda() {
  const f = screen("07 · Pilihan ganda", "#FFFFFF");
  const hits = {};
  const out = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  const nav = navInline("Kartu 3 dari 4", null, icon("ellipsis", 22, C.blue), out);
  nav.fills = solid("#FFFFFF");
  place(f, nav, 0, 54, TOP);
  const tutup = txt("Tutup", { size: 17, color: C.blue });
  place(nav, tutup, 16, 11);
  hits.tutup = tutup;

  const option = function (label, correct) {
    return tintedButton("Opsi", [
      icon(correct ? "checkf" : "circ", 16, correct ? C.ink : C.blue, 1.9),
      txt(label, { size: 16, lh: 21, color: C.blue, wrap: true, grow: 1 })
    ]);
  };

  const lanjut = primaryButton("Lanjut", true, false);
  hits.lanjut = lanjut;

  // Every option dims once one is chosen — the buttons really are disabled at
  // that point, so the mock shows it rather than tidying it away.
  const options = stack("Opsi", { gap: 10, stretch: true }, [
    option("RAM-nya kecil, jadi aplikasi harus bergantian dimuat", true),
    option("Penyimpanannya terlalu penuh oleh foto", false),
    option("Prosesor ikut melambat kalau penyimpanannya besar", false),
    option("Data di penyimpanan hilang setiap HP dimatikan", false)
  ]);
  options.opacity = 0.45;

  const body = stack("Isi", { w: W, p: 20, gap: 16 }, [
    row("Sumber", { gap: 6 }, [icon("note", 14, C.sec, 2), txt("Beda RAM dan penyimpanan", { size: 12, color: C.sec })]),
    txt("Kenapa HP dengan penyimpanan besar masih bisa terasa lambat?", { size: 20, style: "Semi Bold", lh: 26, wrap: true }),
    options,
    stack("Umpan balik", { gap: 12, stretch: true, pt: 6 }, [
      row("Vonis", { gap: 8 }, [icon("checkf", 22, C.green), txt("Benar", { size: 17, style: "Semi Bold" })]),
      txt("Penyimpanan itu lemarinya, RAM itu mejanya. Meja sempit bikin kerja bolak-balik.",
        { size: 16, color: C.sec, lh: 22, wrap: true }),
      txt("Kartu ini sekarang di kotak 2.", { size: 12, color: C.sec }),
      lanjut
    ])
  ]);
  place(f, body, 0, 98, TOP);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

function screenLeitner() {
  const f = screen("08 · Kotak Leitner");
  const hits = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  place(f, navLarge("Leitner", null), 0, 54, TOP);

  const counts = [6, 4, 3, 1, 2];
  const days = [1, 3, 7, 14, 30];
  const largest = 6;
  const boxRows = [];
  counts.forEach(function (count, i) {
    if (i > 0) boxRows.push(sep());
    boxRows.push(listRow("Kotak " + (i + 1), [
      stack("Isi", { gap: 7, grow: 1 }, [
        row("Judul", { stretch: true }, [
          txt("Kotak " + (i + 1), { size: 17, style: "Semi Bold", grow: 1 }),
          txt(count + " kartu", { size: 17, color: C.sec })
        ]),
        progressBar(count / largest),
        txt("Muncul lagi setelah " + days[i] + " hari", { size: 12, color: C.sec })
      ])
    ]));
  });

  const stuck = function (title, count) {
    return listRow("Stuck", [
      txt(title, { size: 17, grow: 1 }),
      txt(count + " kartu", { size: 17, color: C.sec })
    ]);
  };

  const tabs = tabBar("Leitner");
  hits.tabCatatan = tabs.findOne(function (n) { return n.name === "Tab · Catatan"; });

  const list = stack("Daftar", { w: W, px: 20, gap: 0 }, [
    group("Kotak", boxRows),
    spacer(7),
    stack("Catatan kaki", { px: 16, stretch: true }, [
      footer("Kartu naik satu kotak setiap kamu mengingatnya, dan kembali ke kotak 1 kalau lupa. Kartu tidak pernah dibuang.")
    ]),
    spacer(24), header("Masih di kotak 1"), spacer(7),
    group("Topik", [
      stuck("Cara kerja sistem Leitner", 3), sep(),
      stuck("Beda RAM dan penyimpanan", 2), sep(),
      stuck("Cara kerja WiFi", 1)
    ]),
    spacer(7),
    stack("Catatan kaki 2", { px: 16, stretch: true }, [
      footer("Yang bertahan di sini adalah yang paling perlu kamu ulang.")
    ])
  ]);
  place(f, list, 0, 152, TOP);
  place(f, tabs, 0, H - 83, BOTTOM);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

function screenPengaturan() {
  const f = screen("09 · Pengaturan");
  const hits = {};
  const out = {};
  place(f, statusBar("9:41"), 0, 0, TOP);
  place(f, navInline("Pengaturan", "littlebrain", null, out), 0, 54, TOP);
  hits.back = out.back;

  const hourRow = function (label, hour) {
    return listRow(label, [
      txt(label, { size: 17, grow: 1 }),
      txt(hour, { size: 17, color: C.sec }),
      icon("chevud", 16, C.chev, 2)
    ]);
  };

  const list = stack("Daftar", { w: W, px: 20, gap: 0 }, [
    spacer(14),
    group("Jeda", [listRow("Jeda pengingat", [txt("Jeda pengingat", { size: 17, grow: 1 }), toggle(false)], { py: 8 })]),
    spacer(7),
    stack("Kaki 1", { px: 16, stretch: true }, [footer("Kartu tetap menunggu, cuma tidak ada yang mengingatkan.")]),
    spacer(24), header("Pengingat"), spacer(7),
    group("Pengingat", [listRow("Pengingat per hari", [txt("Pengingat per hari: 3", { size: 17, grow: 1 }), stepper()], { py: 8 })]),
    spacer(7),
    stack("Kaki 2", { px: 16, stretch: true }, [footer("Sedikit interupsi, tapi tiap interupsi boleh panjang.")]),
    spacer(24), header("Jam pengiriman"), spacer(7),
    group("Jam", [hourRow("Pengingat 1", "12.00"), sep(), hourRow("Pengingat 2", "18.00"), sep(), hourRow("Pengingat 3", "21.00")]),
    spacer(24), header("Per sesi"), spacer(7),
    group("Sesi", [listRow("Maksimal kartu", [txt("Maksimal 5 kartu", { size: 17, grow: 1 }), stepper()], { py: 8 })]),
    spacer(7),
    stack("Kaki 3", { px: 16, stretch: true }, [
      footer("Berlaku untuk kartu yang dikirim lewat notifikasi dan untuk latihan bebas. Di dalam app kamu tetap bisa menghabiskan semuanya.")
    ]),
    spacer(24), header("Bahasa"), spacer(7),
    group("Bahasa", [listRow("Bahasa Indonesia", [txt("Bahasa Indonesia", { size: 17, grow: 1 }), txt("Terpasang", { size: 17, color: C.sec })])])
  ]);
  place(f, list, 0, 98, TOP);
  place(f, homeIndicator(), (W - 139) / 2, H - 14, BOTTOM);
  return { f: f, hits: hits };
}

// ============================================================ wiring & main

/// One prototype link. `dir` is the push direction, or null for an instant
/// swap (tab bars and in-place states, which iOS does not animate as a push).
///
/// Two shapes are tried: current Figma takes `actions` as an array, older
/// builds take a single `action`. Falling back rather than failing keeps the
/// ten screens — the expensive part — even where a link cannot be made.
async function link(from, to, dir) {
  if (!from || !to) { warnings.push("Link dilewati: layer atau layar tidak ada"); return; }
  const transition = dir === null ? null : {
    type: "PUSH", direction: dir, matchLayers: false,
    easing: { type: "EASE_OUT" }, duration: 0.3
  };
  const action = {
    type: "NODE", destinationId: to.id, navigation: "NAVIGATE",
    transition: transition, preserveScrollPosition: false
  };
  const trigger = { type: "ON_CLICK" };
  try {
    await from.setReactionsAsync([{ trigger: trigger, actions: [action] }]);
  } catch (e) {
    try {
      await from.setReactionsAsync([{ trigger: trigger, action: action }]);
    } catch (e2) {
      warnings.push("Link gagal dari “" + from.name + "”");
    }
  }
}

async function main() {
  await Promise.all(["Regular", "Medium", "Semi Bold", "Bold"].map(function (style) {
    return figma.loadFontAsync({ family: "Inter", style: style });
  }));

  const order = [
    ["02", screenKosong], ["01", screenShare], ["03", screenBeranda],
    ["04", screenDetail], ["09", screenPengaturan],
    ["06", screenFlashcard], ["07", screenPilihanGanda], ["08", screenLeitner],
    ["05", screenNotifikasi], ["05b", screenNotifikasiDijawab]
  ];

  // Start clear of whatever is already on the page.
  let originX = 0, originY = 0;
  figma.currentPage.children.forEach(function (n) {
    originX = Math.max(originX, n.x + n.width + 200);
  });

  const S = {};
  const made = [];
  order.forEach(function (entry, i) {
    const key = entry[0];
    try {
      const built = entry[1]();
      built.f.x = originX + (i % 5) * (W + 120);
      built.f.y = originY + Math.floor(i / 5) * (H + 200);
      figma.currentPage.appendChild(built.f);
      S[key] = built;
      made.push(built.f);
    } catch (e) {
      warnings.push("Layar " + key + " gagal dibuat: " + e.message);
    }
  });

  const hit = function (key, name) {
    return S[key] && S[key].hits ? S[key].hits[name] : null;
  };
  const frameOf = function (key) { return S[key] ? S[key].f : null; };

  const links = [
    ["02", "hint", "01", "LEFT"],
    ["01", "littlebrain", "03", "LEFT"],
    ["03", "gear", "09", "LEFT"],
    ["03", "catatan", "04", "LEFT"],
    ["03", "mulai", "06", "LEFT"],
    ["03", "tabLeitner", "08", null],
    ["04", "back", "03", "RIGHT"],
    ["09", "back", "03", "RIGHT"],
    ["08", "tabCatatan", "03", null],
    ["06", "ingat", "07", "LEFT"],
    ["06", "lupa", "07", "LEFT"],
    ["06", "tutup", "03", "RIGHT"],
    ["07", "lanjut", "03", "RIGHT"],
    ["07", "tutup", "03", "RIGHT"],
    ["05", "jawab", "05b", null],
    ["05b", "lanjut", "05", null]
  ];

  for (let i = 0; i < links.length; i++) {
    const l = links[i];
    await link(hit(l[0], l[1]), frameOf(l[2]), l[3]);
  }

  try {
    const starts = [];
    if (frameOf("02")) starts.push({ nodeId: frameOf("02").id, name: "Alur utama" });
    if (frameOf("05")) starts.push({ nodeId: frameOf("05").id, name: "Jawab dari notifikasi" });
    figma.currentPage.flowStartingPoints = starts;
  } catch (e) {
    warnings.push("Titik mulai prototype tidak bisa diatur — set manual di panel Prototype");
  }

  if (made.length) {
    figma.currentPage.selection = made;
    figma.viewport.scrollAndZoomIntoView(made);
  }

  const summary = made.length + " layar dibuat" +
    (warnings.length ? " · " + warnings.length + " catatan: " + warnings.join(" | ") : "");
  figma.closePlugin(summary);
}

main();
