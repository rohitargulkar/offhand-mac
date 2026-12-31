// plain.js PRINTER_JS FILE: a Markdown file as printer.js would hand it to the bubble
ObjC.import('Foundation');
function load(p) { return $.NSString.stringWithContentsOfFileEncodingError($(p), $.NSUTF8StringEncoding, null).js; }
function run(argv) { return new Function(load(argv[0]) + '\nreturn plain;')()(load(argv[1])); }
