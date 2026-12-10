#import "@preview/cetz:0.5.2"
#import "@preview/proxim:0.2.0"

#let _def-stroke = 1pt + black
#let styles = (
  noc-stroke: .5pt + luma(70%),
  core-fill: rgb(220, 220, 220),
  core-stroke: _def-stroke,
  core-label: black,
  mem-fill: rgb(80, 80, 80),
  mem-stroke: _def-stroke,
  mem-label: white,
  tcu-fill: green.lighten(70%),
  tcu-stroke: _def-stroke,
  app-fill: rgb(250, 250, 250),
  app-stroke: _def-stroke,
  kernel-fill: red.lighten(70%),
  tilemux-fill: rgb("a8c7e5"),
  unimux-fill: yellow.lighten(70%),
  ep-fill: white,
  ep-stroke: _def-stroke,
  ep-label: black,
  ep-size: .45em,
  xfer-stroke: 2pt + black,
)

/// Return the generated node name for the tile at `(column, row)`.
///
/// The grid helpers use these names as stable CeTZ anchors for later placement.
#let coord(column, row) = "tile-" + str(column) + "-" + str(row)

/// Create a tiled-layout configuration object.
///
/// - `columns`, `rows` -- Number of tiles in the grid.
/// - `width`, `height` -- Outer size of each tile.
/// - `tcu-width`, `tcu-height` -- Default TCU block size inside a tile.
/// - `pad` -- Inner padding used by content helpers.
/// - `gap` -- Spacing between tile sub-elements and between tiles.
#let new(
  columns,
  rows,
  width,
  height,
  tcu-width: 1.5,
  tcu-height: 1,
  pad: .2,
  gap: .3,
) = (
  columns: columns,
  rows: rows,
  width: width,
  height: height,
  tcu-width: tcu-width,
  tcu-height: tcu-height,
  gap: gap,
  pad: pad,
)

/// Draw the tile grid and name every tile position.
///
/// `pos` is the anchor for the top-left tile. The helper creates one / `proxim.node` per grid cell
/// using the names from `coord(...)`, so later calls / such as `tile(...)` can place content into
/// the grid. Named arguments in / `..args` are forwarded to `proxim.node`.
#let grid(self, pos, stroke: none, ..args) = {
  assert(self.columns > 0, message: "Specify at least 1 column")
  assert(self.rows > 0, message: "Specify at least 1 row")

  let args = cetz.util.merge-dictionary((stroke: stroke), args.named())

  let tile(pos, name) = proxim.node(pos, [], width: self.width, height: self.height, name: name, ..args)

  tile(pos, coord(0, 0))
  for c in range(1, self.columns) {
    tile((east-of: (coord(c - 1, 0), self.gap)), coord(c, 0))
  }
  for r in range(1, self.rows) {
    tile((south-of: (coord(0, r - 1), self.gap)), coord(0, r))
    for c in range(1, self.columns) {
      tile((east-of: (coord(c - 1, r), self.gap)), coord(c, r))
    }
  }
}

/// Draw the NoC mesh around the current grid.
///
/// The mesh consists of three parallel horizontal and vertical lines per row and / column. The
/// generated line have names of the form "noc-x<pos>-<no>" and "noc-y<pos>-<no>", where / <pos> is
/// the x/y position in the grid ((0,0) being the top left) and <no> the number of the line / (0, 1,
/// or 2). These names can be used to draw communication channels on the NoC.
#let noc(
  self,
  stroke: styles.noc-stroke,
  gap: .12,
  overhang: .3,
) = {
  for i in (-1, 0, 1) {
    for r in range(0, self.rows) {
      cetz.draw.line(
        (rel: (-overhang, i * gap - self.gap / 2), to: coord(0, r) + ".south-west"),
        (rel: (2 * overhang, i * gap - self.gap / 2), to: coord(self.columns - 1, r) + ".south-east"),
        stroke: stroke,
        name: "noc-y" + str(r) + "-" + str(i + 1),
      )
    }
    for c in range(0, self.columns) {
      cetz.draw.line(
        (rel: (i * gap + self.gap / 2, overhang), to: coord(c, 0) + ".north-east"),
        (rel: (i * gap + self.gap / 2, -overhang * 2), to: coord(c, self.rows - 1) + ".south-east"),
        stroke: stroke,
        name: "noc-x" + str(c) + "-" + str(i + 1),
      )
    }
  }
}

/// Draw a generic compute-unit block.
///
/// By default the CU spans the tile width minus the configured horizontal pad. / `label-stroke`
/// controls the text color. Named arguments in `..args` are / forwarded to `proxim.node`.
#let cu(self, pos, label: [], width: auto, height: auto, label-stroke: black, ..args) = {
  let width = if width == auto { self.width - self.pad * 2 } else { width }
  let height = if height == auto { self.height } else { height }
  let args = cetz.util.merge-dictionary(
    (
      radius: 1pt,
      width: width,
      height: height,
    ),
    args.named(),
  )
  proxim.node(pos, text(fill: label-stroke, label), ..args)
}

/// Draw a default CPU-style compute unit labeled `Core`.
#let cu-core(self, pos, ..args) = {
  let args = cetz.util.merge-dictionary(
    (
      fill: styles.core-fill,
      stroke: styles.core-stroke,
      label-stroke: styles.core-label,
      label: [Core],
    ),
    args.named(),
  )
  cu(self, pos, ..args)
}

/// Draw a memory-style compute unit labeled `DRAM`.
#let cu-mem(self, pos, ..args) = {
  let args = cetz.util.merge-dictionary(
    (
      fill: styles.mem-fill,
      stroke: styles.mem-stroke,
      label-stroke: styles.mem-label,
      label: [DRAM],
    ),
    args.named(),
  )
  cu(self, pos, ..args)
}

/// Draw a RoT-based compute unit layout.
///
/// The block contains a right-hand core area with an inner `RoT` box plus a
/// left-hand `SHA-3` / `SPM` split. When `unimux` is `true`, an additional
/// `UniMux` block is inserted below the RoT label.
#let cu-rot(
  self,
  pos,
  name: none,
  width: auto,
  height: auto,
  fill: styles.core-fill,
  stroke: styles.core-stroke,
  label-stroke: styles.core-label,
  unimux: false,
) = {
  let width = if width == auto { self.width - self.pad * 2 } else { width }
  let height = if height == auto { self.height - self.tcu-height - self.gap * 2 } else { height }
  let side-gap = .15
  let left-width = (width - side-gap) / 2
  let right-width = width - left-width - side-gap
  let inner-gap = .2
  let half-height = (height - inner-gap) / 2

  let def-style = (radius: 1pt, fill: fill, stroke: stroke)
  let mem-style = (radius: 1pt, fill: styles.mem-fill, stroke: styles.mem-stroke)

  cetz.draw.group(name: name, {
    proxim.node(pos, [], width: width, height: height, stroke: none, name: "outer")
    proxim.node((in-east: "outer"), [], width: right-width, height: height, name: "core", ..def-style)
    proxim.node(
      (in-center: ("core", inner-gap)),
      text(fill: label-stroke)[RoT],
      radius: 1pt,
      fill: styles.app-fill,
      stroke: stroke,
      width: right-width - self.pad,
      height: height - self.pad,
      body-pos: if unimux { "north" } else { "center" },
      body-dist: if unimux { .4 } else { 0 },
      name: "rot",
    )
    if unimux {
      proxim.node(
        (in-south: ("rot", inner-gap / 2)),
        text(size: .6em)[UniMux],
        radius: 1pt,
        fill: styles.unimux-fill,
        stroke: stroke,
        width: right-width - inner-gap * 2,
      )
    }
    proxim.node(
      (west-of: ("core", side-gap, "top")),
      text(fill: label-stroke)[SHA-3],
      width: left-width,
      height: half-height,
      name: "sha",
      ..def-style,
    )
    proxim.node(
      (west-of: ("core", side-gap, "bottom")),
      text(fill: styles.mem-label)[SPM],
      width: left-width,
      height: half-height,
      ..mem-style,
    )
  })
}

#let _badge(body) = context {
  let glyph-width = measure(body).width
  let available-width = .8 * text.size
  let size = if glyph-width > available-width {
    text.size * (available-width / glyph-width)
  } else {
    text.size
  }
  box(
    width: 1em,
    height: 1em,
    fill: styles.app-fill,
    stroke: .5pt,
    place(center + horizon, text(size: size, body)),
  )
}

/// Draw a TCU block.
///
/// The upper-right badges show `locked` (`true` for a lock, `false` for an empty
/// square) and `generation` (a non-negative integer). `none` omits either badge.
/// Named arguments in `..args` are forwarded to `proxim.node`.
#let tcu(self, pos, label: [TCU], locked: none, generation: none, ..args) = {
  assert(locked == none or type(locked) == bool, message: "locked must be a boolean or none")
  assert(
    generation == none or (type(generation) == int and generation >= 0),
    message: "generation must be a non-negative integer or none",
  )

  let args = cetz.util.merge-dictionary(
    (
      radius: 1pt,
      fill: styles.tcu-fill,
      stroke: styles.tcu-stroke,
      width: self.tcu-width,
      height: self.tcu-height,
    ),
    args.named(),
  )
  // Match Proxim's default rect name when the caller doesn't name the TCU.
  let name = args.at("name", default: "__r__")
  let has-badges = locked != none or generation != none
  let label = text(size: .9em, label)
  if not has-badges or "body-pos" in args {
    proxim.node(pos, label, ..args)
  } else {
    let angle = args.at("body-angle", default: 0deg)
    let inset = args.at("inset", default: .3em)
    let alignment = args.at("body-align", default: center)
    let body = box(inset: inset, rotate(angle, label))
    cetz.draw.get-ctx(ctx => {
      // match proxim's rotated auto size
      let (width, height) = cetz.util.measure(ctx, rotate(angle, reflow: true, body))
      proxim.node(
        pos,
        [],
        ..args,
        width: if args.width == auto { width } else { args.width },
        height: if args.height == auto { height } else { args.height },
        inset: 0pt,
      )
      cetz.draw.group(cetz.draw.content(
        (name + ".north", 60%, name + ".south"),
        align(alignment, body),
        anchor: "center",
      ))
    })
  }

  if has-badges {
    // include ascender and descender, otherwise lock does not look centered vertically
    let lock = text(top-edge: "ascender", bottom-edge: "descender", emoji.lock)
    let badges = stack(
      dir: ltr,
      if locked != none { _badge(if locked { lock } else { [] }) },
      if generation != none { _badge([#generation]) },
    )
    // Keep the overlay's temporary rect from replacing the unnamed TCU's anchors.
    cetz.draw.group(proxim.node(
      (in-north-east: name), text(size: .8em, badges),
      fill: none, stroke: none, inset: 0pt,
    ))
  }
}

/// Populate one grid cell with a CU, an optional TCU, and an optional NoC link.
///
/// `pos` is a `(column, row)` pair into the grid created by `grid(...)`. The / resulting content is
/// wrapped in a CeTZ group named `name`, which exposes child / nodes such as `name + ".cu"` and
/// `name + ".tcu"`.
///
/// - `cu-func` -- Function used to draw the compute unit, or `none`.
/// - `tcu-func` -- Function used to draw the TCU, or `none`.
/// - `id` -- Non-negative tile ID, or `none` to hide the label (the default).
/// - `connect-to-noc` -- Whether to add the vertical CU/TCU link and the TCU's
///   connection to the generated NoC row.
#let tile(
  self,
  pos,
  name,
  cu-func: cu-core,
  tcu-func: tcu,
  id: none,
  connect-to-noc: true,
) = {
  assert(
    id == none or (type(id) == int and id >= 0),
    message: "Tile ID must be a non-negative integer or none",
  )
  let (column, row) = pos
  let c = coord(column, row)
  cetz.draw.group(name: name, {
    proxim.node(
      (in-center: c),
      [],
      width: self.width,
      height: self.height,
      stroke: none,
      name: "border",
    )
    if cu-func != none {
      cu-func(
        self,
        (in-north: (c, self.gap)),
        height: self.height - self.tcu-height - self.gap * 3,
        name: "cu",
      )
      if tcu-func != none {
        tcu-func(
          self,
          (south-of: ("cu", self.gap, "right")),
          height: self.tcu-height,
          name: "tcu",
        )
        if connect-to-noc {
          proxim.edge("tcu", "cu", routing: "vertical")
          cetz.draw.line("tcu.south", ("tcu.south", "|-", "noc-y" + str(row) + "-1"))
          cetz.draw.circle(("tcu.south", "|-", "noc-y" + str(row) + "-1"), radius: 2pt, fill: black)
        }
      }
    }
    if id != none {
      proxim.node(
        (in-south-west: (c, (self.pad, self.gap))),
        body-pos: "south-west",
        inset: 0pt,
        stroke: none,
        fill: none,
        name: "id",
        [Tile #id],
      )
    }
  })
}

/// Populate the grid from an array of tile definitions.
///
/// Each entry must be a dictionary with a `name` key and may override `cu` and `tcu`
/// with drawing functions or `none`. Entries are placed row-major from the top-left.
/// `numbered: true` assigns IDs in placement order, starting at one. An entry's
/// `id` (including `none`) takes precedence over any shared or automatic ID.
/// Extra named arguments are forwarded to `tile(...)`.
#let tiles(self, tiles, numbered: false, ..args) = {
  assert(type(tiles) == array)
  let options = args.named()
  let (x, y) = (0, 0)
  for (index, t) in tiles.enumerate() {
    assert(type(t) == dictionary)
    let (name, cu-func, tcu-func) = (
      t.at("name"),
      t.at("cu", default: cu-core),
      t.at("tcu", default: tcu),
    )
    let default-id = if numbered { index + 1 } else { none }
    let id = t.at("id", default: options.at("id", default: default-id))
    tile(self, (x, y), name, cu-func: cu-func, tcu-func: tcu-func, ..(options + (id: id)))

    x += 1
    if x == self.columns {
      x = 0
      y += 1
    }
  }
}

#let _mux-presets = (
  tilemux: (label: [TileMux], fill: styles.tilemux-fill),
  unimux: (label: [UniMux], fill: styles.unimux-fill),
)

#let _apps(self, tile, labels, mux, options) = {
  let count = labels.len()
  assert(count > 0, message: "Specify at least one application")
  assert(mux == none or mux in _mux-presets, message: "mux must be none, \"tilemux\", or \"unimux\"")

  let box-style = (radius: 1pt, fill: styles.app-fill, stroke: styles.app-stroke)
  let fill = options.remove("fill", default: styles.app-fill)
  let fills = if type(fill) == array { fill } else { (fill,) * count }
  assert(fills.len() == count, message: "Provide one fill per application label")

  let cu = tile + ".cu"
  cetz.draw.get-ctx(ctx => {
    let (cu-width, cu-height) = proxim.coord.resolve-node-size(ctx, 100%, 100%, relative-to: cu)
    let pad = calc.min(cetz.util.resolve-number(ctx, self.pad), cu-width / 4, cu-height / 4)
    let inner-width = cu-width - 2 * pad
    let inner-height = cu-height - 2 * pad
    let column-gap = calc.min(pad, inner-width / (2 * count))
    let dims = (
      width: (inner-width - (count - 1) * column-gap) / count,
      height: if mux == none { inner-height } else { (inner-height - pad) / 2 },
    )
    let app-style = cetz.util.merge-dictionary(box-style + dims, options)
    // Outer placements can't resolve percentages; both app dimensions refer to the CU.
    if type(app-style.width) == ratio { app-style.width = float(app-style.width * cu-width) }
    if type(app-style.height) == ratio { app-style.height = float(app-style.height * cu-height) }

    if mux == none and count == 1 {
      return proxim.node((in-center: cu), labels.first(), ..app-style, fill: fills.first())
    }

    let name = app-style.remove("name", default: tile + "-app")
    let pos = (in-south-west: (cu, pad))
    if mux != none {
      let preset = _mux-presets.at(mux)
      let mux-name = name + "-mux"
      let mux-style = box-style + (fill: preset.fill, width: inner-width, height: app-style.height)
      proxim.node((in-south: (cu, pad)), preset.label, name: mux-name, ..mux-style)
      let alignment = if count == 1 { "center" } else { "left" }
      pos = (north-of: (mux-name, pad, alignment))
    }

    for (index, label) in labels.enumerate() {
      let app-name = if count == 1 { name } else { name + "-" + str(index) }
      proxim.node(pos, label, name: app-name, ..app-style, fill: fills.at(index))
      pos = (east-of: (app-name, column-gap))
    }
  })
}

/// Draw an application box inside the CU of a tile created by `tile(...)` or `tiles(...)`.
///
/// `mux: "tilemux"` or `mux: "unimux"` adds a bar below the app. With `mux: none`
/// (the default), the app is centered. Named arguments in `..args` style the app
/// node. Percentage dimensions are relative to the CU; a `height` override also
/// sets the mux bar's height.
#let app(self, tile, label, mux: none, ..args) = {
  _apps(self, tile, (label,), mux, args.named())
}

/// Draw one application label or an array of labels side by side in one tile.
///
/// Defaults to `mux: "tilemux"`; also accepts `"unimux"` or `none`. Pass a common
/// `fill` or one fill per label. Other options work as in `app(...)` and apply to
/// every app box. An explicit `name` prefixes multiple apps (`name-0`, `name-1`,
/// ...) and the mux (`name-mux`).
#let shared-app(self, tile, labels, mux: "tilemux", ..args) = {
  let labels = if type(labels) == array { labels } else { (labels,) }
  _apps(self, tile, labels, mux, args.named())
}

/// Draw a labeled endpoint marker.
///
/// The endpoint is rendered as a small circle at `anchor` with its label centered / on top. Named
/// arguments in `..args` are forwarded to `cetz.draw.circle`.
#let ep(self, anchor, label, name, label-stroke: styles.ep-label, ..args) = {
  let args = cetz.util.merge-dictionary(
    (radius: styles.ep-size, fill: styles.ep-fill, stroke: styles.ep-stroke),
    args.named(),
  )
  cetz.draw.circle(anchor, name: name, ..args)
  cetz.draw.content(anchor, text(size: .6em, fill: label-stroke)[#label])
}

/// Draw a transfer line using the package's default transfer stroke.
///
/// Positional arguments are forwarded as line coordinates; named arguments are / forwarded as
/// `cetz.draw.line` style options.
#let transfer(self, ..args) = {
  let args = arguments(
    ..args.pos(),
    ..cetz.util.merge-dictionary(
      (stroke: styles.xfer-stroke),
      args.named(),
    ),
  )
  cetz.draw.line(..args)
}
