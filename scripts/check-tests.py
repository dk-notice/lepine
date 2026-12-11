#!/usr/bin/env python3
# This project's settings for the check below (the project's own: an update never changes them).
# /start-project fills them in for the project's test tool. Empty TEST_PATTERN: not checked.
# Test source files, as globs from the repository root ("**/" is any folders), e.g.
# ("Tests/**/*.swift",) or ("tests/**/test_*.py",).
TEST_FILES = ("Tests/**/*.swift",)
# One match per test declaration; group 1, if any, is the test's name. Examples:
# Swift Testing r"@Test\b[^\n]*\n?\s*func\s+(\w+)", XCTest r"func\s+(test\w*)\s*\(",
# pytest r"^\s*def\s+(test_\w+)", Rust r"#\[test\]\s*(?:#\[[^\]]*\]\s*)*fn\s+(\w+)".
# Lepine: the attribute may span several lines (`@Test(arguments: [...])`), so it runs to the next
# `func` with no other attribute between.
TEST_PATTERN = r"@Test\b[^@]*?\bfunc\s+(\w+)"
# One match per skip or expected-failure marker, e.g. Swift Testing r"\.disabled\(|withKnownIssue",
# XCTest r"XCTSkip", pytest r"@pytest\.mark\.(skip|xfail)|pytest\.skip\(", Rust r"#\[ignore\b".
SKIP_PATTERN = r"\.disabled\(|withKnownIssue"

# template:start check-tests
"""Fail when tests were removed or skipped (CLAUDE.md, "Testing": never delete or skip a test to
make a check pass). It reads the test source, it doesn't run anything:

    scripts/check-tests.py                 # compare with where this branch left main
    scripts/check-tests.py --base <ref>    # compare with another commit (CI passes one)

The base, by default: on `main`, the commit before; on another branch, where it left `main`.
Compared with the base, it fails when

1. fewer tests are declared (matches of TEST_PATTERN in TEST_FILES), unless each test that
   disappeared is named in `docs/testing.md` under "Removed with the owner's OK". A rename keeps
   the count, so it passes.
2. more skip or expected-failure markers (SKIP_PATTERN) appear in a file, unless that file is
   named in the same list.

The list's lines look like: - `testName` or `Tests/File.swift`: why (owner, 2026-12-10).
It can't tell a test weakened from inside (an assert deleted): that stays the reviewer's job.

It also prints the change's test cost, for the step's report: tests added and gone, and the
full-run time at the base and now, from build/test-times.log (written by scripts/test.sh).
Tests only ever being added, and slow ones, are what this line makes visible.
"""
import argparse
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

root = Path(__file__).resolve().parent.parent
AGREED_DOC = root / "docs" / "testing.md"
AGREED_HEADING = "Removed with the owner's OK"
TIMES_LOG = root / "build" / "test-times.log"
TEST_FILES = tuple(globals().get("TEST_FILES", ()))
TEST_PATTERN = globals().get("TEST_PATTERN", "")
SKIP_PATTERN = globals().get("SKIP_PATTERN", "")


def git(*args):
    out = subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)
    return out.stdout if out.returncode == 0 else None


def glob_regex(pattern):
    """A glob as a regular expression: "**/" any folders, "*" within one name, "?" one char."""
    out, i = "", 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            out, i = out + "(?:.*/)?", i + 3
        elif pattern[i] == "*":
            out, i = out + "[^/]*", i + 1
        elif pattern[i] == "?":
            out, i = out + "[^/]", i + 1
        else:
            out, i = out + re.escape(pattern[i]), i + 1
    return re.compile(out + r"\Z")


def is_test_file(path, globs=[glob_regex(g) for g in TEST_FILES]):
    return any(g.match(path) for g in globs)


def scan(texts):
    """(Counter of test names, {file: number of skip markers}) for {path: text}."""
    tests, skips = Counter(), {}
    test_re = re.compile(TEST_PATTERN, re.MULTILINE)
    skip_re = re.compile(SKIP_PATTERN, re.MULTILINE) if SKIP_PATTERN else None
    for path, text in texts.items():
        for m in test_re.finditer(text):
            tests[m.group(1) if test_re.groups else m.group(0).strip()] += 1
        if skip_re:
            skips[path] = len(skip_re.findall(text))
    return tests, skips


def texts_now():
    listed = git("ls-files", "--cached", "--others", "--exclude-standard") or ""
    out = {}
    for path in listed.splitlines():
        if is_test_file(path) and (root / path).is_file():
            out[path] = (root / path).read_text(encoding="utf-8", errors="replace")
    return out


def texts_at(ref):
    listed = git("ls-tree", "-r", "--name-only", ref) or ""
    return {p: git("show", f"{ref}:{p}") or "" for p in listed.splitlines() if is_test_file(p)}


def agreed():
    """Names and paths in docs/testing.md's "Removed with the owner's OK" section."""
    if not AGREED_DOC.exists():
        return set()
    names, inside = set(), False
    for line in AGREED_DOC.read_text(encoding="utf-8").splitlines():
        if line.startswith("#"):
            inside = line.lstrip("#").strip() == AGREED_HEADING
        elif inside and line.lstrip().startswith("-"):
            names.update(re.findall(r"`([^`]+)`", line))
    return names


def run_time_at(ref, since=None):
    """Seconds of the latest recorded full run on `ref` or a commit in its history (and not in
    `since`'s, so a branch never shows its base's run as its own), else None."""
    if not TIMES_LOG.exists():
        return None
    def has(commit, ref):
        return git("merge-base", "--is-ancestor", commit, ref) is not None
    for line in reversed(TIMES_LOG.read_text(encoding="utf-8").splitlines()):
        commit, _, seconds = line.partition(" ")
        if seconds.strip().isdigit() and has(commit, ref) and not (since and has(commit, since)):
            return int(seconds)
    return None


def cost_line(base, old_tests, new_tests):
    """One line for the step's report: how the tests and the full run's time changed."""
    added, gone = sum((new_tests - old_tests).values()), sum((old_tests - new_tests).values())
    before, now = run_time_at(base), run_time_at("HEAD", since=base)
    time = (f"full run {before} s -> {now} s" if before is not None and now is not None
            else f"full run {now} s (none recorded at the base)" if now is not None
            else "full run time not recorded since the base (a passing full scripts/test.sh "
                 "records it)")
    return (f"Test cost: {sum(old_tests.values())} -> {sum(new_tests.values())} tests "
            f"(+{added} new, -{gone} gone); {time}.")


def default_base():
    branch = (git("symbolic-ref", "--short", "-q", "HEAD") or "").strip()
    if branch == "main":
        return "HEAD^"
    for main in ("main", "origin/main"):
        base = git("merge-base", "HEAD", main)
        if base:
            return base.strip()
    return None


def main():
    parser = argparse.ArgumentParser(description="Fail when tests were removed or skipped.")
    parser.add_argument("--base", help="commit to compare with")
    args = parser.parse_args()
    if not TEST_PATTERN or not TEST_FILES:
        print("Tests check: not set up (TEST_PATTERN and TEST_FILES at the top of "
              "scripts/check-tests.py are empty): nothing checked.")
        return 0
    base = args.base or default_base()
    if base and not git("rev-parse", "--verify", "-q", f"{base}^{{commit}}"):
        if base == "HEAD^" and not git("rev-parse", "--verify", "-q", "HEAD^"):
            print("Tests check: the first commit, nothing to compare with.")
            return 0
        base = None
    if not base:
        print(f"Tests check: can't find the commit to compare with ({args.base or 'main'}). "
              "In CI, check out the full history (fetch-depth: 0).")
        return 1

    old_tests, old_skips = scan(texts_at(base))
    new_tests, new_skips = scan(texts_now())
    ok = agreed()
    problems = []
    if sum(new_tests.values()) < sum(old_tests.values()):
        gone = sorted(n for n in (old_tests - new_tests) if n not in ok)
        if gone:
            problems.append(f"{sum(old_tests.values())} tests at {base[:12]}, "
                            f"{sum(new_tests.values())} now. Gone: {', '.join(gone)}")
    for path, count in sorted(new_skips.items()):
        before = old_skips.get(path, 0)
        if count > before and path not in ok:
            problems.append(f"{path}: {count - before} new skip or expected-failure marker(s)")
    print(cost_line(base, old_tests, new_tests))
    for p in problems:
        print(f"Tests check: {p}")
    if problems:
        print(f"Tests may be removed or skipped only with the owner's OK, named in "
              f"docs/testing.md under \"{AGREED_HEADING}\" (CLAUDE.md, \"Testing\").")
        return 1
    print(f"Tests check passed: {sum(new_tests.values())} tests "
          f"(base {base[:12]}: {sum(old_tests.values())}), no new skip markers.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
# template:end check-tests
