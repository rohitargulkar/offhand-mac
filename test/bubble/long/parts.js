// parts.js BUBBLE_JS FILE: the bubble of a plain text and how long each stays up, one per line: SECONDS<tab>TEXT
ObjC.import('Foundation');
function load(p) { return $.NSString.stringWithContentsOfFileEncodingError($(p), $.NSUTF8StringEncoding, null).js; }
function run(argv) {
  var cap = new Function(load(argv[0]) + '\nreturn { numbered: numbered, stay: stay };')();
  return cap.numbered(load(argv[1]).trim(), 167).map(function (c, i, all) { return (cap.stay(c, i === all.length - 1) / 1000).toFixed(2) + '\t' + c.replace(/\u00A0/g, ' '); }).join('\n');
}
