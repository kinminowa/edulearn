// Converts the Chapter 4 / Appendix C Markdown into a Word file in the NTC sample-template style.
// Usage: node md2docx.js <input.md> <output.docx> [--appendix]
const fs = require('fs');
const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell, WidthType, ShadingType, AlignmentType,
  Header, Footer, PageNumber, BorderStyle, LevelFormat, HeadingLevel, PageBreak, VerticalAlign, TableLayoutType,
} = require('docx');

const [input, output] = process.argv.slice(2);
const isAppendix = process.argv.includes('--appendix');
const lines = fs.readFileSync(input, 'utf8').replace(/\r/g, '').split('\n');
const BODY = 'Times New Roman', TABLE_FONT = 'Arial', TEXT_W = 9360;
const yellow = 'yellow';

// ---------- inline: **bold**, *italic*, `code`, [to be filled in ...] highlighted ----------
function runs(text, base = {}) {
  const out = [];
  const re = /(\*\*[^*]+\*\*|`[^`]+`|\*[^*\s][^*]*\*|\[(?:to be filled in|proposed|Start date|End date|Name[^\]]*|Position|Name of adviser|surname|Correction[^\]]*|Summary[^\]]*|In progress)[^\]]*\])/g;
  let last = 0, m;
  while ((m = re.exec(text))) {
    if (m.index > last) out.push(new TextRun({ text: text.slice(last, m.index), ...base }));
    const t = m[0];
    if (t.startsWith('**')) out.push(...runs(t.slice(2, -2), { ...base, bold: true }));
    else if (t.startsWith('`')) out.push(new TextRun({ text: t.slice(1, -1), ...base, font: 'Consolas', size: Math.max((base.size || 24) - 2, 16) }));
    else if (t.startsWith('[')) out.push(new TextRun({ text: t, ...base, highlight: yellow }));
    else out.push(new TextRun({ text: t.slice(1, -1), ...base, italics: true }));
    last = m.index + t.length;
  }
  if (last < text.length) out.push(new TextRun({ text: text.slice(last), ...base }));
  return out;
}

// ---------- tables ----------
function splitRow(line) {
  return line.trim().replace(/^\|/, '').replace(/\|$/, '').split('|').map(c => c.trim());
}
function columnWidths(header, rows) {
  // Weight each column by its typical text length, with sensible minimums for short columns.
  const n = header.length;
  const weight = header.map((h, i) => {
    const lens = [h.length, ...rows.map(r => (r[i] || '').length)].sort((a, b) => a - b);
    const typical = lens[Math.floor(lens.length * 0.75)];
    return Math.max(typical, /^(ID|No\.|5|4|3|2|1|Scale|N|WM|Item|Status)$/.test(h) ? 4 : 8);
  });
  // Short columns get fixed widths so IDs ("UT-08") and "Status" never break inside a word.
  const FIXED = { 'ID': 780, 'Status': 1080, 'No.': 640, 'Scale': 760, 'Item': 1500, 'N': 560, 'WM': 700,
    'Number of Respondents': 1700, 'Percentage': 1300, 'Mean Range': 1700, 'Tested By': 1400 };
  const fixed = header.map(h => FIXED[h] ?? null);
  const flexW = weight.map((w, i) => (fixed[i] ? 0 : Math.sqrt(w)));
  const total = flexW.reduce((a, b) => a + b, 0);
  const free = TEXT_W - fixed.reduce((a, b) => a + (b || 0), 0);
  let widths = header.map((_, i) => fixed[i] ?? Math.round((flexW[i] / total) * free));
  // Rating columns (5..1) of the questionnaire stay narrow and equal.
  if (header.slice(-5).join() === '5,4,3,2,1') {
    const rate = 560; widths = widths.map((w, i) => (i >= n - 5 ? rate : w));
    const rest = TEXT_W - rate * 5, other = widths.slice(0, n - 5), sum = other.reduce((a, b) => a + b, 0);
    other.forEach((w, i) => { widths[i] = Math.round((w / sum) * rest); });
  }
  widths[widths.length - 1] += TEXT_W - widths.reduce((a, b) => a + b, 0);
  return widths;
}
function table(block) {
  const header = splitRow(block[0]);
  const rows = block.slice(2).map(splitRow);
  const widths = columnWidths(header, rows);
  const small = header.length >= 6 ? 17 : 19;
  const border = { style: BorderStyle.SINGLE, size: 4, color: '808080' };
  const keepTogether = rows.length <= 10; // short tables stay on one page
  const cell = (text, i, head, keep) => new TableCell({
    width: { size: widths[i], type: WidthType.DXA },
    margins: { top: 50, bottom: 50, left: 80, right: 80 },
    verticalAlign: VerticalAlign.CENTER,
    shading: head ? { type: ShadingType.CLEAR, color: 'auto', fill: 'D9E2D9' } : undefined,
    borders: { top: border, bottom: border, left: border, right: border },
    children: [new Paragraph({ keepNext: keep, spacing: { before: 0, after: 0, line: 240 },
      alignment: head || /^(\d|ST-|UT-|IT-|[A-Z]{2}\d|Pass|Fail)/.test(text) && text.length < 14 ? AlignmentType.CENTER : AlignmentType.LEFT,
      children: runs(text, { font: TABLE_FONT, size: small, bold: head || undefined }) })],
  });
  return new Table({
    width: { size: TEXT_W, type: WidthType.DXA }, columnWidths: widths, layout: TableLayoutType.FIXED,
    rows: [new TableRow({ tableHeader: true, cantSplit: true, children: header.map((h, i) => cell(h, i, true, true)) }),
      ...rows.map((r, ri) => new TableRow({ cantSplit: true, children: header.map((_, i) => cell(r[i] ?? '', i, false, keepTogether && ri < rows.length - 1)) }))],
  });
}

// ---------- block parsing ----------
const children = [];
const para = (text, opts = {}) => new Paragraph({
  alignment: opts.align ?? AlignmentType.JUSTIFIED, spacing: { before: 0, after: 160, line: 360 },
  indent: opts.indent, keepNext: opts.keepNext, children: runs(text, opts.base || {}) });

for (let i = 0; i < lines.length; i++) {
  const line = lines[i];
  if (!line.trim()) continue;
  if (line.startsWith('|')) {
    const block = []; while (i < lines.length && lines[i].startsWith('|')) block.push(lines[i++]); i--;
    children.push(table(block));
    children.push(new Paragraph({ spacing: { before: 0, after: 200 }, children: [] }));
    continue;
  }
  if (line.startsWith('> ')) {          // note to the proponents: yellow, boxed
    const block = []; while (i < lines.length && lines[i].startsWith('>')) block.push(lines[i++].replace(/^>\s?/, '')); i--;
    for (const b of block.filter(x => x.trim())) {
      const bullet = b.startsWith('- ');
      children.push(new Paragraph({
        spacing: { before: 0, after: 80, line: 276 }, alignment: AlignmentType.LEFT,
        shading: { type: ShadingType.CLEAR, color: 'auto', fill: 'FFF2CC' },
        border: { left: { style: BorderStyle.SINGLE, size: 18, color: 'BF9000', space: 6 } },
        indent: { left: bullet ? 360 : 120 },
        children: runs((bullet ? '•  ' : '') + b.replace(/^- /, ''), { font: BODY, size: 21, italics: true }) }));
    }
    children.push(new Paragraph({ spacing: { after: 120 }, children: [] }));
    continue;
  }
  if (line.trim() === '---') { children.push(new Paragraph({ children: [new PageBreak()] })); continue; }
  const h = line.match(/^(#{1,4})\s+(.*)$/);
  if (h) {
    const level = h[1].length, text = h[2];
    if (level === 1) children.push(new Paragraph({ heading: HeadingLevel.TITLE, alignment: AlignmentType.CENTER, children: runs(text) }));
    else children.push(new Paragraph({ heading: level === 2 ? HeadingLevel.HEADING_1 : level === 3 ? HeadingLevel.HEADING_2 : HeadingLevel.HEADING_3, children: runs(text) }));
    continue;
  }
  if (/^\s{2,}☐/.test(line)) {                       // checkbox choices under a question
    children.push(new Paragraph({ indent: { left: 1080 }, spacing: { before: 0, after: 80, line: 300 }, children: runs(line.trim()) }));
    continue;
  }
  const bullet = line.match(/^(\s*)[-*] (.*)$/);
  if (bullet) {
    children.push(new Paragraph({ numbering: { reference: 'bullets', level: bullet[1].length >= 2 ? 1 : 0 },
      spacing: { before: 0, after: 80, line: 300 }, alignment: AlignmentType.LEFT, children: runs(bullet[2]) }));
    continue;
  }
  const numbered = line.match(/^(\d+)\. (.*)$/);
  if (numbered) {
    children.push(new Paragraph({ numbering: { reference: 'numbers', level: 0 }, spacing: { before: 0, after: 80, line: 300 },
      alignment: AlignmentType.LEFT, children: runs(numbered[2]) }));
    continue;
  }
  if (/^\*\*Table \d/.test(line.trim())) {          // table caption, kept with its table
    children.push(new Paragraph({ keepNext: true, spacing: { before: 120, after: 100 }, alignment: AlignmentType.LEFT,
      children: runs(line.trim()) }));
    continue;
  }
  if (/^\s{2,}WM =/.test(line)) {                     // the formula, centred
    children.push(new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 60, after: 160 },
      children: [new TextRun({ text: line.trim(), italics: true, size: 26 })] }));
    continue;
  }
  if (/^\*[^*].*\*$/.test(line.trim())) {             // italic closing line
    children.push(para(line.trim(), { align: AlignmentType.CENTER }));
    continue;
  }
  children.push(para(line.trim()));
}

// ---------- document ----------
const headerLine = (text, opts = {}) => new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 0, after: 0 },
  children: [new TextRun({ text, font: BODY, size: opts.size || 20, bold: opts.bold })] });
const doc = new Document({
  creator: 'EduLearn proponents', title: isAppendix ? 'Appendix C. Software Product Quality Evaluation Questionnaire' : 'Chapter 4: 4.4 Software Testing Plan and 4.5 UAT and Evaluation',
  styles: {
    default: { document: { run: { font: BODY, size: 24 } } },
    paragraphStyles: [
      { id: 'Title', name: 'Title', basedOn: 'Normal', next: 'Normal', run: { font: BODY, size: 28, bold: true },
        paragraph: { spacing: { before: 0, after: 240 }, keepNext: true, alignment: AlignmentType.CENTER } },
      { id: 'Heading1', name: 'Heading 1', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { font: BODY, size: 26, bold: true },
        paragraph: { spacing: { before: 360, after: 160 }, keepNext: true, outlineLevel: 0 } },
      { id: 'Heading2', name: 'Heading 2', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { font: BODY, size: 24, bold: true },
        paragraph: { spacing: { before: 280, after: 140 }, keepNext: true, outlineLevel: 1 } },
      { id: 'Heading3', name: 'Heading 3', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { font: BODY, size: 24, bold: true, italics: true },
        paragraph: { spacing: { before: 200, after: 120 }, keepNext: true, outlineLevel: 2 } },
    ],
  },
  numbering: { config: [
    { reference: 'bullets', levels: [
      { level: 0, format: LevelFormat.BULLET, text: '•', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 720, hanging: 360 } } } },
      { level: 1, format: LevelFormat.BULLET, text: '◦', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 1260, hanging: 360 } } } }] },
    { reference: 'numbers', levels: [
      { level: 0, format: LevelFormat.DECIMAL, text: '%1.', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 720, hanging: 360 } } } }] },
  ] },
  sections: [{
    properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 1440, right: 1440, bottom: 1440, left: 1440, header: 708, footer: 708 } } },
    headers: { default: new Header({ children: [
      headerLine('NATIONAL TEACHERS COLLEGE', { bold: true, size: 22 }),
      headerLine('School of Arts, Sciences and Technology'),
      new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 0, after: 120 },
        border: { bottom: { style: BorderStyle.SINGLE, size: 6, color: '1F4E3D', space: 4 } },
        children: [new TextRun({ text: 'Bachelor of Science in Information Technology', font: BODY, size: 20 })] }),
    ] }) },
    footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.RIGHT,
      children: [new TextRun({ children: ['Page ', PageNumber.CURRENT], font: BODY, size: 20 })] })] }) },
    children,
  }],
});
Packer.toBuffer(doc).then(buf => { fs.writeFileSync(output, buf); console.log('wrote', output, buf.length, 'bytes'); });
