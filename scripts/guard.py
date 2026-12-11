#!/usr/bin/env python3
# This project's settings for the guard below (the project's own: an update never changes them).
# Commands that run the test tool directly instead of through scripts/test.sh: a regular
# expression searched for in each simple command, e.g. r"^swift test\b" or r"^pytest\b". Only the
# test commands: a build the project runs for other reasons stays allowed.
# Empty: not checked. /start-project fills it in.
TEST_TOOL = r"^swift test\b"
# Path prefixes of everything the tests read. A full pass covers a later commit that changed
# nothing under them, so a docs-only commit or a merge of a tested branch pushes without another
# run (docs/howto.md, "Guards"). A test that reads a file elsewhere adds it here.
# scripts/gpu-tests.txt: what `scripts/test.sh --no-gpu` leaves out.
TEST_INPUTS = ["Sources/", "Tests/", "Package.swift", "Package.resolved", "scripts/test.sh",
               "scripts/gpu-tests.txt"]

# template:start guard
"""Block shell commands that break a rule a script can check exactly (CLAUDE.md, "Git" and
"Testing"). Claude Code runs it before every Bash command (.claude/settings.json, "hooks"):

    PreToolUse hook: reads {"tool_name": "Bash", "tool_input": {"command": ...}, "cwd": ...}
    on stdin; exit 2 with a message on stderr blocks the command, and Claude reads the message.

Blocked, each with a one-line reason and what to do instead:

1. A force-push: `git push -f`, `--force`, `--force-with-lease`, `--force-if-includes`, or a
   `+branch` refspec.
2. `git branch -D` (or `--delete --force`).
3. `--no-verify` on any git command, and `git commit -n`.
4. `scripts/test.sh` or `git merge` followed by `|`, `&&`, `;` or a new line: the exit code read
   is then another command's, so a failed test or merge looks like a pass.
5. A push to `main` unless `build/tests-passed` (written by a fully passing `scripts/test.sh`
   run on a clean checkout) holds the commit being pushed, or a commit in its history from which
   no file the tests read changed (TEST_INPUTS above; empty: no file at all).
6. The test tool run by hand, when TEST_TOOL above is set.

How it reads a command: split like the shell does (quoted text is one word, so
`git commit -m "no -D"` passes), into simple commands at `&&`, `||`, `|`, `;`, `&`, new lines and
parentheses; here-document bodies are dropped first; `bash -c "..."` and `eval "..."` are read
too; `cd DIR` is followed for the commands after it; `# comments` are dropped. It can't see
commands built from variables or run inside another script, git aliases, or a commit-message
text that is a lone `&&`.

    python3 scripts/guard.py --explain 'git push -f'   # debugging: print the verdict
"""
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

MARKER = "build/tests-passed"
OPERATORS = {"&&", "||", "|", "|&", ";", ";;", "&", "\n", "(", ")"}
CHAIN_AFTER = {"&&", "|", "|&", ";", "\n"}   # ops that run something after test.sh or a merge
WRAPPERS = {"env", "command", "exec", "nohup", "time", "nice", "sudo"}
SHELLS = {"sh", "bash", "zsh", "dash"}
TEST_TOOL = globals().get("TEST_TOOL", "")
TEST_INPUTS = globals().get("TEST_INPUTS", [])   # a project's guard from before the setting


def drop_heredoc_bodies(command):
    """Remove here-document bodies (text, not commands), keeping the line that opens each. A
    body is dropped only up to its closing line, and only if that line exists: a `<<WORD` that
    is really quoted text then costs nothing. `<<<` (a here-string) has no body."""
    out, lines, i = [], command.split("\n"), 0
    while i < len(lines):
        line = lines[i]
        out.append(line)
        i += 1
        for delim in re.findall(r"(?<!<)<<-?(?!<)\s*['\"]?([\w.-]+)['\"]?", line):
            end = next((j for j in range(i, len(lines)) if lines[j].strip() == delim), None)
            if end is not None:
                out.append(lines[end])   # the closing delimiter
                i = end + 1
    return "\n".join(out)


def drop_comments(command):
    """Remove `# ...` comments, keeping the new line that ends each (shlex's own comment
    handling swallows it, which would join the next line's command to this one)."""
    out, quote, i = [], None, 0
    while i < len(command):
        c = command[i]
        if quote:
            if c == "\\" and quote == '"' and i + 1 < len(command):
                out.append(command[i:i + 2])
                i += 2
                continue
            if c == quote:
                quote = None
        elif c == "\\" and i + 1 < len(command):
            out.append(command[i:i + 2])
            i += 2
            continue
        elif c in "'\"":
            quote = c
        elif c == "#" and (i == 0 or command[i - 1] in " \t\n;&|()"):
            while i < len(command) and command[i] != "\n":
                i += 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


def simple_commands(command):
    """[(words, operator after it)] for each simple command; None if it doesn't parse."""
    lexer = shlex.shlex(drop_comments(drop_heredoc_bodies(command)), posix=True,
                        punctuation_chars="();<>|&\n")
    lexer.whitespace = " \t\r"
    lexer.commenters = ""
    lexer.whitespace_split = True
    try:
        tokens = list(lexer)
    except ValueError:   # unbalanced quotes: the shell will refuse it anyway
        return None
    result, words = [], []
    for token in tokens + [None]:
        if token is None or token in OPERATORS:
            if words:
                result.append((words, token))
            words = []
        else:
            words.append(token)
    # An operator with no command after it (a trailing `;` or new line) runs nothing after.
    if result:
        result[-1] = (result[-1][0], None)
    return result


def strip_prefix(words):
    """Drop `VAR=value` assignments and wrappers like `env` or `time` before the command."""
    words = list(words)
    while words and (re.match(r"^[A-Za-z_]\w*=", words[0]) or words[0] in WRAPPERS):
        words.pop(0)
    return words


def run_git(cwd, *args):
    try:
        out = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True,
                             timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    return out.stdout.strip() if out.returncode == 0 else None


def split_git(words, cwd):
    """('subcommand', args, repo folder) for a git command line, after git's own options."""
    i = 1
    while i < len(words) and words[i].startswith("-"):
        if words[i] == "-C" and i + 1 < len(words):
            cwd = Path(cwd, os.path.expanduser(words[i + 1]))
            i += 2
        elif words[i] in ("-c", "--git-dir", "--work-tree", "--namespace") and i + 1 < len(words):
            i += 2
        else:
            i += 1
    if i >= len(words):
        return None, [], cwd
    return words[i], words[i + 1:], cwd


def short_flags(arg):
    """The letters of a combined short-option word (`-uf` -> "uf"), else ""."""
    return arg[1:] if re.match(r"^-[A-Za-z]+$", arg) else ""


def check_push(args, cwd):
    problems = []
    forced = [a for a in args if a in ("--force", "--force-if-includes")
              or a.startswith("--force-with-lease") or "f" in short_flags(a)
              or (a.startswith("+") and len(a) > 1)]
    if forced:
        problems.append(f"force-push ({forced[0]}) rewrites GitHub's history. Never force-push "
                        "(CLAUDE.md, \"Git\"): if the push is refused, stop and tell the owner.")
    # Which local commits go to main? Positional words: the remote, then refspecs.
    positional, skip = [], False
    for a in args:
        if skip:
            skip = False
        elif a in ("-o", "--push-option", "--repo", "--receive-pack", "--exec"):
            skip = True
        elif not a.startswith("-"):
            positional.append(a)
    sources = []
    current = run_git(cwd, "symbolic-ref", "--short", "-q", "HEAD")
    if "--all" in args or "--branches" in args or "--mirror" in args:
        sources.append("main")
    elif len(positional) <= 1 and "--tags" not in args:   # `git push [origin]`: this branch
        if current in ("main", None):   # None: unknown, so it may be main
            sources.append("main")
    for spec in positional[1:]:
        src, _, dst = spec.lstrip("+").partition(":")
        dst = dst or src
        if dst in ("HEAD", "@"):
            dst = current or ""
        if dst.removeprefix("refs/heads/") == "main" and src:
            sources.append(src)
    root = run_git(cwd, "rev-parse", "--show-toplevel")
    for src in sources:
        commit = run_git(cwd, "rev-parse", "--verify", "-q", f"{src}^{{commit}}")
        marker = Path(root or cwd, MARKER)
        passed = marker.read_text().strip() if marker.is_file() else ""
        why = untested_change(cwd, passed, commit) if commit else "it can't be read"
        if why:
            problems.append(
                f"push to main, but {MARKER} doesn't cover the commit being pushed "
                f"({(commit or src)[:12]}; last full pass: {passed[:12] or 'none'}; {why}). Run "
                "scripts/test.sh on main as a command of its own, read that it passed, then push.")
            break
    return problems


def untested_change(cwd, passed, commit):
    """Why the pass on `passed` doesn't cover `commit`, or "" when it does: the same commit, or
    one in its history from which no file the tests read changed."""
    if passed == commit:
        return ""
    if not passed:
        return "no pass recorded"
    if not re.fullmatch(r"[0-9a-f]{40}", passed):   # what test.sh writes; not `HEAD` or a flag
        return "the marker isn't a commit hash"
    if run_git(cwd, "merge-base", "--is-ancestor", passed, commit) is None:
        return "not in its history"
    # --no-renames: a move out of a test folder lists the old path too. -z: paths unquoted
    # (git quotes non-ASCII names, which would then never match a prefix).
    changed = run_git(cwd, "diff", "--name-only", "--no-renames", "-z", passed, commit)
    if changed is None:
        return "its changes can't be read"
    for path in filter(None, changed.split("\0")):
        if not TEST_INPUTS or any(path.startswith(p) for p in TEST_INPUTS):
            return f"{path} changed since"
    return ""


def check_command(command, cwd, depth=0):
    problems = []
    commands = simple_commands(command)
    if commands is None:
        return problems
    for raw, op_after in commands:
        words = strip_prefix(raw)
        if not words:
            continue
        name = os.path.basename(words[0])
        # Nested shells: `bash -c "..."`, `eval "..."`.
        if depth < 3 and name in SHELLS and "-c" in words[1:-1]:
            problems += check_command(words[words.index("-c") + 1], cwd, depth + 1)
            continue
        if depth < 3 and name == "eval":
            problems += check_command(" ".join(words[1:]), cwd, depth + 1)
            continue
        if name in SHELLS and len(words) > 1:   # `sh scripts/test.sh` is still test.sh
            words, name = words[1:], os.path.basename(words[1])
        if name == "cd":   # `cd`, `cd -` or `cd $X`: folder unknown, keep the last known one
            if len(words) > 1 and words[1] != "-" and "$" not in words[1]:
                cwd = Path(cwd, os.path.expanduser(words[1]))
            continue

        is_test_sh = words[0].endswith("scripts/test.sh") or (
            words[0] == "test.sh" and Path(cwd).name == "scripts")
        sub, args, repo = split_git(words, cwd) if name == "git" else (None, [], cwd)
        is_merge = sub == "merge" and not {"--abort", "--quit"} & set(args)
        if (is_test_sh or is_merge) and op_after in CHAIN_AFTER:
            what = "scripts/test.sh" if is_test_sh else "git merge"
            shown = "a new line" if op_after == "\n" else f"`{op_after}`"
            problems.append(
                f"{what} followed by {shown}: the exit code you read is then another command's, "
                f"so a failure looks like a pass. Run {what} as a command of its own and read its "
                "result first (test.sh already prints a short summary).")

        if TEST_TOOL and not is_test_sh and re.search(TEST_TOOL, " ".join(words)):
            problems.append("runs the test tool directly. Use scripts/test.sh (one group or one "
                            "test: see its header); it keeps the log and guards the traps.")

        if name != "git" or sub is None:
            continue
        if "--no-verify" in args or (sub == "commit" and any(
                "n" in short_flags(a) for a in commit_options(args))):
            problems.append("--no-verify skips the repository's checks. Fix what the check "
                            "finds instead; if it is wrong, tell the owner.")
        if sub == "branch":
            flags = "".join(short_flags(a) for a in args)
            deleting = "d" in flags or "D" in flags or "--delete" in args
            forcing = "D" in flags or "f" in flags or "--force" in args
            if deleting and forcing:
                problems.append("git branch -D deletes a branch even with work main lacks. Use "
                                "`git branch -d`; to drop unmerged work, tag it "
                                "(`git tag dropped/<branch> <branch>`), push the tag, and give "
                                "the owner the -D line to run (CLAUDE.md, \"Git\").")
        if sub == "push":
            problems += check_push(args, repo)
    return problems


def commit_options(args):
    """git commit's option words, leaving out the value after -m, -F, -C and the like."""
    takes_value = {"-m", "-F", "-C", "-c", "-t", "--message", "--file", "--author", "--date",
                   "--template", "--reuse-message", "--reedit-message", "--fixup", "--squash",
                   "--trailer", "--cleanup"}
    out, skip = [], False
    for a in args:
        if skip:
            skip = False
            continue
        out.append(a)
        skip = a in takes_value
    return out


def main():
    if sys.argv[1:2] == ["--explain"]:
        problems = check_command(" ".join(sys.argv[2:]), Path.cwd())
        print("\n".join(problems) or "allowed")
        return 0
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return 0
    if event.get("tool_name") != "Bash":
        return 0
    command = (event.get("tool_input") or {}).get("command") or ""
    problems = check_command(command, Path(event.get("cwd") or os.getcwd()))
    if not problems:
        return 0
    print("Blocked by scripts/guard.py:", file=sys.stderr)
    for p in problems:
        print(f"- {p}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:   # a bug here must not block every command: report it, don't block
        print(f"scripts/guard.py failed ({e!r}); command not checked.", file=sys.stderr)
        sys.exit(1)
# template:end guard
