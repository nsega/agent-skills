#!/usr/bin/env bash
set -euo pipefail
# Every skills/*/SKILL.md is one of two kinds (docs/skill-spec.md):
#   model-invoked (the default): the description sits in the model's context
#     every session, and Claude Code truncates description plus when_to_use
#     past 1,536 characters, so the two together stay within that.
#   user-invoked (disable-model-invocation: true): runs only as /name, and the
#     model never reads the description, so it is a short line for a person,
#     with no "Use when" trigger list.
# Both kinds need a name that matches the folder and a description. The suite
# first proves the checker on throwaway skill trees, then runs it on this repo.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/test_frontmatter.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1" >&2; }

# check ROOT: one "FAIL: <file>: <problem>" line per problem on stdout, exit 1
# if there is any. Stdlib only: Claude Code accepts frontmatter that strict
# YAML rejects (a plain value holding ": "), so PyYAML would be wrong here.
check() {
  python3 - "$1" <<'PY'
import glob, os, re, sys

LIMIT = 1536
# "Use when/whenever/for", optionally "Use this (skill) ...", and any "trigger" ("Trigger when", "Trigger on").
TRIGGER = re.compile(r"\buse (?:this (?:skill )?)?(?:when(?:ever)?|for)\b|\btrigger", re.I)
root = sys.argv[1]
problems = []

def frontmatter(text):
    lines = text.split("\n")
    if lines[0].strip() != "---":
        return None
    for i in range(1, len(lines)):
        if lines[i].strip() == "---":
            return lines[1:i]
    return None

def parse(lines):
    """Top-level `key: value` pairs. Block scalars (>, >-, |, |-) and indented
    continuation lines are joined: folded styles with spaces, literal with
    newlines. Lines starting with # at column 0 are comments."""
    fields, key, style, buf = {}, None, None, []
    def flush():
        if key is None:
            return
        val = ("\n" if style == "|" else " ").join(buf).strip()
        if style is None and len(val) >= 2 and val[0] == val[-1] and val[0] in "\"'":
            val = val[1:-1]
        fields[key] = val
    for line in lines:
        m = re.match(r"^([A-Za-z0-9_-]+):(?:\s+(.*))?$", line)
        if m:
            flush()
            key, rest = m.group(1), (m.group(2) or "").strip()
            style, buf = (rest[0], []) if rest[:1] in (">", "|") else (None, [rest] if rest else [])
        elif line.startswith("#"):
            continue
        elif key is not None and line.strip():
            buf.append(line.strip())
    flush()
    return fields

paths = sorted(glob.glob(os.path.join(root, "skills", "*", "SKILL.md")))
if not paths:
    print("FAIL: skills/*/SKILL.md: no skills found")
    sys.exit(1)

for path in paths:
    rel = os.path.relpath(path, root)
    folder = os.path.basename(os.path.dirname(path))
    def problem(msg):
        problems.append(f"FAIL: {rel}: {msg}")
    with open(path, encoding="utf-8") as fh:
        lines = frontmatter(fh.read())
    if lines is None:
        problem("no frontmatter (the file must open with a --- block)")
        continue
    f = parse(lines)
    name = f.get("name", "")
    if name != folder:
        problem(f'name is "{name}", but the folder is "{folder}"')
    desc = f.get("description", "")
    if not desc:
        problem("no description")
    flag = f.get("disable-model-invocation", "false")
    if flag not in ("true", "false"):
        problem(f'disable-model-invocation is "{flag}", it must be true or false')
    elif flag == "true":
        m = TRIGGER.search(desc)
        if m:
            problem(f'user-invoked, but the description has a trigger list ("{m.group(0)}"); '
                    "the model never reads it, so write one short line for a person")
    else:
        n = len(desc) + len(f.get("when_to_use", ""))
        if n > LIMIT:
            problem(f"description plus when_to_use is {n} characters, over the "
                    f"{LIMIT} Claude Code keeps for a model-invoked skill")

if problems:
    print("\n".join(problems))
    sys.exit(1)
PY
}

# mk ROOT NAME TEXT: writes TEXT as ROOT/skills/NAME/SKILL.md.
mk() { mkdir -p "$1/skills/$2"; printf '%s\n' "$3" > "$1/skills/$2/SKILL.md"; }
# xs N: N copies of "x".
xs() { printf '%*s' "$1" '' | tr ' ' x; }
# run ROOT: runs the checker, keeping its exit code in rc and its output in out.
run() { rc=0; out="$(check "$1")" || rc=$?; }
has() { grep -qF -- "$1" <<<"$out"; }
count() { grep -c '^FAIL:' <<<"$out" || true; }

# 1: empty input. A tree with no skills fails with one clear line.
mkdir -p "$TMP/empty/skills"
run "$TMP/empty"
[ "$rc" -eq 1 ] && has "no skills found" && [ "$(count)" -eq 1 ] && ok || bad "empty tree not caught: $out"

# 2: valid shapes pass: a model-invoked skill with a trigger list, a folded
# multi-line description, a plain value holding ": ", a quoted value, a
# user-invoked skill with a short line, and the template's commented flag.
G="$TMP/good"
mk "$G" model $'---\nname: model\ndescription: Does X. Use when the user asks for X.\n---\n# model'
mk "$G" folded $'---\nname: folded\ndescription: >-\n  Does Y across\n  two lines. Use this whenever Y.\n---'
mk "$G" colon $'---\nname: colon\ndescription: Logs friction ("log friction: X"). Use when asked.\n---'
mk "$G" quoted $'---\nname: quoted\ndescription: "Does Z."\n---'
mk "$G" user $'---\nname: user\ndisable-model-invocation: true\ndescription: Moves files after you approve the plan.\n---'
mk "$G" template $'---\nname: template\n# disable-model-invocation: true  # see docs\ndescription: Does W. Use when W.\n---'
run "$G"
[ "$rc" -eq 0 ] && [ -z "$out" ] && ok || bad "valid skills rejected: $out"

# 3: the error path. Each broken skill gets exactly one line naming its file.
B="$TMP/bad"
mk "$B" nofront $'# no frontmatter here'
mk "$B" unclosed $'---\nname: unclosed\ndescription: never closed'
mk "$B" wrongname $'---\nname: other\ndescription: Does X.\n---'
mk "$B" nodesc $'---\nname: nodesc\n---'
mk "$B" emptydesc $'---\nname: emptydesc\ndescription:\n---'
mk "$B" badflag $'---\nname: badflag\ndisable-model-invocation: yes\ndescription: Does X.\n---'
mk "$B" userlist $'---\nname: userlist\ndisable-model-invocation: true\ndescription: >-\n  Does X. Use when\n  the user asks for X.\n---'
mk "$B" usertrigger $'---\nname: usertrigger\ndisable-model-invocation: true\ndescription: Does X. Trigger on "do X".\n---'
# "use for" is a trigger list too; with only "use when" in TRIGGER this case passes, and the count below breaks.
mk "$B" userfor $'---\nname: userfor\ndisable-model-invocation: true\ndescription: Does X. Use for "do X" requests.\n---'
run "$B"
[ "$rc" -eq 1 ] && ok || bad "broken skills passed"
has "skills/nofront/SKILL.md: no frontmatter"           && ok || bad "missing frontmatter not caught: $out"
has "skills/unclosed/SKILL.md: no frontmatter"          && ok || bad "unclosed frontmatter not caught: $out"
has 'skills/wrongname/SKILL.md: name is "other", but the folder is "wrongname"' && ok || bad "wrong name not caught: $out"
has "skills/nodesc/SKILL.md: no description"            && ok || bad "missing description not caught: $out"
has "skills/emptydesc/SKILL.md: no description"         && ok || bad "empty description not caught: $out"
has 'skills/badflag/SKILL.md: disable-model-invocation is "yes"' && ok || bad "bad flag value not caught: $out"
has 'skills/userlist/SKILL.md: user-invoked, but the description has a trigger list ("Use when")' && ok || bad "user-invoked Use when not caught: $out"
has 'skills/usertrigger/SKILL.md: user-invoked, but the description has a trigger list ("Trigger")' && ok || bad "user-invoked Trigger not caught: $out"
has 'skills/userfor/SKILL.md: user-invoked, but the description has a trigger list ("Use for")' && ok || bad "user-invoked Use for not caught: $out"
[ "$(count)" -eq 9 ] && ok || bad "expected 9 failure lines, got $(count): $out"

# 4: the limit. 1,536 characters pass and 1,537 fail, when_to_use counts
# toward it, and a user-invoked skill is not held to it.
L="$TMP/limit"
mk "$L" at "---"$'\n'"name: at"$'\n'"description: $(xs 1536)"$'\n'"---"
mk "$L" over "---"$'\n'"name: over"$'\n'"description: $(xs 1537)"$'\n'"---"
mk "$L" split "---"$'\n'"name: split"$'\n'"description: $(xs 1000)"$'\n'"when_to_use: $(xs 537)"$'\n'"---"
mk "$L" user "---"$'\n'"name: user"$'\n'"disable-model-invocation: true"$'\n'"description: $(xs 2000)"$'\n'"---"
run "$L"
has "skills/over/SKILL.md: description plus when_to_use is 1537 characters"  && ok || bad "1,537 characters not caught: $out"
has "skills/split/SKILL.md: description plus when_to_use is 1537 characters" && ok || bad "when_to_use not counted: $out"
[ "$rc" -eq 1 ] && [ "$(count)" -eq 2 ] && ok || bad "only over and split should fail: $out"

# 5: this repo's skills. Each problem prints as its own FAIL line.
run "$ROOT"
if [ "$rc" -eq 0 ]; then
  ok
else
  echo "$out" >&2
  fail=$((fail + $(count)))
fi

echo "frontmatter: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
