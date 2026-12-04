#!/usr/bin/env python3
"""Mechanical checks on the docs: things a script can settle exactly, so readers needn't.

    scripts/check-docs.py

1. Every relative Markdown link points at a file that exists, and its #section at a heading there
   (GitHub's rule for heading anchors). Checked in every tracked .md file.
2. Every file path named in backticks (`src/model/Scene.py`, `scripts/test.sh`) exists. Checked:
   names with a known extension, and slash paths that start in a top-level folder of the
   repository. Generated paths (GENERATED, e.g. `build/`) are skipped. Checked in the current docs only: the README,
   docs/*.md and docs/features/. The plan and the ideas list name files not written yet; files
   listed in NOT_CURRENT are skipped too. Placeholders (`X.swift`, `<name>`) are skipped. A bare
   file name passes if any tracked file has that name.
3. docs/ideas.md holds only ideas not yet built: no "**Planned: step N**" naming a step in the
   finished-steps table of docs/plan.md, and no "**Done" or "**Built" marker.

Add project-specific checks below (test names named in the docs exist, a count in a doc matches the
code). Prints each problem as file:line and exits 1 if there were any. It cannot tell whether a
sentence is true: that is the fact-check agent's job (docs/howto.md, "Docs for a step").
"""
import re
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
NOT_CURRENT = {"plan.md", "ideas.md", "references.md", "_template.md"}
# Paths that tools write and git ignores, so the docs may name them before they exist.
GENERATED = ("build/",)
EXTENSIONS = {"md", "py", "sh", "js", "ts", "tsx", "jsx", "json", "toml", "yaml", "yml", "swift",
              "metal", "h", "c", "cc", "cpp", "rs", "go", "rb", "java", "kt", "html", "css", "sql"}

tracked = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard"],
                         cwd=root, capture_output=True, text=True, check=True)
files = [root / line for line in tracked.stdout.splitlines()]
existing = {f.relative_to(root).as_posix() for f in files if f.exists()}
names = {Path(p).name for p in existing}
dirs = {Path(p).parent.as_posix() for p in existing}
top_level = {p.split("/")[0] for p in existing if "/" in p}
dirs |= {"/".join(d.split("/")[:i]) for d in list(dirs) for i in range(1, d.count("/") + 2)}
markdown = [f for f in files if f.suffix == ".md" and f.exists()]
current = [f for f in markdown
           if f.name not in NOT_CURRENT and (
               f.parent == root / "docs" / "features" or f.parent == root / "docs"
               or f == root / "README.md")]

problems = []


def report(path, line_no, message):
    problems.append(f"{path.relative_to(root)}:{line_no}: {message}")


def anchor(heading):
    """GitHub's anchor for a heading: lower case, punctuation dropped, spaces to hyphens."""
    text = re.sub(r"[`*_]", "", heading.strip().lower())
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors_of(path):
    found, counts, in_code = set(), {}, False
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("```"):
            in_code = not in_code
        m = None if in_code else re.match(r"#{1,6}\s+(.*)", line)
        if m:
            a = anchor(m.group(1))
            n = counts.get(a, 0)
            found.add(a if n == 0 else f"{a}-{n}")
            counts[a] = n + 1
    return found


def lines_outside_code(path):
    in_code = False
    for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.startswith("```"):
            in_code = not in_code
            continue
        if not in_code and not line.lstrip().startswith("<!--"):
            yield no, line


# 1. Links and anchors.
for md in markdown:
    for no, line in lines_outside_code(md):
        for target in re.findall(r"\]\(([^)\s]+)\)", line):
            if re.match(r"[a-z]+:", target) or target.startswith("/"):
                continue
            file_part, _, section = target.partition("#")
            dest = (md.parent / file_part).resolve() if file_part else md
            if not dest.exists():
                report(md, no, f"link to missing file: {target}")
            elif section and dest.suffix == ".md" and section not in anchors_of(dest):
                report(md, no, f"link to missing section: {target}")

# 2. Files named in backticks.
for md in current:
    for no, line in lines_outside_code(md):
        for name in re.findall(r"`([^`\s]+)`", line):
            name = name.rstrip("/")
            if name.startswith(GENERATED) or name.startswith(("/", "-", "$", "~", "http")):
                continue
            ext = name.rsplit(".", 1)[-1] if "." in Path(name).name else ""
            # A slash path without a known extension (an owner/repo name, a folder) is checked
            # only when it starts in one of the repository's own top-level folders.
            if ext not in EXTENSIONS and name.split("/")[0] not in top_level:
                continue
            if re.search(r"[<>*{}()]|\bX\.", name) or Path(name).stem in {"X", "x", "name"}:
                continue
            if name in existing or name in dirs or ("/" not in name and name in names):
                continue
            report(md, no, f"names a file that doesn't exist: {name}")

# 3. No built ideas left in ideas.md.
plan, ideas = root / "docs" / "plan.md", root / "docs" / "ideas.md"
if plan.exists() and ideas.exists():
    finished = set()
    in_table = False
    for line in plan.read_text(encoding="utf-8").splitlines():
        if line.startswith("## Finished steps"):
            in_table = True
        elif line.startswith("#"):
            in_table = False
        elif in_table and line.startswith("|"):
            cell = line.split("|")[1].strip()
            finished |= set(re.findall(r"\d+[a-z]?", cell))
    for no, line in lines_outside_code(ideas):
        for step in re.findall(r"\*\*Planned: step (\d+[a-z]?)", line):
            if step in finished:
                report(ideas, no, f"idea planned for finished step {step}: delete it")
        if re.search(r"\*\*(Done|Built)", line):
            report(ideas, no, "built idea left in ideas.md: delete it")

for p in problems:
    print(p)
sys.exit(1 if problems else 0)
