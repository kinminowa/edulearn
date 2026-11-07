"""Generates the EduLearn draw.io diagrams from one verified system model.

Run:  python docs/diagrams/src/build_diagrams.py
The model below was checked against the source at the commit in COMMIT.
DFD balancing (context vs Level 0, Level 0 vs Level 1, Level 1 vs Level 2) is
verified automatically before any file is written.
"""
from __future__ import annotations
import html, json, sys
from collections import defaultdict
from pathlib import Path

COMMIT = "f4171aa"
DATE = "7 Nov 2026"
OUT = Path(__file__).resolve().parents[1]

# ---------------------------------------------------------------- styles ---
C = {  # one palette across every page
    "student": ("#E8F3FF", "#2F6FB2"), "teacher": ("#EAF6EC", "#2E7D4F"),
    "admin": ("#FFF4E5", "#B26A00"), "shared": ("#F3EEFB", "#6B4FA0"),
    "external": ("#F5F5F5", "#555555"), "store": ("#FFFFFF", "#37474F"),
    "process": ("#FFFDE7", "#8D7A00"), "legacy": ("#FAFAFA", "#9E9E9E"),
    "planned": ("#FFFFFF", "#9E9E9E"), "title": ("#FFFFFF", "#1B3A2B"),
}
FONT = "fontFamily=Helvetica;fontSize=12;"


def esc(s: str) -> str:
    return html.escape(s, quote=True).replace("\n", "&#xa;")


class Page:
    def __init__(self, name: str, title: str, subtitle: str, w=1650, h=1170):
        self.name, self.title, self.subtitle, self.w, self.h = name, title, subtitle, w, h
        self.cells: list[str] = []
        self.ids = 0
        self.geom: dict[str, tuple] = {}
        self.edges: list[dict] = []
        self.text(title, 40, 20, w - 80, 34, size=22, bold=True, color="#1B3A2B", align="left")
        self.text(subtitle, 40, 56, w - 80, 40, size=12, color="#37474F", align="left")
        self.text(f"EduLearn classroom pilot · source {COMMIT} · {DATE}", w - 420, h - 30, 380, 20,
                  size=10, color="#78909C", align="right")

    def nid(self) -> str:
        self.ids += 1
        return f"{self.name[:3]}{self.ids}"

    def add(self, style: str, value: str, x, y, w, h, nid=None) -> str:
        nid = nid or self.nid()
        self.cells.append(f'<mxCell id="{nid}" value="{esc(value)}" style="{style}" vertex="1" parent="1">'
                          f'<mxGeometry x="{x}" y="{y}" width="{w}" height="{h}" as="geometry"/></mxCell>')
        self.geom[nid] = (x, y, w, h)
        return nid

    def text(self, value, x, y, w, h, size=12, bold=False, color="#000000", align="center", valign="middle", html_=0):
        st = (f"text;html={html_};whiteSpace=wrap;align={align};verticalAlign={valign};{FONT}fontSize={size};"
              f"fontStyle={1 if bold else 0};fontColor={color};")
        return self.add(st, value, x, y, w, h)

    def box(self, value, x, y, w, h, kind="shared", shape="rounded", size=12, bold=False, dashed=False, extra=""):
        fill, stroke = C[kind]
        st = {"rounded": "rounded=1;arcSize=12;", "rect": "rounded=0;", "ellipse": "ellipse;",
              "cyl": "shape=cylinder3;boundedLbl=1;size=10;", "actor": "shape=umlActor;verticalLabelPosition=bottom;verticalAlign=top;labelPosition=center;align=center;",
              "term": "rounded=1;arcSize=50;", "diamond": "rhombus;", "io": "shape=parallelogram;perimeter=parallelogramPerimeter;fixedSize=1;size=14;",
              "doc": "shape=document;boundedLbl=1;size=0.18;", "note": "shape=note;size=14;align=left;spacingLeft=8;"}[shape]
        style = (f"{st}whiteSpace=wrap;html=0;{FONT}fontSize={size};fontStyle={1 if bold else 0};"
                 f"fillColor={fill};strokeColor={stroke};strokeWidth=1.5;{'dashed=1;' if dashed else ''}{extra}")
        return self.add(style, value, x, y, w, h)

    def group(self, label, x, y, w, h, kind="shared", dashed=False, size=13):
        fill, stroke = C[kind]
        style = (f"rounded=1;arcSize=3;whiteSpace=wrap;html=0;{FONT}fontSize={size};fontStyle=1;verticalAlign=top;align=left;"
                 f"spacingLeft=10;spacingTop=4;fillColor={fill};strokeColor={stroke};strokeWidth=1.5;opacity=100;"
                 f"{'dashed=1;' if dashed else ''}")
        return self.add(style, label, x, y, w, h)

    # Gane & Sarson DFD symbols ------------------------------------------
    def entity(self, label, x, y, w=190, h=70, kind="external", dup=False):
        return self.box(label + ("  *" if dup else ""), x, y, w, h, kind, "rect", bold=True)

    def process(self, pid, label, x, y, w=230, h=96, kind="process"):
        fill, stroke = C[kind]
        style = (f"rounded=1;arcSize=14;whiteSpace=wrap;html=1;{FONT}fontSize=12;fillColor={fill};"
                 f"strokeColor={stroke};strokeWidth=1.8;verticalAlign=top;")
        if kind == "legacy":
            style += "dashed=1;fontColor=#616161;"
        val = (f'<div style="border-bottom:1px solid {stroke};padding:2px 0 3px 0;font-weight:bold">{html.escape(pid)}</div>'
               f'<div style="padding-top:6px">{html.escape(label)}</div>')
        nid = self.nid()
        self.cells.append(f'<mxCell id="{nid}" value="{html.escape(val, quote=True)}" style="{style}" vertex="1" parent="1">'
                          f'<mxGeometry x="{x}" y="{y}" width="{w}" height="{h}" as="geometry"/></mxCell>')
        self.geom[nid] = (x, y, w, h)
        return nid

    def store(self, sid, label, x, y, w=220, h=44):
        fill, stroke = C["store"]
        base = f"{FONT}fontSize=12;strokeColor={stroke};strokeWidth=1.5;fillColor={fill};"
        cid = self.add(f"shape=partialRectangle;right=0;top=1;bottom=1;left=1;whiteSpace=wrap;html=0;align=left;spacingLeft=58;{base}",
                       label, x, y, w, h)
        self.add(f"shape=partialRectangle;right=1;top=0;bottom=0;left=0;whiteSpace=wrap;html=0;fontStyle=1;{base}fillColor=none;",
                 sid, x, y, 48, h)
        return cid

    # Edges --------------------------------------------------------------
    def edge(self, src, dst, label="", dashed=False, kind="flow", arrow="classic", start=None, end=None,
             color="#455A64", width=1.5, size=11, endfill=1, both=False, pos=0.0, points=None):
        self.edges.append(dict(src=src, dst=dst, label=label, dashed=dashed, kind=kind, arrow=arrow, start=start,
                               end=end, color=color, width=width, size=size, endfill=endfill, both=both, pos=pos, points=points))

    def _render_edges(self):
        # Spread connection points on each side so parallel flows don't overlap.
        side_use = defaultdict(list)
        plan = []
        for e in self.edges:
            sx, sy, sw, sh = self.geom[e["src"]]
            dx, dy, dw, dh = self.geom[e["dst"]]
            scx, scy, dcx, dcy = sx + sw / 2, sy + sh / 2, dx + dw / 2, dy + dh / 2
            if e["start"] and e["end"]:
                ss, ds = e["start"], e["end"]
            elif abs(dcx - scx) >= abs(dcy - scy) * 0.9:
                ss, ds = ("R", "L") if dcx > scx else ("L", "R")
            else:
                ss, ds = ("B", "T") if dcy > scy else ("T", "B")
            plan.append((e, ss, ds))
            if e["points"]:
                continue  # routed edges attach at the side centre
            side_use[(e["src"], ss)].append((e, "s", dcx if ss in "TB" else dcy))
            side_use[(e["dst"], ds)].append((e, "d", scx if ds in "TB" else scy))
        frac = {}
        for (node, side), items in side_use.items():
            items.sort(key=lambda t: t[2])
            n = len(items)
            for i, (e, role, _) in enumerate(items):
                frac[(id(e), role)] = (i + 1) / (n + 1)
        P = {"L": (0, None), "R": (1, None), "T": (None, 0), "B": (None, 1)}
        for e, ss, ds in plan:
            fs, fd = frac.get((id(e), "s"), 0.5), frac.get((id(e), "d"), 0.5)
            ex, ey = P[ss]; nx, ny = P[ds]
            ex, ey = (fs, ey) if ex is None else (ex, fs)
            nx, ny = (fd, ny) if nx is None else (nx, fd)
            style = (f"edgeStyle=none;html=0;rounded=0;{FONT}fontSize={e['size']};labelBackgroundColor=#FFFFFF;"
                     f"strokeColor={e['color']};strokeWidth={e['width']};endArrow={e['arrow']};endFill={e['endfill']};"
                     f"exitX={ex:.3f};exitY={ey:.3f};exitDx=0;exitDy=0;entryX={nx:.3f};entryY={ny:.3f};entryDx=0;entryDy=0;"
                     f"{'dashed=1;' if e['dashed'] else ''}fontColor=#263238;"
                     f"{'startArrow=classic;startFill=1;' if e['both'] else ''}")
            pts = ""
            if e["points"]:
                pts = '<Array as="points">' + "".join(f'<mxPoint x="{x}" y="{y}"/>' for x, y in e["points"]) + "</Array>"
            nid = self.nid()
            self.cells.append(f'<mxCell id="{nid}" value="{esc(e["label"])}" style="{style}" edge="1" parent="1" '
                              f'source="{e["src"]}" target="{e["dst"]}"><mxGeometry x="{e['pos']}" relative="1" as="geometry">{pts}</mxGeometry></mxCell>')

    def xml(self) -> str:
        self._render_edges()
        body = "".join(self.cells)
        return (f'<diagram name="{esc(self.name)}" id="{self.name}"><mxGraphModel dx="1400" dy="900" grid="0" gridSize="10" '
                f'guides="1" tooltips="1" connect="1" arrows="1" fold="1" page="1" pageScale="1" pageWidth="{self.w}" '
                f'pageHeight="{self.h}" background="#FFFFFF" math="0" shadow="0"><root><mxCell id="0"/><mxCell id="1" parent="0"/>'
                f'{body}</root></mxGraphModel></diagram>')


def legend(p: Page, x, y, items, title="Legend", w=300):
    h = 34 + 30 * len(items)
    p.group(title, x, y, w, h, "external")
    for i, (kind, shape, label) in enumerate(items):
        yy = y + 30 + 30 * i
        if shape == "line":
            a = p.add("text;", "", x + 14, yy + 10, 1, 1); b = p.add("text;", "", x + 64, yy + 10, 1, 1)
            p.edge(a, b, "", dashed=(kind == "dashed"), start="R", end="L", arrow="classic" if kind != "assoc" else "none")
        else:
            p.box("", x + 14, yy, 50, 22, kind, shape, size=9)
        p.text(label, x + 74, yy - 2, w - 84, 26, size=11, align="left")


def write_file(name: str, pages: list[Page]):
    xml = f'<mxfile host="drawio" version="32.6.10">{"".join(pg.xml() for pg in pages)}</mxfile>'
    (OUT / f"{name}.drawio").write_text(xml, encoding="utf-8")
    return [pg.name for pg in pages]


# ======================================================== DFD MODEL ====
E = {"STU": "Student", "TEA": "Teacher", "ADM": "Administrator", "EML": "Email service\n(Gmail SMTP)"}
D = {  # data stores: id -> (name, implementing tables)
    "D1": ("Accounts & Profiles", "auth.users, public.profiles"),
    "D2": ("Classes & Class Requests", "public.classes, public.class_requests, public.chapter_gates"),
    "D3": ("Roster & Enrollments", "public.roster, public.enrollments, private.student_invites"),
    "D4": ("Lessons & Announcements", "public.lessons, public.lesson_reads, public.announcements, Storage: lesson-sources"),
    "D5": ("Classwork & Answer Keys", "public.classwork, private.classwork_questions"),
    "D6": ("Submissions & Attempts", "public.submissions, private.student_attempts, private.submission_attempts"),
    "D7": ("Game Progress", "public.student_progress, private.action_receipts, private.quest_catalogs, private.quest_archives"),
    "D8": ("Attendance & Reminders", "public.attendance, public.reminders"),
    "D9": ("Classroom Events", "public.classroom_events (payload-free change notices)"),
    "D10": ("School Settings", "public.school_settings"),
    "D11": ("Rate-limit Counters", "private.rate_limits (per-actor attempt windows)"),
}
P0 = {
    "1.0": "Authenticate & Enroll",
    "2.0": "Administer School Records",
    "3.0": "Publish Classroom Content",
    "4.0": "Run Gameplay & Track Progress",
    "5.0": "Deliver & Grade Activities",
    "6.0": "Track Attendance, Reminders & Change Notices",
}
# Level-0 flows: (from, to, label). Entities and stores by key; processes by id.
L0 = [
    ("STU", "1.0", "join details (name, student no., join code)"),
    ("1.0", "STU", "enrollment confirmation"),
    ("TEA", "1.0", "staff sign-in & reset requests"),
    ("ADM", "1.0", "staff sign-in & reset requests"),
    ("1.0", "TEA", "staff session"),
    ("1.0", "ADM", "staff session"),
    ("1.0", "EML", "password reset email"),
    ("1.0", "D1", "account & password"), ("D1", "1.0", "role & active status"),
    ("D3", "1.0", "invite & roster match"), ("1.0", "D3", "enrollment"), ("1.0", "D3", "invite used"),
    ("1.0", "D1", "student profile & role"), ("1.0", "D9", "change event"),
    ("1.0", "D11", "attempt counts"), ("D11", "1.0", "attempt counts"),

    ("ADM", "2.0", "school administration requests"), ("2.0", "ADM", "school records & codes"),
    ("TEA", "2.0", "class & code requests"),
    ("2.0", "TEA", "replacement join code"),
    ("2.0", "D1", "teacher profile & status"), ("D1", "2.0", "staff records"),
    ("2.0", "D2", "class records"), ("D2", "2.0", "classes & requests"),
    ("2.0", "D3", "roster & invites"), ("2.0", "D3", "enrollment status"), ("D3", "2.0", "roster"),
    ("2.0", "D10", "settings"), ("D10", "2.0", "settings"),
    ("2.0", "D9", "change event"),
    ("2.0", "D11", "attempt counts"), ("D11", "2.0", "attempt counts"),

    ("TEA", "3.0", "lessons & announcements"), ("3.0", "TEA", "lesson read status"),
    ("3.0", "STU", "lessons & announcements"), ("STU", "3.0", "lesson read"),
    ("3.0", "D4", "lesson, file & read records"), ("D4", "3.0", "lessons & reads"),
    ("D3", "3.0", "class membership"), ("3.0", "D9", "change event"),

    ("STU", "4.0", "gameplay actions & answers"), ("4.0", "STU", "quest track & game state"),
    ("4.0", "TEA", "student game progress"),
    ("D3", "4.0", "class & grade context"), ("D2", "4.0", "chapter gates"),
    ("D7", "4.0", "saved state & receipts"), ("4.0", "D7", "committed state & receipt"),
    ("4.0", "D9", "change event"), ("4.0", "D11", "attempt counts"), ("D11", "4.0", "attempt counts"),

    ("TEA", "5.0", "classwork & grading input"),
    ("5.0", "TEA", "submissions & scores"),
    ("5.0", "STU", "assigned activities & returned grades"), ("STU", "5.0", "activity answers"),
    ("5.0", "D5", "classwork & questions"), ("D5", "5.0", "classwork & answer keys"),
    ("5.0", "D6", "attempts & submissions"), ("D6", "5.0", "attempts & submissions"),
    ("D3", "5.0", "class membership"), ("5.0", "D9", "change event"),

    ("TEA", "6.0", "attendance & reminders"), ("6.0", "TEA", "attendance sheet & change notices"),
    ("6.0", "STU", "reminders & change notices"),
    ("6.0", "D8", "attendance & reminders"), ("D8", "6.0", "attendance & reminders"),
    ("D3", "6.0", "class roster"), ("6.0", "D9", "change event"),
    ("6.0", "D11", "attempt counts"), ("D11", "6.0", "attempt counts"),
    ("D9", "6.0", "change events"),
]

# Level-1: children per Level-0 process and their flows (must balance with L0).
L1 = {
    "1.0": ({"1.1": "Register device account", "1.2": "Enroll student with join code",
             "1.3": "Sign in staff & check role", "1.4": "Reset staff password"}, [
        ("STU", "1.1", "join details (name, student no., join code)"),
        ("1.1", "1.2", "anonymous account + join details"),
        ("1.2", "STU", "enrollment confirmation"),
        ("D3", "1.2", "invite & roster match"), ("1.2", "D3", "enrollment"), ("1.2", "D3", "invite used"),
        ("1.2", "D1", "student profile & role"), ("1.2", "D9", "change event"),
        ("1.2", "D11", "attempt counts"), ("D11", "1.2", "attempt counts"),
        ("TEA", "1.3", "staff sign-in & reset requests"), ("ADM", "1.3", "staff sign-in & reset requests"),
        ("D1", "1.3", "role & active status"),
        ("1.3", "TEA", "staff session"), ("1.3", "ADM", "staff session"),
        ("1.3", "1.4", "reset request (email)"),
        ("1.4", "EML", "password reset email"), ("1.4", "D1", "account & password"),
    ]),
    "2.0": ({"2.1": "Manage classes & class codes", "2.2": "Decide class requests",
             "2.3": "Maintain student roster & join codes", "2.4": "Manage teacher accounts", "2.5": "Maintain school settings"}, [
        ("ADM", "2.1", "class & roster updates"), ("2.1", "D2", "class records"), ("D2", "2.1", "classes & requests"),
        ("2.1", "ADM", "school records"), ("2.1", "D3", "enrollment status"),
        ("TEA", "2.2", "class requests"), ("ADM", "2.2", "class request decisions"), ("2.2", "D2", "class records"),
        ("2.2", "D11", "attempt counts"), ("D11", "2.2", "attempt counts"),
        ("ADM", "2.3", "class & roster updates"), ("TEA", "2.3", "replacement code request"),
        ("2.3", "D3", "roster & invites"), ("D3", "2.3", "roster"), ("2.3", "ADM", "student join codes"),
        ("2.3", "TEA", "replacement join code"), ("2.3", "D9", "change event"),
        ("2.3", "D11", "attempt counts"), ("D11", "2.3", "attempt counts"),
        ("ADM", "2.4", "teacher account actions"), ("2.4", "D1", "teacher profile & status"), ("D1", "2.4", "staff records"),
        ("2.4", "ADM", "teacher password setup link"), ("2.4", "ADM", "school records"), ("2.4", "D9", "change event"),
        ("ADM", "2.5", "school settings"), ("2.5", "D10", "settings"), ("D10", "2.5", "settings"),
    ]),
    "3.0": ({"3.1": "Publish text lesson", "3.2": "Upload & store lesson file", "3.3": "Post announcement",
             "3.4": "Deliver lessons & record reads"}, [
        ("TEA", "3.1", "lessons & announcements"), ("3.1", "D4", "lesson, file & read records"), ("3.1", "D9", "change event"),
        ("TEA", "3.2", "lessons & announcements"), ("3.2", "D4", "lesson, file & read records"),
        ("TEA", "3.3", "lessons & announcements"), ("3.3", "D4", "lesson, file & read records"), ("3.3", "D9", "change event"),
        ("D3", "3.4", "class membership"), ("D4", "3.4", "lessons & reads"), ("3.4", "STU", "lessons & announcements"),
        ("STU", "3.4", "lesson read"), ("3.4", "D4", "lesson, file & read records"), ("3.4", "TEA", "lesson read status"),
    ]),
    "4.0": ({"4.1": "Load quest track", "4.2": "Process game action", "4.3": "Report progress to teacher"}, [
        ("D3", "4.1", "class & grade context"), ("D7", "4.1", "saved state & receipts"),
        ("4.1", "STU", "quest track & game state"), ("4.1", "D11", "attempt counts"), ("D11", "4.1", "attempt counts"),
        ("STU", "4.2", "gameplay actions & answers"), ("D3", "4.2", "class & grade context"),
        ("D2", "4.2", "chapter gates"), ("D7", "4.2", "saved state & receipts"),
        ("4.2", "D7", "committed state & receipt"), ("4.2", "STU", "quest track & game state"),
        ("4.2", "D9", "change event"), ("4.2", "D11", "attempt counts"), ("D11", "4.2", "attempt counts"),
        ("D7", "4.3", "saved state & receipts"), ("4.3", "TEA", "student game progress"),
    ]),
    "5.0": ({"5.1": "Author & assign classwork", "5.2": "Start activity attempt", "5.3": "Submit & score activity",
             "5.4": "Review, grade & reopen"}, [
        ("TEA", "5.1", "classwork & answer keys"), ("D3", "5.1", "class membership"), ("5.1", "D5", "classwork & questions"),
        ("5.1", "D9", "change event"),
        ("D5", "5.2", "classwork & answer keys"), ("D3", "5.2", "class membership"),
        ("5.2", "STU", "assigned activities & returned grades"), ("5.2", "D6", "attempts & submissions"),
        ("STU", "5.3", "activity answers"), ("D5", "5.3", "classwork & answer keys"), ("D6", "5.3", "attempts & submissions"),
        ("5.3", "D6", "attempts & submissions"),
        ("TEA", "5.4", "grades, feedback & reopen requests"), ("D6", "5.4", "attempts & submissions"),
        ("5.4", "D6", "attempts & submissions"), ("5.4", "TEA", "submissions & scores"),
        ("5.4", "STU", "assigned activities & returned grades"), ("5.4", "D9", "change event"),
    ]),
    "6.0": ({"6.1": "Record attendance", "6.2": "Send class reminders", "6.3": "Notify classroom changes"}, [
        ("TEA", "6.1", "attendance & reminders"), ("D3", "6.1", "class roster"), ("6.1", "D8", "attendance & reminders"),
        ("D8", "6.1", "attendance & reminders"), ("6.1", "TEA", "attendance sheet"),
        ("6.1", "D11", "attempt counts"), ("D11", "6.1", "attempt counts"),
        ("TEA", "6.2", "attendance & reminders"), ("6.2", "D8", "attendance & reminders"), ("6.2", "D9", "change event"),
        ("D8", "6.2", "attendance & reminders"), ("6.2", "STU", "class reminders"),
        ("6.2", "D11", "attempt counts"), ("D11", "6.2", "attempt counts"),
        ("D9", "6.3", "change events"), ("6.3", "TEA", "classroom change notices"), ("6.3", "STU", "classroom change notices"),
    ]),
}

# Level-2: decompositions of selected Level-1 processes.
L2 = {
    "1.2": ({"1.2.1": "Check rate limit", "1.2.2": "Verify join code & student number",
             "1.2.3": "Bind account to roster", "1.2.4": "Consume invite & confirm"}, [
        ("1.1", "1.2.1", "anonymous account + join details"), ("1.2.1", "1.2.2", "permitted join attempt"),
        ("1.2.1", "D11", "attempt counts"), ("D11", "1.2.1", "attempt counts"),
        ("1.2.3", "D1", "student profile & role"), ("1.2.3", "D9", "change event"),
        ("D3", "1.2.2", "invite & roster match"), ("1.2.2", "1.2.3", "matched roster entry"),
        ("1.2.3", "D3", "enrollment"), ("1.2.3", "1.2.4", "new enrollment"),
        ("1.2.4", "STU", "enrollment confirmation"), ("1.2.4", "D3", "invite used"),
    ]),
    "1.4": ({"1.4.1": "Accept reset request", "1.4.2": "Email reset link", "1.4.3": "Verify link & set new password"}, [
        ("1.3", "1.4.1", "reset request (email)"), ("1.4.1", "1.4.2", "one-time recovery token"),
        ("1.4.2", "EML", "password reset email"), ("1.4.2", "1.4.3", "token awaiting use"),
        ("1.4.3", "D1", "account & password"),
    ]),
    "4.2": ({"4.2.1": "Validate request & identity", "4.2.2": "Load game context", "4.2.3": "Check replay & chapter gate",
             "4.2.4": "Apply rules in game engine", "4.2.5": "Commit state & receipt"}, [
        ("STU", "4.2.1", "gameplay actions & answers"), ("4.2.1", "4.2.2", "validated action"),
        ("D3", "4.2.2", "class & grade context"), ("D7", "4.2.2", "saved state & receipts"),
        ("4.2.2", "D11", "attempt counts"), ("D11", "4.2.2", "attempt counts"), ("4.2.5", "D9", "change event"),
        ("4.2.2", "4.2.3", "context, state & receipt"), ("D2", "4.2.3", "chapter gates"),
        ("4.2.3", "STU", "quest track & game state"),
        ("4.2.3", "4.2.4", "permitted action"), ("4.2.4", "4.2.5", "new state & result"),
        ("4.2.5", "D7", "committed state & receipt"), ("4.2.5", "STU", "quest track & game state"),
    ]),
    "5.3": ({"5.3.1": "Check attempt window", "5.3.2": "Score against private key", "5.3.3": "Store submission & release rules"}, [
        ("STU", "5.3.1", "activity answers"), ("D6", "5.3.1", "attempts & submissions"),
        ("5.3.1", "5.3.2", "answers within time & attempts"), ("D5", "5.3.2", "classwork & answer keys"),
        ("5.3.2", "5.3.3", "score"), ("5.3.3", "D6", "attempts & submissions"),
    ]),
}


COMPOSITE = {  # higher-level flow name -> component flows shown at the next level
    "school administration requests": ["class & roster updates", "teacher account actions", "class request decisions", "school settings"],
    "school records & codes": ["school records", "student join codes", "teacher password setup link"],
    "class & code requests": ["class requests", "replacement code request"],
    "classwork & grading input": ["classwork & answer keys", "grades, feedback & reopen requests"],
    "attendance sheet & change notices": ["attendance sheet", "classroom change notices"],
    "reminders & change notices": ["class reminders", "classroom change notices"],
}


def expand(flows):
    out = set()
    for a, b, l in flows:
        for part in COMPOSITE.get(l, [l]):
            out.add((a, b, part))
    return out


def check_balance():
    errs = []
    entity_flows = lambda flows, procs: {(a, b, l) for a, b, l in flows if (a in procs) != (b in procs)}
    # Context vs Level 0: every entity flow must appear (process replaced by "0").
    ctx = {("0" if a in P0 else a, "0" if b in P0 else b, l) for a, b, l in L0 if (a in E or b in E)}
    for proc, (kids, flows) in L1.items():
        parent = {(a, b, l) for a, b, l in expand(L0) if proc in (a, b)}
        parent = {("X" if a == proc else a, "X" if b == proc else b, l) for a, b, l in parent}
        child = {("X" if a in kids else a, "X" if b in kids else b, l) for a, b, l in flows if (a in kids) != (b in kids)}
        if parent != child:
            errs.append(f"L1 {proc}: missing {sorted(parent - child)} extra {sorted(child - parent)}")
    for proc, (kids, flows) in L2.items():
        parent_l1 = next(f for k, f in L1.values() if proc in k)
        parent = {(a, b, l) for a, b, l in parent_l1 if proc in (a, b)}
        parent = {("X" if a == proc else a, "X" if b == proc else b, l) for a, b, l in parent}
        child = {("X" if a in kids else a, "X" if b in kids else b, l) for a, b, l in flows if (a in kids) != (b in kids)}
        if parent != child:
            errs.append(f"L2 {proc}: missing {sorted(parent - child)} extra {sorted(child - parent)}")
    return ctx, errs


CTX, ERRS = check_balance()
if ERRS:
    print("DFD BALANCE ERRORS:\n" + "\n".join(ERRS)); sys.exit(1)

ROLE_KIND = {"STU": "student", "TEA": "teacher", "ADM": "admin", "EML": "external"}


def grouped(flows):
    g = defaultdict(list)
    for a, b, l in flows:
        if l not in g[(a, b)]:
            g[(a, b)].append(l)
    return g


def dfd_page(name, title, subtitle, procs: dict, flows, layout, store_keys, ent_pos, extra_note=None, w=1650, h=1170, pw=230, ph=96, pick=None, label_pos=-0.35, context_procs=()):
    p = Page(name, title, subtitle, w, h)
    ids = {}
    for k, (x, y) in ent_pos.items():
        base = k.split("#")[0]
        ids[k] = p.entity(E[base], x, y, kind=ROLE_KIND[base], dup="#" in k)
    for pid, (x, y) in layout.items():
        ids[pid] = p.process(pid, procs[pid], x, y, pw, ph, kind="legacy" if pid in context_procs else "process")
    for k, (x, y) in store_keys.items():
        ids[k] = p.store(k.split("#")[0], D[k.split("#")[0]][0], x, y)

    def centre(nid):
        x, y, ww, hh = p.geom[nid]; return x + ww / 2, y + hh / 2

    pick = pick or {}
    owner = {v: k for k, v in ids.items()}

    def resolve(key, other_id):
        # A duplicated entity/store (Gane & Sarson marks copies) connects to the copy nearest the other end,
        # unless the page names a specific copy for this process.
        forced = pick.get((owner.get(other_id), key))
        if forced: return ids[forced]
        cands = [k for k in ids if k.split("#")[0] == key]
        if not cands: raise KeyError(f"{name}: no symbol for {key}")
        ox, oy = centre(other_id)
        return ids[min(cands, key=lambda k: (centre(ids[k])[0] - ox) ** 2 + (centre(ids[k])[1] - oy) ** 2)]

    def anchor(key):  # processes are unique; entities/stores may be duplicated
        return ids[key] if key in layout else None
    g = grouped(flows)
    done = set()
    for (a, b), labels in g.items():
        if (a, b) in done: continue
        pa, pb = anchor(a), anchor(b)
        sa = pa or resolve(a, pb or ids[b] if b in ids else pb)
        sb = pb or resolve(b, sa)
        if pa is None and pb is not None: sa = resolve(a, pb)
        is_store = (a in D) or (b in D)
        back = g.get((b, a))
        if is_store and back:  # read + write between a process and a store: one double-headed connector
            done.add((b, a))
            fwd, rev = "\n".join(labels), "\n".join(back)
            lab = fwd if fwd == rev else "\n".join([f"{t} ▸" for t in labels] + [f"◂ {t}" for t in back])
            # keep the label beside the process, away from the store's name
            p.edge(sa, sb, lab, both=True, pos=(-0.45 if a in layout else 0.45))
        else:
            p.edge(sa, sb, "\n".join(labels), pos=label_pos)
        done.add((a, b))
    items = [("external", "rect", "External entity (* = drawn again)"), ("process", "rounded", "Process (ID + name)"),
             ("store", "rect", "Data store (D#)"), ("flow", "line", "Named data flow (↔ = read & write)")]
    legend(p, w - 340, h - 190, items, "Gane & Sarson notation", 310)
    if extra_note:
        p.box(extra_note, 40, h - 150, 520, 110, "external", "note", size=11)
    return p


# ========================================================== PAGES =========
pages = {}

# 1. Conceptual framework (Input - Process - Output)
def rich(title, body):
    """Bold heading plus body lines, as draw.io HTML."""
    lines = body.split("\n")
    return "<b>" + html.escape(title) + "</b><br>" + "<br>".join(html.escape(l) for l in lines)


def conceptual():
    p = Page("conceptual", "1. Conceptual Framework — Input · Process · Output",
             "How the implemented EduLearn pilot turns role inputs into system outputs. Outputs are what the software produces; "
             "learning outcomes have not been measured and are not claimed.")
    cols = [(40, "INPUT", "shared"), (590, "PROCESS (EduLearn system)", "process"), (1140, "OUTPUT", "shared")]
    for x, t, k in cols:
        p.group(t, x, 110, 470, 900, k, size=15)
    inputs = [("Students", "student", "Name, student number & one-time join code\nGameplay actions: clue reads, discovery answers, hints\nLesson reads & quiz / activity answers"),
              ("Teachers", "teacher", "Class requests & replacement-code requests\nText / PDF / TXT lessons and announcements\nQuizzes & activities (answer keys, deadlines, selected students)\nGrades, feedback, attendance & reminders"),
              ("Administrators", "admin", "Classes, class codes & teacher assignment\nStudent rosters (single or CSV import)\nTeacher accounts, status & admin role\nSchool settings; class-request decisions"),
              ("Curriculum content", "external", "Grade 4–6 Araling Panlipunan quest catalogs,\nlevels, clues, discoveries & Gabay help\n(bundled with the server game engine)")]
    y = 150
    for t, k, body in inputs:
        p.box(rich(t, body), 60, y, 430, 190 if t != "Curriculum content" else 150, k, "rounded", size=13, extra="html=1;align=left;spacingLeft=12;")
        y += 210 if t != "Curriculum content" else 0
    procs = [("Identity & access", "Supabase Auth: anonymous student accounts bound to the roster; staff email sign-in, role checks, password reset"),
             ("School & class administration", "Classes, requests, rosters, join codes, teacher accounts (staff-admin function)"),
             ("Classroom content & activities", "Lessons, files, announcements, quizzes/activities with private answer keys, server scoring"),
             ("Server-validated gameplay", "student-api + game engine: rules, chapter gates, idempotent receipts, revision-checked saves"),
             ("Progress, attendance & notices", "Student progress, submissions, attendance, reminders; payload-free Realtime change notices"),
             ("Security controls", "Row-level security on every table, RPC permission checks, session revocation, rate limits")]
    y = 150
    for t, body in procs:
        p.box(rich(t, body), 610, y, 430, 125, "process", "rounded", size=13, extra="html=1;spacingLeft=8;spacingRight=8;")
        y += 140
    outs = [("For students", "student", "Enrollment in their class; quest track & level unlocks\nXP, coins, treasures & saved progress across devices\nLessons, activities, returned grades & reminders"),
            ("For teachers", "teacher", "Teacher workspace: classes, roster, live progress\nSubmissions, scores, gradebook (CSV copy)\nAttendance sheets, read status, replacement codes"),
            ("For administrators", "admin", "School records: teachers, classes, students, requests\nStudent join codes; teacher password setup links\n(School-wide reports: planned, not implemented)"),
            ("Records kept", "external", "Postgres tables & private lesson files (Supabase);\nprogress state with action receipts")]
    y = 150
    for t, k, body in outs:
        p.box(rich(t, body), 1160, y, 430, 190 if t != "Records kept" else 150, k, "rounded", size=13, extra="html=1;align=left;spacingLeft=12;")
        y += 210 if t != "Records kept" else 0
    a = p.add("text;", "", 510, 560, 1, 1); b = p.add("text;", "", 590, 560, 1, 1)
    p.edge(a, b, "", start="R", end="L", width=4, color="#1B3A2B")
    a2 = p.add("text;", "", 1060, 560, 1, 1); b2 = p.add("text;", "", 1140, 560, 1, 1)
    p.edge(a2, b2, "", start="R", end="L", width=4, color="#1B3A2B")
    fb = p.box("Feedback loop: teachers review progress, submissions and attendance in their workspace and respond with new lessons, "
               "classwork, grades and reminders; students see the changes after a Realtime notice or refresh.", 260, 1030, 1130, 56, "shared", "rounded", size=12)
    return p

# 2. Software architecture
def architecture():
    p = Page("architecture", "2. Software Architecture — production deployment",
             "Three tiers as built: static delivery, clients, and the Supabase backend that holds all data and logic. "
             "Firebase Hosting serves static files only. Legacy Firebase backend code stays in the repository but is not deployed.", 1650, 1170)
    p.group("STATIC DELIVERY", 40, 110, 1570, 190, "external", size=13)
    host = p.box("Firebase Hosting (Spark plan) · edulearn-students-6f82.web.app\n"
                 "landing page · release.json · /teacher/ and /admin/ static builds · /game-settings/ (Q1 3D setting + navigation)\n"
                 "security headers (frame-ancestors, nosniff) · 7-day cache for fonts and icons", 70, 150, 1060, 120, "external", size=12)
    gh = p.box("GitHub Releases\nkinminowa/edulearn-downloads\nsigned ARM64 / ARMv7 APKs", 1330, 150, 250, 120, "external", size=12)
    p.edge(host, gh, "/downloads/*.apk → 302", start="R", end="L")
    p.group("CLIENTS  (all compile shared packages: edulearn_backend · edulearn_core · edulearn_ui)", 40, 330, 1570, 230, "external", size=13)
    stu = p.box("Student Android app\nFlutter, Android 7+ (ARM64 / ARMv7)\nGameplay: Three.js in a WebView\nGabay help: bundled text and audio", 70, 375, 460, 160, "student", size=12)
    tea = p.box("Teacher portal  /teacher/\nFlutter Web (WASM + JS fallback)\nclasses, stream, classwork, submissions,\ngradebook, attendance, reminders", 595, 375, 460, 160, "teacher", size=12)
    adm = p.box("Admin portal  /admin/\nFlutter Web (WASM + JS fallback)\nteachers, classes, requests, students,\nsettings (school reports: planned)", 1120, 375, 460, 160, "admin", size=12)
    p.edge(stu, host, "APK page, 3D setting assets", start="T", end="B")
    p.edge(tea, host, "load portal", start="T", end="B")
    p.edge(adm, host, "load portal", start="T", end="B")
    p.group("SUPABASE  (production project; HTTPS via the Supabase client SDK)", 40, 650, 1150, 400, "shared", size=13)
    p.edge(stu, p.add("text;", "", 300, 650, 1, 1), "Auth (anonymous) · RPC · student-api ·\nlesson-api (read) · Realtime", start="B", end="T")
    p.edge(tea, p.add("text;", "", 825, 650, 1, 1), "Auth · RPC · lesson-api (upload) · Realtime", start="B", end="T")
    p.edge(adm, p.add("text;", "", 1150, 650, 1, 1), "Auth · RPC · staff-admin · Realtime", start="B", end="T")
    auth = p.box("Supabase Auth\nanonymous student accounts;\nstaff email + password;\nrole claim used by RLS;\nrecovery emails", 70, 700, 250, 140, "shared", size=11)
    fn = p.box("Edge Functions (Deno)\nstudent-api: quest track, game actions\n(game engine, idempotent receipts)\nlesson-api: upload / read lesson files\nstaff-admin: teacher accounts, roles, links", 360, 700, 340, 140, "shared", size=11)
    db = p.box("Postgres + row-level security\npublic schema 16 tables · private schema 8\n36 public functions (RPC); 6 server_* used\nonly by Edge Functions; revoked-session check", 740, 690, 420, 160, "shared", "cyl", size=11)
    stg = p.box("Storage\nprivate bucket lesson-sources", 360, 900, 340, 70, "shared", size=11)
    rt = p.box("Realtime\npayload-free classroom_events +\ntable change streams", 760, 900, 380, 80, "shared", size=11)
    p.edge(fn, db, "service RPCs")
    p.edge(fn, stg, "upload / download", start="B", end="T")
    p.edge(db, rt, "change events", start="B", end="T", dashed=True)
    smtp = p.box("Custom SMTP — Gmail (port 587)\nsends Auth recovery emails\nto staff inboxes", 70, 900, 250, 90, "external", size=11)
    p.edge(auth, smtp, "recovery email", start="B", end="T")
    p.group("LEGACY (not deployed)", 1220, 650, 390, 260, "legacy", dashed=True, size=12)
    p.box("Firebase backend code kept for reference: Cloud Functions, Firestore and Storage rules, emulator tests. "
          "Production builds set BACKEND=supabase, so Firestore paths are not reached.", 1240, 690, 350, 190, "legacy", "rounded",
          size=11, dashed=True, extra="fontColor=#616161;")
    p.box("Release pipeline: one commit → CI (checks, integration) → signed APKs + portal builds → GitHub release → Hosting deploy → full download check",
          1220, 940, 390, 110, "external", "rounded", size=11)
    legend_row(p, 40, 1080, [("student", "rounded", "Student app"), ("teacher", "rounded", "Teacher portal"),
                             ("admin", "rounded", "Admin portal"), ("shared", "rounded", "Supabase service"),
                             ("external", "rounded", "Hosting / external"), ("legacy", "rounded", "Not deployed (dashed)"),
                             ("flow", "line", "Call / data flow")])
    return p


# 3. Context diagram
def context():
    p = Page("dfd_context", "3. Data Flow Diagram — Context (system overview)",
             "One process (0) represents the whole EduLearn system. Each arrow is a named data flow crossing the system boundary. "
             "Numbering: 0 = context; 1.0–6.0 = Level 0; x.y = Level 1; x.y.z = Level 2.")
    proc = p.process("0", "EduLearn Classroom System\n(Android app, teacher & admin portals,\nSupabase backend)", 640, 520, 370, 190)
    stu = p.entity(E["STU"], 40, 575, kind="student", h=80)
    adm = p.entity(E["ADM"], 1420, 575, kind="admin", h=80)
    tea = p.entity(E["TEA"], 730, 130, kind="teacher")
    eml = p.entity(E["EML"], 730, 960, kind="external")
    flows = grouped(sorted(CTX))

    def block(labels, x, y, w, align):
        n = len(labels)
        return p.text("\n".join(labels), x, y, w, 16 * n + 6, size=11, align=align, color="#263238")

    # Student: inflow above (upper arrow), outflow below (lower arrow)
    p.edge(stu, proc, "", start="R", end="L")
    p.edge(proc, stu, "", start="L", end="R")
    s_in, s_out = flows[("STU", "0")], flows[("0", "STU")]
    block(s_in, 250, 590 - 16 * len(s_in) - 12, 380, "center")
    block(s_out, 250, 640, 380, "center")
    # Administrator
    p.edge(adm, proc, "", start="L", end="R")
    p.edge(proc, adm, "", start="R", end="L")
    a_in, a_out = flows[("ADM", "0")], flows[("0", "ADM")]
    block(a_in, 1020, 590 - 16 * len(a_in) - 12, 390, "center")
    block(a_out, 1020, 640, 390, "center")
    # Teacher: two vertical arrows; inflow labels left, outflow labels right
    p.edge(tea, proc, "", start="B", end="T")
    p.edge(proc, tea, "", start="T", end="B")
    t_in, t_out = flows[("TEA", "0")], flows[("0", "TEA")]
    block(t_in, 470, 250, 315, "right")
    block(t_out, 865, 250, 330, "left")
    p.text("inflows ↓", 640, 470, 150, 18, size=10, color="#78909C", align="right")
    p.text("↑ outflows", 860, 470, 150, 18, size=10, color="#78909C", align="left")
    # Email service
    p.edge(proc, eml, "", start="B", end="T")
    block(flows[("0", "EML")], 840, 820, 220, "left")
    legend(p, 1310, 960, [("external", "rect", "External entity"), ("process", "rounded", "System process"),
                          ("flow", "line", "Named data flow")], "Notation", 300)
    p.box("Composite flows (e.g. 'school administration requests', 'classwork & grading input') are broken into their parts "
          "at Level 1; see the data dictionary in the index.", 40, 960, 560, 80, "external", "note", size=11)
    return p


def level0():
    p = dfd_page("dfd_level0", "4. DFD Level 0 — major processes",
                 "Decomposes process 0 into six processes. D1–D11 group the Supabase tables (see index). Composite flows "
                 "(e.g. 'school administration requests') are split at Level 1 and listed in the index data dictionary.",
                 P0, L0,
                 {"1.0": (340, 300), "2.0": (790, 300), "3.0": (1270, 300),
                  "4.0": (340, 860), "5.0": (760, 860), "6.0": (1270, 860)},
                 {"D11": (30, 450), "D3": (30, 560), "D7": (30, 770), "D9#c": (30, 870), "D11#b": (30, 970),
                  "D1": (420, 490), "D10": (420, 570), "D2": (420, 650),
                  "D9": (800, 500), "D5": (500, 740), "D6": (500, 800), "D11#d": (1040, 430), "D3#2": (1060, 660),
                  "D9#2": (1300, 720), "D4": (1590, 480), "D8": (1560, 930), "D11#c": (1560, 1020)},
                 {"EML": (20, 120), "STU#a": (260, 120), "ADM": (520, 120), "TEA": (1080, 120), "STU#b": (1500, 120),
                  "TEA#c": (330, 1150), "STU": (640, 1150), "TEA#d": (1010, 1150), "STU#e": (1560, 760)}, w=1850, h=1300, pw=250, ph=100,
                 pick={("1.0", "D9"): "D9", ("4.0", "D9"): "D9#c", ("1.0", "D11"): "D11", ("4.0", "D11"): "D11#b",
                       ("2.0", "D11"): "D11#d", ("6.0", "D11"): "D11#c", ("2.0", "D9"): "D9"}, label_pos=-0.55)
    return p


def level1_pages():
    out = []
    specs = {  # proc -> (child layout, stores, entities)
        "1.0": ({"1.1": (560, 200), "1.2": (560, 420), "1.3": (560, 640), "1.4": (560, 860)},
                {"D11": (1060, 300), "D3": (1060, 420), "D9": (1060, 540), "D1": (1060, 760)},
                {"STU": (80, 300), "TEA": (80, 600), "ADM": (80, 760), "EML": (1080, 960)}),
        "2.0": ({"2.1": (560, 160), "2.2": (560, 360), "2.3": (560, 560), "2.4": (560, 760), "2.5": (560, 950)},
                {"D2": (1080, 230), "D3": (1080, 360), "D11": (1080, 490), "D9": (1080, 650), "D1": (1080, 800), "D10": (1080, 960)},
                {"ADM#a": (80, 150), "TEA": (80, 400), "ADM": (80, 620), "ADM#c": (80, 990)}),
        "3.0": ({"3.1": (560, 170), "3.2": (560, 380), "3.3": (560, 590), "3.4": (560, 810)},
                {"D9": (1080, 160), "D4": (1080, 420), "D9#2": (1080, 560), "D3": (1080, 880)},
                {"TEA": (80, 380), "STU": (80, 820), "TEA#2": (1080, 690)}),
        "4.0": ({"4.1": (600, 230), "4.2": (600, 520), "4.3": (600, 820)},
                {"D3": (1100, 230), "D11": (1100, 340), "D7": (1100, 460), "D2": (1100, 590), "D9": (1100, 700)},
                {"STU": (80, 540), "TEA": (80, 840)}),
        "5.0": ({"5.1": (560, 160), "5.2": (560, 400), "5.3": (560, 640), "5.4": (560, 880)},
                {"D3": (1080, 230), "D9": (1080, 130), "D5": (1080, 420), "D6": (1080, 720), "D9#2": (1080, 930)},
                {"TEA": (80, 200), "STU": (80, 560), "TEA#2": (80, 900)}),
        "6.0": ({"6.1": (560, 220), "6.2": (560, 500), "6.3": (560, 800)},
                {"D3": (1080, 150), "D11": (1080, 260), "D8": (1080, 400), "D9": (1080, 700)},
                {"TEA": (80, 200), "TEA#b": (80, 470), "STU": (80, 680), "TEA#2": (80, 900)}),
    }
    for proc, (kids, flows) in L1.items():
        lay, stores, ents = specs[proc]
        # flows that reach a process outside this page (none at L1 except internal)
        out.append(dfd_page(f"dfd_l1_{proc[0]}", f"5.{proc[0]} DFD Level 1 — {proc} {P0[proc]}",
                            f"Decomposition of Level-0 process {proc}. External flows match the parent exactly (balanced); "
                            "flows between child processes are internal.", kids, flows, lay, stores, ents, h=1170, label_pos={"4.0": 0.35}.get(proc, -0.35)))
    return out


def level2_pages():
    out = []
    specs = {
        "1.2": ("1.2 Enroll student with join code", {"1.2.1": (560, 170), "1.2.2": (560, 380), "1.2.3": (560, 590), "1.2.4": (560, 800)},
                {"D11": (1080, 170), "D3": (1080, 400), "D1": (1080, 600), "D9": (1080, 700)}, {"STU": (80, 810)}, {"1.1": (80, 170)}),
        "1.4": ("1.4 Reset staff password", {"1.4.1": (560, 220), "1.4.2": (560, 480), "1.4.3": (560, 760)},
                {"D1": (1080, 780)}, {"EML": (1080, 480)}, {"1.3": (80, 220)}),
        "4.2": ("4.2 Process game action", {"4.2.1": (520, 160), "4.2.2": (520, 360), "4.2.3": (520, 560), "4.2.4": (520, 760), "4.2.5": (520, 950)},
                {"D3": (1060, 280), "D11": (1060, 390), "D7": (1060, 500), "D2": (1060, 620), "D9": (1060, 960)}, {"STU": (60, 560)}, {}),
        "5.3": ("5.3 Submit & score activity", {"5.3.1": (560, 230), "5.3.2": (560, 500), "5.3.3": (560, 780)},
                {"D6": (1080, 540), "D5": (80, 525)}, {"STU": (80, 240)}, {}),
    }
    for proc, (title, lay, stores, ents, neighbours) in specs.items():
        kids, flows = L2[proc]
        names = dict(kids)
        for nb in neighbours:  # sibling Level-1 processes shown for context
            names[nb] = next(k[nb] for k, _ in L1.values() if nb in k)
        allpos = dict(lay); allpos.update(neighbours)
        pg = dfd_page(f"dfd_l2_{proc.replace('.', '_')}", f"6. DFD Level 2 — {title}",
                      f"Decomposition of Level-1 process {proc}. Flows from sibling processes are shown with their Level-1 IDs; "
                      "external flows match the parent (balanced). Dashed grey boxes are sibling processes shown for context.",
                      names, flows, allpos, stores, ents, h=1170, context_procs=tuple(neighbours))
        out.append(pg)
    return out


# ---------------------------------------------------------- flowcharts ---
def flow_chain(p: Page, steps, x0, y0, dx=0, dy=110, w=300, h=64):
    """steps: list of (kind, text) where kind in term/proc/dec/io/db/doc."""
    shapes = {"term": "term", "proc": "rounded", "dec": "diamond", "io": "io", "db": "cyl", "doc": "doc"}
    ids = []
    for i, (k, t, role) in enumerate(steps):
        hh = 90 if k == "dec" else h
        ids.append(p.box(t, x0 + dx * i, y0 + dy * i, w, hh, role, shapes[k], size=11))
    for a, b in zip(ids, ids[1:]):
        p.edge(a, b, "", start="B", end="T")
    return ids


def flowchart_overall():
    p = Page("flow_overall", "7. System Flowchart — overall (all roles)",
             "Execution order across the system: administrators set up classes and accounts, teachers publish content, "
             "students enroll and learn; everything is stored in Supabase and change notices update other users. "
             "Dashed arrows show data that one role's work makes available to another.")
    def col(x, title, kind, steps):
        p.group(title, x, 110, 500, 930, kind, size=14)
        return flow_chain(p, steps, x + 100, 160, dy=108, w=300, h=60)
    a = col(40, "Administrator", "admin", [("term", "Start: open /admin/", "admin"), ("proc", "Sign in (email + password)", "admin"),
            ("dec", "Active admin role?", "admin"), ("proc", "Create teacher account\n→ share password setup link", "admin"),
            ("proc", "Create class, assign teacher\n(or approve class request)", "admin"), ("proc", "Add students (single / CSV)\n→ distribute join codes", "admin"),
            ("db", "Supabase: profiles, classes,\nroster, invites", "shared"), ("term", "End", "admin")])
    t = col(575, "Teacher", "teacher", [("term", "Start: open /teacher/", "teacher"), ("proc", "Sign in (or set password\nfrom setup / reset link)", "teacher"),
            ("dec", "Active teacher?", "teacher"), ("proc", "Load teacher workspace", "teacher"),
            ("proc", "Publish lessons, announcements,\nquizzes / activities", "teacher"), ("proc", "Review progress & submissions;\ngrade, attendance, reminders", "teacher"),
            ("db", "Supabase tables + Storage;\nclassroom event recorded", "shared"), ("term", "End", "teacher")])
    s = col(1110, "Student (Android app)", "student", [("term", "Start: open app", "student"), ("dec", "Saved session valid?", "student"),
            ("io", "Enter name, student no.,\njoin code", "student"), ("proc", "Join class (anonymous account\n+ join_student)", "student"),
            ("proc", "Home: choose next level\nor open Classroom", "student"), ("proc", "Play level / read lesson /\nanswer activity", "student"),
            ("db", "student-api commits progress;\nRPCs store reads & answers", "shared"), ("term", "End", "student")])
    # decision branches (the B→T arrow under each decision is the "yes" / "no" path named here)
    p.text("yes", 298, 463, 40, 16, size=10, color="#B26A00", align="left")
    p.text("no → not\nauthorized screen", 446, 382, 92, 32, size=10, color="#B26A00", align="left")
    p.text("yes", 833, 463, 40, 16, size=10, color="#2E7D4F", align="left")
    p.text("no → sign-in\nrefused", 981, 382, 80, 32, size=10, color="#2E7D4F", align="left")
    p.text("no", 1368, 357, 30, 16, size=10, color="#1F5FA8", align="left")
    p.edge(s[1], s[4], "yes", start="R", end="R", points=[(1560, 313), (1560, 622)])
    p.edge(a[6], t[3], "classes & roster available", start="R", end="L", dashed=True, points=[(555, 838), (555, 514)])
    p.edge(t[6], s[4], "lessons / classwork visible\n(Realtime notice)", start="R", end="L", dashed=True, points=[(1030, 838), (1030, 622)], pos=-0.62)
    p.edge(s[6], t[5], "progress & submissions", start="L", end="R", dashed=True, points=[(1150, 838), (1150, 730)], pos=0.55)
    legend_row(p, 40, 1065, [("shared", "term", "Start / end"), ("shared", "rounded", "Process"), ("shared", "diamond", "Decision"),
                             ("shared", "io", "User input"), ("shared", "cyl", "Supabase data"), ("dashed", "line", "Data made available")])
    return p


def legend_row(p: Page, x, y, items):
    """One-line legend for pages with no free corner."""
    xx = x
    for kind, shape, label in items:
        if shape == "line":
            a = p.add("text;", "", xx, y + 11, 1, 1); b = p.add("text;", "", xx + 50, y + 11, 1, 1)
            p.edge(a, b, "", dashed=(kind == "dashed"), start="R", end="L")
        else:
            p.box("", xx, y, 50, 22, kind, shape, size=9)
        p.text(label, xx + 58, y - 2, 150, 26, size=11, align="left")
        xx += 58 + 8 * len(label) + 40


def role_flow(name, title, sub, kind, steps, branches, w=1650, h=1170, legend_xy=None):
    p = Page(name, title, sub, w, h)
    ids = {}
    shapes = {"term": "term", "proc": "rounded", "dec": "diamond", "io": "io", "db": "cyl", "doc": "doc"}
    for key, step in steps.items():
        k, t, x, y = step[:4]
        planned = len(step) > 4 and step[4] == "planned"
        hh = 90 if k == "dec" else 62
        role = "shared" if k == "db" else ("legacy" if planned else kind)
        ids[key] = p.box(t, x, y, 260, hh, role, shapes[k], size=11, dashed=planned)
    for br in branches:
        a, b, lab, s, e = br[:5]
        p.edge(ids[a], ids[b], lab, start=s, end=e, points=br[5] if len(br) > 5 else None, pos=br[6] if len(br) > 6 else 0.0)
    lx, ly = legend_xy or (w - 340, h - 270)
    legend(p, lx, ly, [(kind, "term", "Start / end"), (kind, "rounded", "Process step"), (kind, "diamond", "Decision"),
                                 (kind, "io", "User input"), ("shared", "cyl", "Supabase data / function"),
                                 ("legacy", "rounded", "Planned (dashed, not built)")], "Flowchart symbols", 300)
    return p


def _menu(steps, branches, menu, tasks, store, end, x_task=1080, y0=360, gap=90, x_store=1375):
    """Lay out a task menu: decision -> stacked tasks -> one data store -> end (orthogonal bus routing)."""
    bus_in, bus_out = x_task - 50, x_task + 260 + 18
    store_cy = 600 + 31
    for i, key in enumerate(tasks):
        y = y0 + gap * i
        steps[key] = (*steps[key][:2], x_task, y, *steps[key][4:])
        cy = y + 31
        branches.append((menu, key, "", "R", "L", [(bus_in, 0), (bus_in, cy)]))
        if len(steps[key]) > 4 and steps[key][4] == "planned":
            continue  # a placeholder screen stores nothing
        branches.append((key, store, "", "R", "L", [(bus_out, cy), (bus_out, store_cy)]))
    steps[store] = (*steps[store][:2], x_store, 600)
    steps[end] = (*steps[end][:2], x_store, 740)
    branches.append((store, end, "", "B", "T"))


def _fix_menu_points(steps, branches, menu):
    # first waypoint of each menu branch sits level with the decision's right tip
    k, t, x, y = steps[menu][:4]
    tip = y + 45
    out = []
    for br in branches:
        if br[0] == menu and len(br) > 5 and br[5][0][1] == 0:
            br = (*br[:5], [(br[5][0][0], tip)] + br[5][1:])
        out.append(br)
    return out


def flow_student():
    S = {
        "s": ("term", "Open EduLearn app", 120, 130), "sess": ("dec", "Saved sign-in?", 120, 230),
        "join": ("io", "Enter name, student number,\njoin code", 120, 360), "anon": ("proc", "Create anonymous account", 120, 460),
        "jr": ("db", "join_student: check rate limit,\ncode & roster; enroll", 120, 560), "ok": ("dec", "Code accepted?", 120, 670),
        "err": ("proc", "Show error; ask teacher\nfor a new code", 120, 800),
        "restore": ("proc", "Restore session (refresh if expired;\n6 s budget, then Retry)", 470, 230),
        "online": ("dec", "Session valid?", 470, 340), "retry": ("proc", "Show 'Try again'\n(sign-in kept)", 470, 480),
        "home": ("proc", "Home: XP, level, next adventure", 820, 130), "choice": ("dec", "Play or Classroom?", 820, 230),
        "map": ("proc", "Level map → open unlocked level", 820, 370), "play": ("proc", "Walk, read clues, answer discoveries\n(each action → student-api)", 820, 470),
        "srv": ("db", "Engine validates; commit state\n+ receipt (revision check)", 820, 570), "ready": ("dec", "All discoveries answered?", 820, 670),
        "fin": ("proc", "Walk to marker → Finish day\n→ next level unlocked", 820, 800),
        "cls": ("proc", "Classroom: stream, classwork,\npeople, reminders", 1180, 370), "les": ("proc", "Read lesson → record_lesson_read\n(files via lesson-api)", 1180, 470),
        "act": ("proc", "Start activity → submit answers\n(server scores with private key)", 1180, 580), "grade": ("proc", "See returned grade & feedback", 1180, 690),
        "end": ("term", "Close app (progress saved)", 1000, 930),
    }
    B = [("s", "sess", "", "B", "T"), ("sess", "join", "no", "B", "T"), ("sess", "restore", "yes", "R", "L"), ("join", "anon", "", "B", "T"),
         ("anon", "jr", "", "B", "T"), ("jr", "ok", "", "B", "T"), ("ok", "err", "no", "B", "T"),
         ("err", "join", "", "L", "L", [(95, 831), (95, 391)]),
         ("ok", "home", "yes", "R", "L", [(395, 715), (395, 161)], -0.93),
         ("restore", "online", "", "B", "T"), ("online", "retry", "no (offline)", "B", "T"),
         ("retry", "restore", "Try again", "L", "L", [(445, 511), (445, 261)]),
         ("online", "home", "yes", "R", "T", [(750, 385), (750, 105), (930, 105)], -0.8), ("home", "choice", "", "B", "T"),
         ("choice", "map", "play", "B", "T"), ("choice", "cls", "classroom", "R", "T", [(1310, 275)]), ("map", "play", "", "B", "T"),
         ("play", "srv", "", "B", "T"), ("srv", "ready", "", "B", "T"), ("ready", "play", "no", "L", "L", [(790, 715), (790, 501)]),
         ("ready", "fin", "yes", "B", "T"), ("cls", "les", "", "B", "T"), ("les", "act", "", "B", "T"), ("act", "grade", "", "B", "T"),
         ("fin", "end", "", "B", "T", [(950, 895), (1130, 895)]), ("grade", "end", "", "B", "R", [(1310, 961)])]
    return role_flow("flow_student", "7a. System Flowchart — Student (Android app)",
                     "Execution order in the student app. Gameplay and classroom calls go to Supabase; the app never writes progress tables directly.",
                     "student", S, B, legend_xy=(40, 890))


def _staff_signin(S, B, portal, setpw_text, req_text, role_text, deny_text):
    S.update({
        "s": ("term", f"Open {portal}", 60, 130), "link": ("dec", "Opened from setup /\nreset email link?", 60, 230),
        "setpw": ("io", setpw_text, 60, 380), "signin": ("io", "Email + password", 420, 130),
        "forgot": ("dec", "Forgot password?", 420, 230), "req": ("proc", req_text, 420, 380),
        "role": ("dec", role_text, 740, 230), "deny": ("proc", deny_text, 1040, 244),
    })
    B += [("s", "link", "", "B", "T"), ("link", "setpw", "yes", "B", "T"),
          ("link", "signin", "no", "R", "L", [(370, 275), (370, 161)]), ("signin", "forgot", "", "B", "T"),
          ("forgot", "req", "yes", "B", "T"), ("forgot", "role", "no", "R", "L"),
          ("req", "setpw", "email link", "L", "R"),
          ("setpw", "role", "", "B", "L", [(190, 480), (710, 480), (710, 275)]),
          ("role", "deny", "no", "R", "L")]


def flow_teacher():
    S, B = {}, []
    _staff_signin(S, B, "/teacher/", "Set your password", "Request reset email\n(sent by Gmail SMTP)",
                  "Active teacher role?", "Show access message")
    S.update({
        "ws": ("db", "teacher_workspace: classes, roster,\nprogress, classwork, submissions", 740, 560),
        "pick": ("dec", "Task?", 740, 680),
        "lesson": ("proc", "Publish text lesson / upload file /\nannouncement", 0, 0), "cw": ("proc", "Create quiz / activity\n(all or selected students)", 0, 0),
        "rev": ("proc", "Review submissions → return\ngrade & feedback / reopen", 0, 0), "att": ("proc", "Take attendance; send reminders", 0, 0),
        "codes": ("proc", "Issue replacement join code", 0, 0), "req2": ("proc", "Request a new class", 0, 0),
        "store": ("db", "RPCs write tables; classroom_events\nnotify students & refresh views", 0, 0),
        "end": ("term", "Sign out", 0, 0),
    })
    B += [("role", "ws", "yes", "B", "T", [(870, 520)]), ("ws", "pick", "", "B", "T")]
    _menu(S, B, "pick", ["lesson", "cw", "rev", "att", "codes", "req2"], "store", "end")
    B = _fix_menu_points(S, B, "pick")
    return role_flow("flow_teacher", "7b. System Flowchart — Teacher portal",
                     "Sign-in (setup and reset links work on any device) and the six teaching tasks reached from the class workspace. "
                     "Each task writes through a Supabase RPC or lesson-api.", "teacher", S, B)


def flow_admin():
    S, B = {}, []
    _staff_signin(S, B, "/admin/", "Choose a new password\n(twice)", "Request reset email\n(sent by Gmail SMTP)",
                  "Active admin role?", "Not authorized screen")
    S.update({
        "dash": ("proc", "Dashboard (live school records)", 740, 560), "pick": ("dec", "Section?", 740, 680),
        "teach": ("proc", "Teachers: create account, enable /\ndisable, admin role, setup link", 0, 0),
        "class": ("proc", "Classes: create, edit, archive,\nregenerate class code", 0, 0),
        "reqs": ("proc", "Class requests: approve / decline", 0, 0),
        "stud": ("proc", "Students: add, CSV import, move,\ndeactivate → join codes", 0, 0),
        "set": ("proc", "Settings: school profile,\nadministrators", 0, 0),
        "rep": ("proc", "Reports: 'later release' notice\n(planned)", 0, 0, "planned"),
        "fn": ("db", "staff-admin function / admin RPCs\n→ profiles, classes, roster, invites", 0, 0),
        "end": ("term", "Sign out", 0, 0),
    })
    B += [("role", "dash", "yes", "B", "T", [(870, 520)]), ("dash", "pick", "", "B", "T")]
    _menu(S, B, "pick", ["teach", "class", "reqs", "stud", "set", "rep"], "fn", "end")
    B = _fix_menu_points(S, B, "pick")
    return role_flow("flow_admin", "7c. System Flowchart — Admin portal",
                     "Admin sign-in and the six portal sections. Reports is a placeholder screen in this build (planned).",
                     "admin", S, B)


# ------------------------------------------------------------ use cases ---
def uc_page(name, title, sub, actors, cases, links, rels, boundary=(330, 110, 980, 1010), w=1650, h=1170, notes=None):
    p = Page(name, title, sub, w, h)
    bx, by, bw, bh = boundary
    p.group("EduLearn Classroom System", bx, by, bw, bh, "external", size=14)
    ids = {}
    for key, (label, x, y, kind) in actors.items():
        ids[key] = p.box(label, x, y, 50, 90, kind, "actor", size=12, bold=True)
    for key, (label, x, y, kind, planned) in cases.items():
        ids[key] = p.box(label + ("\n(planned)" if planned else ""), x, y, 250, 64, "planned" if planned else kind, "ellipse",
                         size=11, dashed=planned)
    for a, b in links:
        p.edge(ids[a], ids[b], "", arrow="none", color="#546E7A", width=1.3)
    for a, b, stereo in rels:  # include: base → included ; extend: extension → base
        p.edge(ids[a], ids[b], f"«{stereo}»", dashed=True, arrow="open", endfill=0, color="#6B4FA0", size=10)
    legend(p, w - 330, h - 210, [("external", "actor", "Actor"), ("shared", "ellipse", "Use case"),
                                 ("planned", "ellipse", "Planned (dashed)"), ("dashed", "line", "«include» / «extend»")], "UML notation", 300)
    if notes:
        p.box(notes, 790, 900, 490, 110, "external", "note", size=11)
    return p


def uc_overall():
    A = {"STU": ("Student", 120, 300, "student"), "TEA": ("Teacher", 120, 700, "teacher"), "ADM": ("Administrator", 1460, 300, "admin"),
         "EML": ("Email service\n(secondary)", 1460, 690, "external")}
    U = {"join": ("Join class with code", 400, 160, "student", False), "play": ("Play gameplay level", 400, 260, "student", False),
         "lesson": ("Read lessons & announcements", 400, 360, "student", False), "act": ("Take quiz / activity", 400, 460, "student", False),
         "signin": ("Sign in", 700, 600, "shared", False), "reset": ("Reset forgotten password", 700, 740, "shared", False),
         "pub": ("Publish lessons & classwork", 400, 760, "teacher", False), "grade": ("Grade & return work", 400, 850, "teacher", False),
         "track": ("Monitor progress & attendance", 400, 940, "teacher", False), "reqc": ("Request a class", 400, 1030, "teacher", False),
         "mclass": ("Manage classes & requests", 1000, 150, "admin", False), "mstud": ("Manage student roster", 1000, 240, "admin", False),
         "mteach": ("Manage teacher accounts", 1000, 330, "admin", False), "msett": ("Maintain school settings", 1000, 420, "admin", False),
         "rep": ("View school-wide reports", 1000, 900, "admin", True)}
    L = [("STU", "join"), ("STU", "play"), ("STU", "lesson"), ("STU", "act"), ("TEA", "pub"), ("TEA", "grade"), ("TEA", "track"),
         ("TEA", "reqc"), ("TEA", "signin"), ("ADM", "signin"), ("ADM", "mclass"), ("ADM", "mstud"), ("ADM", "mteach"),
         ("ADM", "msett"), ("ADM", "rep"), ("reset", "EML")]
    R = [("reset", "signin", "extend")]
    return uc_page("uc_overall", "8. Use Case Diagram — overall system",
                   "All three roles use one shared system and backend. Students use device sign-in through 'Join class'; "
                   "staff sign in with email. Detailed role pages follow.", A, U, L, R)


def uc_student():
    A = {"STU": ("Student", 120, 470, "student")}
    U = {"join": ("Join class with code", 450, 140, "student", False), "char": ("Choose character", 450, 230, "student", False),
         "play": ("Play gameplay level", 450, 320, "student", False), "clue": ("Read clues (explorer journal)", 800, 270, "student", False),
         "ans": ("Answer discovery question", 800, 370, "student", False), "hint": ("Use a hint", 1040, 490, "student", False),
         "fin": ("Finish level & unlock next", 450, 410, "student", False), "gabay": ("Use Gabay help (Filipino words\nwith Chinese / English)", 450, 500, "student", False),
         "lesson": ("Read lessons & announcements", 450, 590, "student", False), "act": ("Take quiz / activity", 450, 680, "student", False),
         "grade": ("View returned grades", 450, 770, "student", False), "rem": ("View class reminders", 450, 860, "student", False),
         "resume": ("Resume after offline / restart", 450, 950, "student", False)}
    L = [("STU", k) for k in ["join", "char", "play", "fin", "gabay", "lesson", "act", "grade", "rem", "resume"]]
    R = [("play", "clue", "include"), ("play", "ans", "include"), ("hint", "ans", "extend")]
    return uc_page("uc_student", "8a. Use Case Diagram — Student",
                   "Student goals in the Android app. Playing a level always involves reading clues and answering discoveries (include); "
                   "a hint is optional while answering (extend).", A, U, L, R,
                   notes="Notes: progress is saved by the server after every action, so there is no separate 'save' use case. "
                         "Joining creates the device account; there is no student password.")


def uc_teacher():
    A = {"TEA": ("Teacher", 120, 470, "teacher"), "EML": ("Email service\n(secondary)", 1400, 125, "external")}
    U = {"signin": ("Sign in", 450, 140, "teacher", False), "reset": ("Reset forgotten password", 800, 140, "teacher", False),
         "lesson": ("Publish text / file lesson", 450, 240, "teacher", False), "ann": ("Post announcement", 450, 330, "teacher", False),
         "cw": ("Create quiz / activity", 450, 420, "teacher", False), "sel": ("Assign to selected students", 800, 420, "teacher", False),
         "rev": ("Review submissions", 450, 510, "teacher", False), "ret": ("Return grade & feedback", 800, 510, "teacher", False),
         "reopen": ("Reopen a student attempt", 800, 600, "teacher", False),
         "prog": ("View student progress & gradebook", 450, 600, "teacher", False), "att": ("Take attendance", 450, 690, "teacher", False),
         "rem": ("Send class reminder", 450, 780, "teacher", False), "code": ("Issue replacement join code", 450, 870, "teacher", False),
         "req": ("Request a class", 450, 960, "teacher", False)}
    L = [("TEA", k) for k in ["signin", "lesson", "ann", "cw", "rev", "prog", "att", "rem", "code", "req"]] + [("reset", "EML")]
    R = [("reset", "signin", "extend"), ("sel", "cw", "extend"), ("rev", "ret", "include"), ("reopen", "rev", "extend")]
    return uc_page("uc_teacher", "8b. Use Case Diagram — Teacher",
                   "Teacher goals in the teacher portal. Extensions: password reset (from sign-in), selecting specific students for classwork, "
                   "and reopening an attempt while reviewing.", A, U, L, R,
                   notes="Notes: Analytics, Calendar, Rewards and Reports pages are read-only views of the same workspace data "
                         "and are covered by 'View student progress & gradebook'.")


def uc_admin():
    A = {"ADM": ("Administrator", 120, 470, "admin"), "EML": ("Email service\n(secondary)", 1400, 125, "external")}
    U = {"signin": ("Sign in", 450, 140, "admin", False), "reset": ("Reset forgotten password", 800, 140, "admin", False),
         "tacct": ("Create teacher account", 450, 240, "admin", False), "tlink": ("Get password setup link", 800, 240, "admin", False),
         "tstat": ("Enable / disable teacher", 450, 330, "admin", False), "role": ("Grant / remove admin role", 450, 420, "admin", False),
         "class": ("Create / edit / archive class", 450, 510, "admin", False), "code": ("Regenerate class code", 800, 510, "admin", False),
         "req": ("Approve / decline class request", 450, 600, "admin", False), "stu": ("Add student", 450, 690, "admin", False),
         "csv": ("Import students from CSV", 800, 690, "admin", False), "move": ("Edit / move / deactivate student", 450, 780, "admin", False),
         "set": ("Maintain school settings", 450, 870, "admin", False), "rep": ("View school-wide reports", 450, 960, "admin", True)}
    L = [("ADM", k) for k in ["signin", "tacct", "tstat", "role", "class", "req", "stu", "move", "set", "rep"]] + [("reset", "EML")]
    R = [("reset", "signin", "extend"), ("tacct", "tlink", "include"), ("code", "class", "extend"), ("csv", "stu", "extend")]
    return uc_page("uc_admin", "8c. Use Case Diagram — Administrator",
                   "Admin goals in the admin portal. Creating a teacher always returns a password setup link (include); "
                   "CSV import, code regeneration and password reset are optional extensions.", A, U, L, R,
                   notes="Notes: 'Get password setup link' can also be opened on its own from the Teachers page (that direct "
                         "association is left out so lines do not cross). "
                         "School-wide reports are a placeholder page (planned).")


# ================================================================= build ==
FILES = {
    "01-conceptual-framework": [conceptual()],
    "02-software-architecture": [architecture()],
    "03-dfd-context": [context()],
    "04-dfd-level-0": [level0()],
    "05-dfd-level-1": level1_pages(),
    "06-dfd-level-2": level2_pages(),
    "07-system-flowchart": [flowchart_overall(), flow_student(), flow_teacher(), flow_admin()],
    "08-use-case": [uc_overall(), uc_student(), uc_teacher(), uc_admin()],
}

if __name__ == "__main__":
    manifest = {}
    allpages = []
    for fname, pgs in FILES.items():
        manifest[fname] = [p.name for p in pgs]
        allpages.extend(pgs)
    for fname, pgs in FILES.items():
        write_file(fname, pgs)
    (OUT / "src" / "manifest.json").write_text(json.dumps(manifest, indent=1), encoding="utf-8")
    print("balanced: context/L0/L1/L2 OK;", sum(len(v) for v in manifest.values()), "pages")
    print(json.dumps(manifest))
