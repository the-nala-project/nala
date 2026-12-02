import PDFKit
let a = CommandLine.arguments
guard let d = PDFDocument(url: URL(fileURLWithPath: a[1])) else { exit(1) }
var out = ""
for i in 0..<d.pageCount { out += (d.page(at: i)?.string ?? "") + "\n\u{0C}\n" }
try! out.write(toFile: a[2], atomically: true, encoding: .utf8)
