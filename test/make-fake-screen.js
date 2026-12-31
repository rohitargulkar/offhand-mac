// Draws a fake 1440x900-point (2880x1800-pixel) "screen" with targets at known positions,
// so Offhand can be tested in dry-run mode without touching the real screen.
//   osascript -l JavaScript make-fake-screen.js out.png
// Known targets (screen points, top-left origin):
//   "Continue" button  x 980-1180, y 620-680  (center 1080, 650)
//   "Cancel" button    x 760-940,  y 620-680  (center 850, 650)
//   "Promo code" field x 260-700,  y 360-410  (center 480, 385)
ObjC.import('AppKit');

function run(argv) {
  var out = argv[0] || 'fake-screen.png', W = 1440, H = 900, S = 2;
  var rep = $.NSBitmapImageRep.alloc
    .initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(
      null, W * S, H * S, 8, 4, true, false, $.NSDeviceRGBColorSpace, 0, 0);
  rep.setSize({ width: W, height: H });
  var ctx = $.NSGraphicsContext.graphicsContextWithBitmapImageRep(rep);
  $.NSGraphicsContext.saveGraphicsState;
  $.NSGraphicsContext.setCurrentContext(ctx);

  function rect(x, y, w, h) { return { origin: { x: x, y: H - y - h }, size: { width: w, height: h } }; }
  function color(r, g, b) { return $.NSColor.colorWithSRGBRedGreenBlueAlpha(r, g, b, 1); }
  function box(x, y, w, h, c, radius) {
    c.setFill;
    $.NSBezierPath.bezierPathWithRoundedRectXRadiusYRadius(rect(x, y, w, h), radius || 0, radius || 0).fill;
  }
  function text(s, x, y, size, c, bold) {
    var font = bold ? $.NSFont.boldSystemFontOfSize(size) : $.NSFont.systemFontOfSize(size);
    var attrs = $.NSDictionary.dictionaryWithObjectsForKeys($([font, c]), $([$.NSFontAttributeName, $.NSForegroundColorAttributeName]));
    $(s).drawAtPointWithAttributes({ x: x, y: H - y - size * 1.25 }, attrs);
  }

  box(0, 0, W, H, color(0.22, 0.36, 0.55));                          // desktop
  box(0, 0, W, 24, color(0.93, 0.93, 0.93));                         // menu bar
  text('Fake Browser    File    Edit    View    Window    Help', 40, 3, 13, color(0.1, 0.1, 0.1));
  box(220, 120, 1000, 640, color(1, 1, 1), 12);                      // window
  box(220, 120, 1000, 36, color(0.9, 0.9, 0.92), 12);                // title bar
  text('Checkout - Order #1234', 600, 128, 15, color(0.2, 0.2, 0.2), true);
  text('Review your order', 260, 190, 30, color(0.1, 0.1, 0.1), true);
  text('1 x Skydiving goggles .......... $42.00', 260, 260, 20, color(0.2, 0.2, 0.2));
  text('Promo code', 260, 330, 16, color(0.35, 0.35, 0.35));
  box(260, 360, 440, 50, color(0.55, 0.55, 0.6), 8);                 // field border
  box(262, 362, 436, 46, color(1, 1, 1), 7);                         // field
  text('Enter promo code', 276, 372, 18, color(0.65, 0.65, 0.65));
  box(760, 620, 180, 60, color(0.85, 0.85, 0.87), 10);               // Cancel
  text('Cancel', 818, 636, 20, color(0.15, 0.15, 0.15), true);
  box(980, 620, 200, 60, color(0.0, 0.45, 0.95), 10);                // Continue
  text('Continue', 1033, 636, 20, color(1, 1, 1), true);

  $.NSGraphicsContext.restoreGraphicsState;
  var png = rep.representationUsingTypeProperties(4 /* PNG */, $.NSDictionary.dictionary);
  png.writeToFileAtomically($(out), true);
  return 'wrote ' + out;
}
