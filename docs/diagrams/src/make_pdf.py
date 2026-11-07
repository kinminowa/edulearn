"""Builds EduLearn-System-Diagrams.pdf: a cover/contents page followed by every diagram page.

Usage: python make_pdf.py   (needs draw.io Desktop and pypdf)
"""
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_diagrams as bd  # noqa: E402  (building the pages has no side effects)
from pypdf import PdfReader, PdfWriter  # noqa: E402

EXE = r"C:\Program Files\draw.io\draw.io.exe"
OUT = bd.OUT


def cover() -> "bd.Page":
    p = bd.Page("cover", "EduLearn Classroom System — System Diagrams",
                f"Drawn from the source code and database migrations at commit {bd.COMMIT} ({bd.DATE}). "
                "Implemented features only; planned items are dashed and labelled. See README.md for sources and open questions.")
    rows, n = [], 2
    for fname, pages in bd.FILES.items():
        for pg in pages:
            rows.append((n, pg.title))
            n += 1
    half = (len(rows) + 1) // 2
    for col, chunk in enumerate((rows[:half], rows[half:])):
        x = 60 + col * 780
        p.text("Contents", x, 130, 300, 30, size=16, bold=True, align="left") if col == 0 else None
        for i, (num, title) in enumerate(chunk):
            y = 175 + i * 34
            p.text(f"{num}", x, y, 40, 28, size=13, align="right", color="#546E7A")
            p.text(title, x + 56, y, 680, 28, size=13, align="left")
    notes = ("Conventions\n"
             "• DFDs use Gane & Sarson symbols. Numbering: 0 = context, 1.0–6.0 = Level 0, x.y = Level 1, x.y.z = Level 2.\n"
             "• Child diagrams balance their parent: the same external flows and data stores appear at each level "
             "(composite flows are split at Level 1; see the data dictionary in README.md).\n"
             "• D1–D11 are logical data stores; each groups specific Supabase tables (listed in README.md).\n"
             "• Production backend = Supabase. Firebase Hosting only serves static files; legacy Firebase backend code is not deployed.\n"
             "• Colours: blue = student, green = teacher, orange = administrator, purple = shared Supabase services, grey = external.\n"
             "• No credentials, keys, real student data or private codes appear in these diagrams.")
    p.box(notes, 60, 640, 1530, 230, "external", "note", size=13)
    return p


def run(args):
    r = subprocess.run([EXE, *args], capture_output=True, text=True)
    return r.returncode


def main():
    tmp = Path(tempfile.mkdtemp(prefix="edulearn-pdf-", dir=str(OUT / "src")))
    try:
        cov = cover()
        cov_file = tmp / "00-cover.drawio"
        cov_file.write_text(f'<mxfile host="drawio" version="32.6.10">{cov.xml()}</mxfile>', encoding="utf-8")
        parts = [tmp / "00-cover.pdf"]
        run(["-x", "-f", "pdf", "-o", str(parts[0]), str(cov_file)])
        for fname in bd.FILES:
            out = tmp / f"{fname}.pdf"
            run(["-x", "-f", "pdf", "--all-pages", "-o", str(out), str(OUT / f"{fname}.drawio")])
            parts.append(out)
        w = PdfWriter()
        for part in parts:
            if not part.exists():
                raise SystemExit(f"missing export: {part.name}")
            for page in PdfReader(str(part)).pages:
                w.add_page(page)
        target = OUT / "EduLearn-System-Diagrams.pdf"
        with open(target, "wb") as fh:
            w.write(fh)
        print("pdf pages:", len(w.pages), "->", target)
    finally:
        for f in tmp.glob("*"):
            f.unlink()
        tmp.rmdir()


if __name__ == "__main__":
    main()
