"""Turn the CurseForge description (Markdown) into a page you can copy from with formatting kept.

CurseForge's description editor is a rich-text editor: pasted Markdown shows raw ** and |, but text
copied from a web page keeps its formatting. This writes build/curseforge_description.html, with
"Copy summary" and "Copy description" buttons, and opens it in the browser.

Usage (from the repo root):
  python -I scripts/curseforge_html.py [docs/CURSEFORGE.md] [--no-open]

Layout of the Markdown file:
  - The summary (the line under the project name) is a "> " quote line before the first "---",
    or the "- **Summary:** ..." project field.
  - The description is everything after the first line that is exactly "---".
Standard library only.
"""
import html
import os
import re
import sys
import webbrowser

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_SRC = os.path.join(ROOT, "docs", "CURSEFORGE.md")
OUT = os.path.join(ROOT, "build", "curseforge_description.html")


# --- Inline Markdown ---------------------------------------------------------------------------
TRAIL = ".,;:!?)"


def inline(text):
    """Escape HTML, then convert **bold**, *italic*, `code`, [text](url) and bare https:// links."""
    tokens = []

    def keep(fragment):
        tokens.append(fragment)
        return "\x00%d\x00" % (len(tokens) - 1)

    s = html.escape(text, quote=True)
    s = re.sub(r"`([^`]+)`", lambda m: keep("<code>%s</code>" % m.group(1)), s)
    s = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)",
               lambda m: keep('<a href="%s">%s</a>' % (m.group(2), inline_marks(m.group(1)))), s)

    def bare(m):
        url = m.group(0)
        tail = ""
        while url and url[-1] in TRAIL:
            url, tail = url[:-1], url[-1] + tail
        return keep('<a href="%s">%s</a>' % (url, url)) + tail

    s = re.sub(r"https?://[^\s<\x00]+", bare, s)
    s = inline_marks(s)
    return re.sub(r"\x00(\d+)\x00", lambda m: tokens[int(m.group(1))], s)


def inline_marks(s):
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    return re.sub(r"(?<![*\w])\*(?!\s)(.+?)(?<!\s)\*(?![*\w])", r"<em>\1</em>", s)


# --- Blocks ------------------------------------------------------------------------------------
def cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def blocks(lines):
    """Convert Markdown lines to HTML: headings, "- " lists, | tables |, paragraphs."""
    out, para, i = [], [], 0

    def flush():
        if para:
            out.append("<p>%s</p>" % inline(" ".join(para)))
            para.clear()

    while i < len(lines):
        line = lines[i].rstrip()
        m = re.match(r"^(#{1,3})\s+(.*)$", line)
        if not line.strip():
            flush()
            i += 1
        elif m:
            flush()
            n = len(m.group(1))
            out.append("<h%d>%s</h%d>" % (n, inline(m.group(2)), n))
            i += 1
        elif re.match(r"^\s*- ", line):
            flush()
            # nested lists by indentation: each deeper indent opens a <ul> inside the previous <li>
            stack = []  # indents of the open lists
            while i < len(lines) and re.match(r"^\s*- ", lines[i]):
                indent = len(lines[i]) - len(lines[i].lstrip())
                item = inline(re.sub(r"^\s*- ", "", lines[i].rstrip()))
                if not stack or indent > stack[-1]:
                    if stack:
                        out[-1] = out[-1][:-len("</li>")]  # reopen the parent item
                    out.append("<ul>")
                    stack.append(indent)
                else:
                    while len(stack) > 1 and indent < stack[-1]:
                        out.append("</ul></li>")
                        stack.pop()
                out.append("<li>%s</li>" % item)
                i += 1
            while stack:
                out.append("</ul>" + ("</li>" if len(stack) > 1 else ""))
                stack.pop()
        elif line.lstrip().startswith("|"):
            flush()
            rows = []
            while i < len(lines) and lines[i].lstrip().startswith("|"):
                rows.append(lines[i])
                i += 1
            out.append('<table border="1" cellpadding="6" cellspacing="0">')
            out.append("  <tr>%s</tr>" % "".join("<th>%s</th>" % inline(c) for c in cells(rows[0])))
            for row in rows[1:]:
                if re.match(r"^\s*\|?[\s:|-]+\|?\s*$", row):
                    continue  # the |---| separator row
                out.append("  <tr>%s</tr>" % "".join("<td>%s</td>" % inline(c) for c in cells(row)))
            out.append("</table>")
        else:
            para.append(line.strip())
            i += 1
    flush()
    return "\n".join(out)


# --- Source file -------------------------------------------------------------------------------
def split_source(text):
    """Returns (summary text or None, description lines)."""
    lines = text.splitlines()
    try:
        cut = next(i for i, l in enumerate(lines) if l.strip() == "---")
    except StopIteration:
        raise SystemExit("no '---' line: cannot tell where the description starts")
    head, desc = lines[:cut], lines[cut + 1:]
    summary = None
    for l in head:
        if l.startswith("> "):
            summary = l[2:].strip()
            break
    if summary is None:
        for l in head:
            m = re.match(r"^\s*- \*\*Summary:\*\*\s*(.+)$", l)
            if m:
                summary = m.group(1).strip()
                break
    return summary, desc


# --- Page --------------------------------------------------------------------------------------
PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>CurseForge description</title>
</head>
<body style="margin:0; font-family:Segoe UI, Arial, sans-serif; font-size:15px; line-height:1.5; color:#1b1b1b; background:#ffffff;">
<div style="position:sticky; top:0; background:#f1ede4; border-bottom:1px solid #cfc6b4; padding:10px 16px; display:flex; gap:10px; align-items:center; flex-wrap:wrap;">
  <button type="button" onclick="copyPart('summary', this)" style="font-size:14px; padding:6px 14px; cursor:pointer;">Copy summary</button>
  <button type="button" onclick="copyPart('description', this)" style="font-size:14px; padding:6px 14px; cursor:pointer;">Copy description</button>
  <span style="color:#555; font-size:13px;">Then paste into the matching field on curseforge.com (the description editor keeps the formatting).</span>
</div>
<div style="max-width:820px; margin:0 auto; padding:16px;">
  <p style="margin:16px 0 4px; color:#666; font-size:12px; text-transform:uppercase; letter-spacing:.05em;">Summary</p>
  <div id="summary" style="border:1px solid #ddd; padding:8px 12px;">%(summary)s</div>
  <p style="margin:24px 0 4px; color:#666; font-size:12px; text-transform:uppercase; letter-spacing:.05em;">Description</p>
  <div id="description" style="border:1px solid #ddd; padding:4px 16px;">
%(description)s
  </div>
</div>
<script>
function copyPart(id, button) {
  var label = button.textContent;
  var ok = false;
  var range = document.createRange();
  range.selectNodeContents(document.getElementById(id));
  var sel = window.getSelection();
  sel.removeAllRanges();
  sel.addRange(range);
  try { ok = document.execCommand("copy"); } catch (e) { ok = false; }
  button.textContent = ok ? "Copied" : "Press Ctrl+C";
  if (ok) { sel.removeAllRanges(); }
  setTimeout(function () { button.textContent = label; }, 2000);
}
</script>
</body>
</html>
"""


def main(argv):
    no_open = "--no-open" in argv
    args = [a for a in argv if not a.startswith("--")]
    src = os.path.abspath(args[0]) if args else DEFAULT_SRC
    with open(src, encoding="utf-8") as fh:
        summary, desc = split_source(fh.read())
    page = PAGE % {
        "summary": inline(summary) if summary else "<em>(no summary found)</em>",
        "description": blocks(desc),
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(page)
    print("wrote %s" % os.path.relpath(OUT, os.getcwd()))
    if not no_open:
        webbrowser.open("file:///" + OUT.replace("\\", "/"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
