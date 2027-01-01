#!/usr/bin/env python3
"""Static compatibility check for Qt 6.8 / Plasma 6.3 QML files.

Checks all *.qml files in the Qt widget packages, shared layer, Windows host,
and QML test stands for patterns that pass on newer Qt (e.g. 6.11) or CachyOS
but fail on Debian 13 / Plasma 6.3.6 (Qt 6.8):

  1. Unquoted strict-mode JS reserved words used as labels/keys (`public:`, ...).
  2. Unquoted JS reserved words used as object-literal keys (`{ interface: ... }`).
  3. Unquoted JS reserved words after a dot (`h.public`, `d.default`).
  4. Plasma 6.3-incompatible or optional split-package top-level imports
     (`org.kde.ki18n`, `org.kde.kirigamiaddons`, `org.kde.i18n.localeData` —
     probe `localeData` lazily with `Qt.createQmlObject` instead).

    python3 tests/qml_compat.py
"""
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parent.parent

SCAN_DIRS = (
    "calendar",
    "monitor",
    "player",
    "printer",
    "spectrum",
    "weather",
    "shared",
    "win/host",
    "tests",
)

STRICT_RESERVED = (
    "implements",
    "interface",
    "let",
    "package",
    "private",
    "protected",
    "public",
    "static",
    "yield",
)

JS_RESERVED = STRICT_RESERVED + (
    "await",
    "break",
    "case",
    "catch",
    "class",
    "const",
    "continue",
    "debugger",
    "default",
    "delete",
    "do",
    "else",
    "enum",
    "export",
    "extends",
    "false",
    "finally",
    "for",
    "function",
    "if",
    "import",
    "in",
    "instanceof",
    "new",
    "null",
    "return",
    "super",
    "switch",
    "this",
    "throw",
    "true",
    "try",
    "typeof",
    "var",
    "void",
    "while",
    "with",
)

REGEX_PREFIX_KEYWORDS = frozenset(
    (
        "return",
        "throw",
        "case",
        "in",
        "of",
        "typeof",
        "void",
        "delete",
        "new",
        "yield",
        "await",
        "else",
        "do",
    )
)

REGEX_PREFIX_CHARS = frozenset("=(,[!&|?:;{}~+-*%^<>")

STRICT_KEY_RE = re.compile(r"\b(" + "|".join(STRICT_RESERVED) + r")\s*:(?!:)")
OBJ_KEY_RE = re.compile(r"[\{,]\s*\b(" + "|".join(JS_RESERVED) + r")\s*:(?!:)")
DOT_KEY_RE = re.compile(r"(?<!\.)\.(?!\.)\s*\b(" + "|".join(JS_RESERVED) + r")\b")
BAD_IMPORT_RE = re.compile(
    r"^\s*import\s+(org\.kde\.ki18n|org\.kde\.kirigamiaddons|org\.kde\.i18n\.localeData)\b"
)


def strip_comments_and_strings(src: str) -> str:
    """Strip comments, quoted strings, and regex literals while preserving newlines."""
    out = []
    i = 0
    n = len(src)
    can_start_regex = True

    while i < n:
        ch = src[i]
        nxt = src[i + 1] if i + 1 < n else ""

        if ch == "\n":
            out.append("\n")
            i += 1
            continue

        if ch.isspace():
            out.append(ch)
            i += 1
            continue

        # Line comment: // ...
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and src[i] != "\n":
                out.append(" ")
                i += 1
            continue

        # Block comment: /* ... */
        if ch == "/" and nxt == "*":
            out.append("  ")
            i += 2
            while i < n:
                if src[i] == "*" and i + 1 < n and src[i + 1] == "/":
                    out.append("  ")
                    i += 2
                    break
                out.append("\n" if src[i] == "\n" else " ")
                i += 1
            continue

        # Quoted string literal: "..." or '...'
        if ch in ('"', "'"):
            quote = ch
            out.append(" ")
            i += 1
            while i < n:
                c = src[i]
                if c == "\\":
                    out.append(" ")
                    i += 1
                    if i < n:
                        out.append("\n" if src[i] == "\n" else " ")
                        i += 1
                    continue
                if c == quote:
                    out.append(" ")
                    i += 1
                    break
                out.append("\n" if c == "\n" else " ")
                i += 1
            can_start_regex = False
            continue

        # Regex literal heuristic: /.../ when following an operator/delimiter/keyword.
        if ch == "/" and can_start_regex:
            out.append(" ")
            i += 1
            in_class = False
            while i < n and src[i] != "\n":
                c = src[i]
                if c == "\\":
                    out.append(" ")
                    i += 1
                    if i < n:
                        out.append("\n" if src[i] == "\n" else " ")
                        i += 1
                    continue
                if c == "[" and not in_class:
                    in_class = True
                    out.append(" ")
                    i += 1
                    continue
                if c == "]" and in_class:
                    in_class = False
                    out.append(" ")
                    i += 1
                    continue
                if c == "/" and not in_class:
                    out.append(" ")
                    i += 1
                    break
                out.append(" ")
                i += 1
            can_start_regex = False
            continue

        # Identifiers / keywords
        if ch.isalpha() or ch == "_" or ch == "$":
            start = i
            while i < n and (src[i].isalnum() or src[i] == "_" or src[i] == "$"):
                i += 1
            word = src[start:i]
            out.append(word)
            can_start_regex = word in REGEX_PREFIX_KEYWORDS
            continue

        # Numbers
        if ch.isdigit():
            start = i
            while i < n and (src[i].isalnum() or src[i] == "."):
                i += 1
            out.append(src[start:i])
            can_start_regex = False
            continue

        out.append(ch)
        if ch in REGEX_PREFIX_CHARS:
            can_start_regex = True
        elif ch in (")", "]"):
            can_start_regex = False
        i += 1

    return "".join(out)


def check_source(path_label: str, src: str) -> list[str]:
    """Return compatibility violation strings for a single QML source."""
    stripped = strip_comments_and_strings(src)
    violations = []

    for lineno, line in enumerate(stripped.splitlines(), 1):
        m_imp = BAD_IMPORT_RE.match(line)
        if m_imp:
            violations.append(
                f"{path_label}:{lineno}: incompatible Plasma 6.3 import '{m_imp.group(1)}'"
            )

        reported_keys = set()
        for m in STRICT_KEY_RE.finditer(line):
            kw = m.group(1)
            reported_keys.add(m.start(1))
            violations.append(
                f"{path_label}:{lineno}: unquoted strict-mode reserved key '{kw}:'"
            )

        for m in OBJ_KEY_RE.finditer(line):
            kw = m.group(1)
            pos = m.start(1)
            if pos in reported_keys:
                continue
            if kw == "default":
                if re.match(r"^\s*default\s*:", line):
                    continue
                if re.search(r"\bswitch\s*\(", line[:pos]):
                    continue
            violations.append(
                f"{path_label}:{lineno}: unquoted JS reserved object key '{kw}:'"
            )

        if not line.lstrip().startswith("import "):
            for m in DOT_KEY_RE.finditer(line):
                kw = m.group(1)
                violations.append(
                    f"{path_label}:{lineno}: unquoted JS reserved property access '.{kw}'"
                )

    return violations


def run_self_tests() -> int:
    passed = 0

    def ok(cond: bool, what: str) -> None:
        nonlocal passed
        if not cond:
            print("  ✗ self-test failed: " + what)
            sys.exit(1)
        passed += 1

    # Must catch
    ok(bool(check_source("t.qml", "x = { title: t, public: pub }")), "catches unquoted public:")
    ok(bool(check_source("t.qml", 'x = { interface: "" }')), "catches unquoted interface:")
    ok(bool(check_source("t.qml", "const v = h.public")), "catches .public access")
    ok(bool(check_source("t.qml", "const v = d.default")), "catches .default access")
    ok(bool(check_source("t.qml", "import org.kde.ki18n")), "catches org.kde.ki18n import")
    ok(
        bool(check_source("t.qml", "import org.kde.kirigamiaddons.formcard")),
        "catches org.kde.kirigamiaddons.formcard import",
    )
    ok(
        bool(check_source("t.qml", "import org.kde.i18n.localeData as LocaleData")),
        "catches top-level org.kde.i18n.localeData import",
    )

    # Must allow
    ok(
        not check_source("t.qml", "const q = 'import org.kde.i18n.localeData as LD'"),
        "allows lazy org.kde.i18n.localeData string probe",
    )
    ok(not check_source("t.qml", 'x = { title: t, "public": pub }'), "allows quoted \"public\":")
    ok(not check_source("t.qml", 'x = { "interface": "" }'), "allows quoted \"interface\":")
    ok(not check_source("t.qml", 'const v = h["public"]'), "allows bracket [\"public\"]")
    ok(not check_source("t.qml", 'const v = d["default"]'), "allows bracket [\"default\"]")
    ok(
        not check_source("t.qml", "import org.kde.plasma.private.mpris as Mpris"),
        "allows private module import",
    )
    ok(
        not check_source("t.qml", "default property alias content: inner.data"),
        "allows default property alias",
    )
    ok(
        not check_source("t.qml", "switch (x) { default: break }"),
        "allows single-line switch default:",
    )
    ok(not check_source("t.qml", "// public: comment"), "ignores line comment")
    ok(not check_source("t.qml", 'const s = "public: string"'), "ignores string literal")
    ok(not check_source("t.qml", 'const re = /"public":/'), "ignores regex literal")

    return passed


def iter_qml_files() -> list[Path]:
    files = []
    for rel in SCAN_DIRS:
        base = ROOT / rel
        if base.is_dir():
            files.extend(sorted(base.rglob("*.qml")))
    return files


def main() -> int:
    self_passed = run_self_tests()
    qml_files = iter_qml_files()
    violations = []
    for path in qml_files:
        rel = path.relative_to(ROOT).as_posix()
        src = path.read_text(encoding="utf-8", errors="replace")
        violations.extend(check_source(rel, src))

    if violations:
        print(f"✗ QML compatibility check found {len(violations)} issue(s):")
        for v in violations:
            print("  " + v)
        return 1

    print(f"  ✓ {self_passed} self-tests, {len(qml_files)} QML files checked")
    return 0


if __name__ == "__main__":
    sys.exit(main())
