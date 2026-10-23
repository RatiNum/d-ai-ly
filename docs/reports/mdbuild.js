// mdbuild.js — 간이 마크다운 → Word(docx-js) 변환기.
//   node mdbuild.js <input.md> <output.docx> "<header text>"
// 지원: TITLE:, SUBTITLE:, # / ## / ###, 문단, - 불릿, 1. 번호, | 표 |, WIDTHS: a,b,c
//       ![w=640](path.png), > 주석, PAGEBREAK, **굵게**
const fs = require("fs");
const path = require("path");
const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell, WidthType,
  AlignmentType, BorderStyle, ShadingType, LevelFormat, Header, Footer,
  PageNumber, VerticalAlign, ImageRun, PageBreak,
} = require("docx");

const [,, INPUT, OUTPUT, HEADER_TEXT] = process.argv;
const FONT = process.env.DOC_FONT || "맑은 고딕";
const fonts = { ascii: FONT, hAnsi: FONT, eastAsia: FONT, cs: FONT };
const BODY = 21;   // 10.5pt
const SMALL = 18;  // 9pt (표)
const ACCENT = "1F3A5F";
const LINE = "BFC7D1";
const HEAD_FILL = "E8EEF5";
const PAGE_W = 11906, MARGIN = 963, CONTENT_W = PAGE_W - 2 * MARGIN; // 9980

// **굵게** 인라인 지원
function runs(text, o = {}) {
  const out = [];
  const re = /\*\*(.+?)\*\*/g;
  let last = 0, m;
  while ((m = re.exec(text))) {
    if (m.index > last) out.push(new TextRun({ text: text.slice(last, m.index), font: fonts, size: o.size || BODY, color: o.color, italics: o.italics }));
    out.push(new TextRun({ text: m[1], font: fonts, size: o.size || BODY, bold: true, color: o.color, italics: o.italics }));
    last = m.index + m[0].length;
  }
  if (last < text.length) out.push(new TextRun({ text: text.slice(last), font: fonts, size: o.size || BODY, color: o.color, italics: o.italics }));
  return out;
}

const para = (text, o = {}) => new Paragraph({
  children: runs(text, o),
  spacing: { before: o.before ?? 0, after: o.after ?? 100, line: o.line ?? 300, lineRule: "auto" },
  alignment: o.align || AlignmentType.BOTH,
  numbering: o.numbering,
  indent: o.indent,
  keepNext: o.keepNext,
});

const title = (t) => new Paragraph({
  children: [new TextRun({ text: t, font: fonts, size: 40, bold: true, color: ACCENT })],
  spacing: { before: 0, after: 40, line: 276, lineRule: "auto" }, alignment: AlignmentType.LEFT,
});
const title2 = (t) => new Paragraph({
  children: [new TextRun({ text: t, font: fonts, size: 28, bold: true, color: ACCENT })],
  spacing: { before: 0, after: 80, line: 276, lineRule: "auto" }, alignment: AlignmentType.LEFT,
});
const subtitle = (t) => new Paragraph({
  children: [new TextRun({ text: t, font: fonts, size: 22, color: "4B5563" })],
  spacing: { before: 0, after: 200 }, alignment: AlignmentType.LEFT,
  border: { bottom: { style: BorderStyle.SINGLE, size: 8, color: ACCENT, space: 4 } },
});
const h1 = (t) => new Paragraph({
  children: [new TextRun({ text: t, font: fonts, size: 27, bold: true, color: ACCENT })],
  spacing: { before: 260, after: 100, line: 340, lineRule: "auto" }, keepNext: true,
  border: { bottom: { style: BorderStyle.SINGLE, size: 6, color: ACCENT, space: 2 } },
});
const h2 = (t) => new Paragraph({
  children: [new TextRun({ text: t, font: fonts, size: 23, bold: true, color: ACCENT })],
  spacing: { before: 180, after: 70, line: 320, lineRule: "auto" }, keepNext: true,
});
const h3 = (t) => new Paragraph({
  children: [new TextRun({ text: t, font: fonts, size: 21, bold: true })],
  spacing: { before: 120, after: 50 }, keepNext: true,
});

const border = { style: BorderStyle.SINGLE, size: 4, color: LINE };
const borders = { top: border, bottom: border, left: border, right: border };
function cell(text, width, head) {
  return new TableCell({
    width: { size: width, type: WidthType.DXA }, borders,
    shading: head ? { type: ShadingType.CLEAR, fill: HEAD_FILL, color: "auto" } : undefined,
    verticalAlign: VerticalAlign.CENTER,
    margins: { top: 50, bottom: 50, left: 80, right: 80 },
    children: [new Paragraph({
      children: runs(text, { size: SMALL }),
      spacing: { before: 0, after: 0, line: 260, lineRule: "auto" }, alignment: AlignmentType.LEFT,
    })],
  });
}
function table(widths, rows) {
  return new Table({
    width: { size: widths.reduce((a, b) => a + b, 0), type: WidthType.DXA },
    columnWidths: widths,
    rows: rows.map((r, i) => new TableRow({
      tableHeader: i === 0, cantSplit: true,
      children: r.map((c, j) => cell(c, widths[j], i === 0)),
    })),
  });
}
function image(spec, file) {
  const buf = fs.readFileSync(file);
  // PNG IHDR: width @16, height @20
  const pw = buf.readUInt32BE(16), ph = buf.readUInt32BE(20);
  const maxW = Number((spec.match(/w=(\d+)/) || [])[1] || 640);
  const maxH = Number((spec.match(/h=(\d+)/) || [])[1] || 420);
  let w = maxW, h = Math.round(ph * (maxW / pw));
  if (h > maxH) { h = maxH; w = Math.round(pw * (maxH / ph)); }
  return new Paragraph({
    children: [new ImageRun({ type: "png", data: buf, transformation: { width: w, height: h } })],
    alignment: AlignmentType.CENTER, spacing: { before: 60, after: 60 },
  });
}

function splitRow(line) {
  return line.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map((s) => s.trim());
}

function parse(md) {
  const lines = md.split("\n");
  const out = [];
  let meta = { title: null, title2: null, subtitle: null };
  let widths = null;
  let paraBuf = [];
  let tableGap = -1;
  const flushPara = () => {
    if (paraBuf.length) { out.push(para(paraBuf.join(" "))); paraBuf = []; }
  };
  for (let i = 0; i < lines.length; i++) {
    const raw = lines[i];
    const line = raw.trimEnd();
    if (!line.trim()) { flushPara(); continue; }
    if (line.startsWith("TITLE:")) { meta.title = line.slice(6).trim(); continue; }
    if (line.startsWith("TITLE2:")) { meta.title2 = line.slice(7).trim(); continue; }
    if (line.startsWith("SUBTITLE:")) { meta.subtitle = line.slice(9).trim(); continue; }
    if (line.startsWith("WIDTHS:")) { widths = line.slice(7).split(",").map((s) => Number(s.trim())); continue; }
    if (line === "PAGEBREAK") { flushPara(); out.push(new Paragraph({ children: [new PageBreak()] })); continue; }
    if (line.startsWith("### ")) { flushPara(); out.push(h3(line.slice(4))); continue; }
    if (line.startsWith("## ")) { flushPara(); out.push(h2(line.slice(3))); continue; }
    if (line.startsWith("# ")) { flushPara(); out.push(h1(line.slice(2))); continue; }
    if (line.startsWith("> ")) { flushPara(); out.push(para(line.slice(2), { color: "4B5563", size: 19, italics: false, indent: { left: 240 } })); continue; }
    const img = line.match(/^!\[(.*?)\]\((.+?)\)$/);
    if (img) { flushPara(); out.push(image(img[1], path.resolve(path.dirname(INPUT), img[2]))); continue; }
    if (line.startsWith("- ")) {
      flushPara();
      out.push(para(line.slice(2), { numbering: { reference: "bullets", level: 0 }, after: 60 }));
      continue;
    }
    const num = line.match(/^(\d+)\. (.*)$/);
    if (num) {
      flushPara();
      out.push(para(`${num[1]}. ${num[2]}`, { indent: { left: 360, hanging: 300 }, after: 60 }));
      continue;
    }
    if (line.startsWith("|")) {
      flushPara();
      const rows = [];
      while (i < lines.length && lines[i].trim().startsWith("|")) {
        const r = splitRow(lines[i]);
        if (!r.every((c) => /^:?-+:?$/.test(c))) rows.push(r);
        i++;
      }
      i--;
      const cols = rows[0].length;
      let w = widths && widths.length === cols ? widths : Array(cols).fill(Math.floor(CONTENT_W / cols));
      widths = null;
      out.push(table(w, rows));
      out.push(new Paragraph({ children: [], spacing: { before: 0, after: 60 } }));
      tableGap = out.length - 1;
      continue;
    }
    paraBuf.push(line.trim());
  }
  flushPara();
  // 표로 끝나는 문서는 표 뒤 빈 줄만 다음 쪽으로 넘어가 빈 쪽이 생길 수 있어 1pt 높이로 줄인다
  if (tableGap === out.length - 1) out[tableGap] = new Paragraph({ children: [], spacing: { before: 0, after: 0, line: 20, lineRule: "exact" } });
  const head = [];
  if (meta.title) head.push(title(meta.title));
  if (meta.title2) head.push(title2(meta.title2));
  if (meta.subtitle) head.push(subtitle(meta.subtitle));
  return [...head, ...out];
}

const children = parse(fs.readFileSync(INPUT, "utf8"));
const doc = new Document({
  styles: { default: { document: { run: { font: fonts, size: BODY } } } },
  numbering: { config: [{ reference: "bullets", levels: [{ level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 360, hanging: 240 } } } }] }] },
  sections: [{
    properties: { page: { size: { width: PAGE_W, height: 16838 }, margin: { top: 1100, bottom: 1000, left: MARGIN, right: MARGIN, header: 500, footer: 500 } } },
    headers: { default: new Header({ children: [new Paragraph({
      children: [new TextRun({ text: HEADER_TEXT || "", font: fonts, size: 17, color: "6B7280" })],
      alignment: AlignmentType.RIGHT,
      border: { bottom: { style: BorderStyle.SINGLE, size: 4, color: LINE, space: 2 } },
    })] }) },
    footers: { default: new Footer({ children: [new Paragraph({
      alignment: AlignmentType.CENTER,
      children: [new TextRun({ children: [PageNumber.CURRENT, " / ", PageNumber.TOTAL_PAGES], font: fonts, size: 17, color: "6B7280" })],
    })] }) },
    children,
  }],
});
Packer.toBuffer(doc).then((b) => { fs.writeFileSync(OUTPUT, b); console.log("wrote", OUTPUT, b.length); });
