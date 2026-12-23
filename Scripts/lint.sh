#!/bin/bash

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

FAILED=0

echo "[*] Checking Swift formatting (swift format lint)..."
if ! swift format lint --strict --configuration .swift-format --recursive Sources Tests; then
    echo "[!] swift format lint failed"
    FAILED=1
fi

echo "[*] Running repository lint invariants..."
if ! python3 - "$REPO_ROOT" <<'PYEOF'
from __future__ import annotations
import re
import sys
from dataclasses import dataclass
from pathlib import Path

repo_root = Path(sys.argv[1])
sources_dir = repo_root / "Sources" / "ColorfulX"
errors: list[str] = []


def fail(msg: str) -> None:
    errors.append(msg)


@dataclass
class Token:
    kind: str  # IDENT, ATTR, DIRECTIVE, NUMBER, STRING, OP, NEWLINE
    text: str
    line: int
    col: int
    leading_ws: bool


MULTI_OPS = (
    "!==", "===", "...", "..<", "<<=", ">>=",
    "!=", "==", "<=", ">=", "&&", "||", "??", "->",
    "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<", ">>",
)

NUM_RE = re.compile(
    r"0[xX][0-9A-Fa-f_]+(?:\.[0-9A-Fa-f_]+)?(?:[pP][+-]?[0-9_]+)?"
    r"|0[bB][01_]+"
    r"|0[oO][0-7_]+"
    r"|[0-9][0-9_]*(?:\.[0-9][0-9_]*)?(?:[eE][+-]?[0-9_]+)?"
)
IDENT_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
DOLLAR_IDENT_RE = re.compile(r"\$[A-Za-z0-9_]+")


def tokenize_swift(src: str) -> list[Token]:
    tokens: list[Token] = []
    i = 0
    n = len(src)
    line = 1
    col = 1
    leading_ws = True
    # Each entry: [hashes, multiline, paren_depth]
    interp_stack: list[list] = []

    def advance(count: int = 1) -> None:
        nonlocal i, line, col
        for _ in range(count):
            if i >= n:
                return
            if src[i] == "\n":
                line += 1
                col = 1
            else:
                col += 1
            i += 1

    def scan_string(hashes: int, multiline: bool) -> None:
        nonlocal leading_ws
        hash_str = "#" * hashes
        close_delim = ('"""' if multiline else '"') + hash_str
        esc_prefix = "\\" + hash_str
        while i < n:
            if src.startswith(esc_prefix, i):
                after_esc = i + len(esc_prefix)
                if after_esc < n and src[after_esc] == "(":
                    start_line, start_col = line, col
                    advance(len(esc_prefix) + 1)
                    interp_stack.append([hashes, multiline, 1])
                    tokens.append(Token("OP", "(", start_line, start_col, False))
                    leading_ws = False
                    return
                advance(len(esc_prefix) + (1 if after_esc < n else 0))
                continue
            if src.startswith(close_delim, i):
                advance(len(close_delim))
                leading_ws = False
                return
            advance(1)

    while i < n:
        ch = src[i]

        # Horizontal whitespace
        if ch in (" ", "\t", "\r"):
            advance(1)
            leading_ws = True
            continue

        # Newline
        if ch == "\n":
            tokens.append(Token("NEWLINE", "\n", line, col, leading_ws))
            advance(1)
            leading_ws = True
            continue

        # Line comment
        if src.startswith("//", i):
            while i < n and src[i] != "\n":
                advance(1)
            leading_ws = True
            continue

        # Nested block comment
        if src.startswith("/*", i):
            depth = 1
            advance(2)
            while i < n and depth > 0:
                if src.startswith("/*", i):
                    depth += 1
                    advance(2)
                elif src.startswith("*/", i):
                    depth -= 1
                    advance(2)
                else:
                    advance(1)
            leading_ws = True
            continue

        # Raw or regular string literal
        if ch == '"' or (ch == "#"):
            j = i
            while j < n and src[j] == "#":
                j += 1
            if j < n and src[j] == '"':
                hashes = j - i
                start_line, start_col = line, col
                multiline = src.startswith('"""', j)
                advance(hashes + (3 if multiline else 1))
                tokens.append(
                    Token("STRING", '"""' if multiline else '"', start_line, start_col, leading_ws)
                )
                leading_ws = False
                scan_string(hashes, multiline)
                continue

        # Compiler / playground directive (#if, #colorLiteral, etc.)
        if ch == "#" and i + 1 < n and (src[i + 1].isalpha() or src[i + 1] == "_"):
            m = IDENT_RE.match(src, i + 1)
            if m:
                start_line, start_col = line, col
                text = "#" + m.group(0)
                advance(len(text))
                tokens.append(Token("DIRECTIVE", text, start_line, start_col, leading_ws))
                leading_ws = False
                continue

        # Attribute (@Published, @MainActor, @inline, etc.)
        if ch == "@" and i + 1 < n and (src[i + 1].isalpha() or src[i + 1] == "_"):
            m = IDENT_RE.match(src, i + 1)
            if m:
                start_line, start_col = line, col
                text = "@" + m.group(0)
                advance(len(text))
                tokens.append(Token("ATTR", text, start_line, start_col, leading_ws))
                leading_ws = False
                continue

        # Backticked identifier
        if ch == "`":
            end = src.find("`", i + 1)
            if end != -1 and "\n" not in src[i + 1 : end]:
                start_line, start_col = line, col
                text = src[i + 1 : end]
                advance(end - i + 1)
                tokens.append(Token("IDENT", text, start_line, start_col, leading_ws))
                leading_ws = False
                continue

        # Dollar identifier ($0, $speed, etc.)
        if ch == "$":
            m = DOLLAR_IDENT_RE.match(src, i)
            if m:
                start_line, start_col = line, col
                text = m.group(0)
                advance(len(text))
                tokens.append(Token("IDENT", text, start_line, start_col, leading_ws))
                leading_ws = False
                continue

        # Identifier / keyword
        if ch.isalpha() or ch == "_":
            m = IDENT_RE.match(src, i)
            if m:
                start_line, start_col = line, col
                text = m.group(0)
                advance(len(text))
                tokens.append(Token("IDENT", text, start_line, start_col, leading_ws))
                leading_ws = False
                continue

        # Numeric literal
        if ch.isdigit():
            m = NUM_RE.match(src, i)
            if m:
                start_line, start_col = line, col
                text = m.group(0)
                advance(len(text))
                tokens.append(Token("NUMBER", text, start_line, start_col, leading_ws))
                leading_ws = False
                continue

        # Multi-character operators
        matched_op = None
        for op in MULTI_OPS:
            if src.startswith(op, i):
                matched_op = op
                break
        if matched_op is not None:
            start_line, start_col = line, col
            advance(len(matched_op))
            tokens.append(Token("OP", matched_op, start_line, start_col, leading_ws))
            leading_ws = False
            continue

        # Single-character punctuation/operator
        start_line, start_col = line, col
        advance(1)
        tokens.append(Token("OP", ch, start_line, start_col, leading_ws))
        leading_ws = False
        if interp_stack:
            if ch == "(":
                interp_stack[-1][2] += 1
            elif ch == ")":
                interp_stack[-1][2] -= 1
                if interp_stack[-1][2] == 0:
                    hashes, multiline, _ = interp_stack.pop()
                    scan_string(hashes, multiline)

    return tokens


# 1. File naming in Sources/ColorfulX/*.swift
FILENAME_RE = re.compile(r"^[A-Z][A-Za-z0-9]*(\+[A-Za-z0-9]+)?\.swift$")
swift_files = sorted(sources_dir.rglob("*.swift"))
if not swift_files:
    fail("No Swift source files found under Sources/ColorfulX")

for path in swift_files:
    if not FILENAME_RE.match(path.name):
        rel = path.relative_to(repo_root)
        fail(f"{rel}: filename must match ^[A-Z][A-Za-z0-9]*(\\+[A-Za-z0-9]+)?\\.swift$")


# 2 & 3. Identifier naming & forbidden patterns in Sources/ColorfulX/
ALLOWED_NON_CAMEL_DECLS = {"COLOR_SLOT"}
PASCAL_RE = re.compile(r"^[A-Z][A-Za-z0-9]*$")
CAMEL_RE = re.compile(r"^[a-z][A-Za-z0-9]*$")

PREFIX_KEYWORDS = {
    "return", "throw", "if", "guard", "while", "where", "case", "in", "is",
    "else", "do", "repeat", "switch", "for", "let", "var", "await",
    "inout", "borrowing", "consuming", "some", "any", "async", "throws",
    "rethrows", "mutating", "nonmutating",
}
CLASS_MODIFIER_FOLLOWERS = {
    "func", "var", "let", "subscript", "override", "open", "public",
    "internal", "fileprivate", "private", "final", "nonisolated", "dynamic",
}
TYPE_DECL_KEYWORDS = {"class", "struct", "enum", "protocol", "actor", "typealias"}


def check_decl_name(rel: Path, tok: Token, *, is_type: bool) -> None:
    name = tok.text
    if name == "_" or name in ALLOWED_NON_CAMEL_DECLS:
        return
    if is_type:
        if not PASCAL_RE.match(name):
            fail(f"{rel}:{tok.line}:{tok.col}: type identifier '{name}' must be PascalCase")
    else:
        if not CAMEL_RE.match(name):
            fail(
                f"{rel}:{tok.line}:{tok.col}: identifier '{name}' must be lowerCamelCase "
                f"(only 'COLOR_SLOT' is exempted)"
            )


def next_non_nl(tokens: list[Token], idx: int) -> int:
    while idx < len(tokens) and tokens[idx].kind == "NEWLINE":
        idx += 1
    return idx


def prev_non_nl(tokens: list[Token], idx: int) -> Token | None:
    idx -= 1
    while idx >= 0 and tokens[idx].kind == "NEWLINE":
        idx -= 1
    return tokens[idx] if idx >= 0 else None


def check_param_list(rel: Path, tokens: list[Token], open_paren_idx: int) -> None:
    depth = 0
    param_tokens: list[Token] = []
    seen_colon = False
    i = open_paren_idx + 1
    while i < len(tokens):
        tok = tokens[i]
        if tok.kind == "OP":
            if tok.text in ("(", "[", "{"):
                depth += 1
            elif tok.text in (")", "]", "}"):
                if depth == 0 and tok.text == ")":
                    break
                depth -= 1
            elif depth == 0 and tok.text == ",":
                param_tokens.clear()
                seen_colon = False
                i += 1
                continue
            elif depth == 0 and tok.text == ":":
                for ptok in param_tokens:
                    check_decl_name(rel, ptok, is_type=False)
                param_tokens.clear()
                seen_colon = True
                i += 1
                continue
        elif depth == 0 and not seen_colon and tok.kind == "IDENT":
            param_tokens.append(tok)
        i += 1


def check_tuple_binding(rel: Path, tokens: list[Token], open_paren_idx: int) -> int:
    depth = 1
    i = open_paren_idx + 1
    skip_type = False
    while i < len(tokens) and depth > 0:
        tok = tokens[i]
        if tok.kind == "OP":
            if tok.text == "(":
                depth += 1
            elif tok.text == ")":
                depth -= 1
                if depth == 0:
                    return i
            elif tok.text == ":":
                skip_type = True
            elif tok.text == ",":
                skip_type = False
        elif tok.kind == "IDENT" and not skip_type and tok.text not in ("let", "var", "_"):
            check_decl_name(rel, tok, is_type=False)
        i += 1
    return i


for path in swift_files:
    rel = path.relative_to(repo_root)
    src = path.read_text(encoding="utf-8")
    tokens = tokenize_swift(src)

    # Forbidden patterns
    for idx, tok in enumerate(tokens):
        if tok.kind == "IDENT" and tok.text == "ObservableObject":
            fail(f"{rel}:{tok.line}:{tok.col}: forbidden 'ObservableObject'")
        elif tok.kind == "ATTR" and tok.text == "@Published":
            fail(f"{rel}:{tok.line}:{tok.col}: forbidden '@Published'")
        elif tok.kind == "DIRECTIVE" and tok.text == "#colorLiteral":
            fail(f"{rel}:{tok.line}:{tok.col}: forbidden '#colorLiteral(' playground literal")
        elif tok.kind == "IDENT" and tok.text == "unowned":
            fail(f"{rel}:{tok.line}:{tok.col}: forbidden 'unowned' reference; use 'weak'")
        elif tok.kind == "OP" and tok.text == "!":
            prev = tokens[idx - 1] if idx > 0 else None
            if prev is not None and prev.kind != "NEWLINE" and not tok.leading_ws:
                if prev.kind == "IDENT" and prev.text == "try":
                    fail(f"{rel}:{tok.line}:{tok.col}: forbidden 'try!'")
                elif prev.kind == "IDENT" and prev.text == "as":
                    fail(f"{rel}:{tok.line}:{tok.col}: forbidden 'as!'")
                elif (
                    (prev.kind == "IDENT" and prev.text not in PREFIX_KEYWORDS)
                    or prev.kind in ("NUMBER", "STRING")
                    or (prev.kind == "OP" and prev.text in (")", "]", "}", ">"))
                ):
                    fail(f"{rel}:{tok.line}:{tok.col}: forbidden force-unwrap or IUO '!'")

    # Identifier naming on Swift declarations
    cond_stack = [False]
    i = 0
    while i < len(tokens):
        tok = tokens[i]
        prev = prev_non_nl(tokens, i)
        prev_is_dot = prev is not None and prev.kind == "OP" and prev.text == "."

        if tok.kind == "OP":
            if tok.text == "{":
                cond_stack[-1] = False
                cond_stack.append(False)
            elif tok.text == "}":
                if len(cond_stack) > 1:
                    cond_stack.pop()
            elif tok.text == ";":
                cond_stack[-1] = False
            i += 1
            continue

        if tok.kind != "IDENT" or prev_is_dot:
            i += 1
            continue

        word = tok.text

        if word in ("if", "guard", "while"):
            cond_stack[-1] = True
            i += 1
            continue
        if word == "else":
            cond_stack[-1] = False
            i += 1
            continue

        if word in TYPE_DECL_KEYWORDS:
            j = next_non_nl(tokens, i + 1)
            if j < len(tokens):
                nxt = tokens[j]
                if word == "class" and (
                    nxt.kind == "ATTR"
                    or (nxt.kind == "IDENT" and nxt.text in CLASS_MODIFIER_FOLLOWERS)
                ):
                    i += 1
                    continue
                if nxt.kind == "IDENT" and nxt.text not in ("indirect",):
                    check_decl_name(rel, nxt, is_type=True)
            i += 1
            continue

        if word == "func":
            j = next_non_nl(tokens, i + 1)
            if j < len(tokens) and tokens[j].kind == "IDENT":
                check_decl_name(rel, tokens[j], is_type=False)
                k = next_non_nl(tokens, j + 1)
                # Skip optional generic parameter list <...>
                if k < len(tokens) and tokens[k].kind == "OP" and tokens[k].text == "<":
                    ang = 1
                    k += 1
                    while k < len(tokens) and ang > 0:
                        if tokens[k].kind == "OP" and tokens[k].text == "<":
                            ang += 1
                        elif tokens[k].kind == "OP" and tokens[k].text == ">":
                            ang -= 1
                        k += 1
                    k = next_non_nl(tokens, k)
                if k < len(tokens) and tokens[k].kind == "OP" and tokens[k].text == "(":
                    check_param_list(rel, tokens, k)
            i += 1
            continue

        if word == "init":
            j = next_non_nl(tokens, i + 1)
            if j < len(tokens) and tokens[j].kind == "OP" and tokens[j].text in ("?", "!"):
                j = next_non_nl(tokens, j + 1)
            if j < len(tokens) and tokens[j].kind == "OP" and tokens[j].text == "(":
                check_param_list(rel, tokens, j)
            i += 1
            continue

        if word in ("let", "var"):
            in_cond = cond_stack[-1] or (
                prev is not None and prev.kind == "IDENT" and prev.text == "case"
            )
            j = next_non_nl(tokens, i + 1)
            if j < len(tokens):
                if tokens[j].kind == "OP" and tokens[j].text == "(":
                    j = check_tuple_binding(rel, tokens, j)
                elif tokens[j].kind == "IDENT":
                    check_decl_name(rel, tokens[j], is_type=False)
                if not in_cond:
                    # Handle comma-separated multi-variable declarations:
                    # `var bias, power, noise: Double` or `let a = 1, b = 2`
                    depth = 0
                    seen_type_or_init = False
                    k = j + 1
                    while k < len(tokens):
                        tk = tokens[k]
                        if depth == 0 and (
                            tk.kind == "NEWLINE"
                            or (tk.kind == "OP" and tk.text in (";", "{", "}"))
                        ):
                            break
                        if tk.kind == "OP":
                            if tk.text in ("(", "[", "{"):
                                depth += 1
                            elif tk.text in (")", "]", "}"):
                                depth = max(0, depth - 1)
                            elif depth == 0 and tk.text in (":", "="):
                                seen_type_or_init = True
                            elif depth == 0 and tk.text == ",":
                                nxt_idx = next_non_nl(tokens, k + 1)
                                if nxt_idx < len(tokens) and tokens[nxt_idx].kind == "IDENT":
                                    after_idx = next_non_nl(tokens, nxt_idx + 1)
                                    after_tok = tokens[after_idx] if after_idx < len(tokens) else None
                                    if not seen_type_or_init or (
                                        after_tok is not None
                                        and after_tok.kind == "OP"
                                        and after_tok.text in ("=", ":")
                                    ):
                                        check_decl_name(rel, tokens[nxt_idx], is_type=False)
                                        seen_type_or_init = False
                        k += 1
            i += 1
            continue

        if word == "for":
            j = next_non_nl(tokens, i + 1)
            while j < len(tokens) and tokens[j].kind == "IDENT" and tokens[j].text in ("try", "await"):
                j = next_non_nl(tokens, j + 1)
            if j < len(tokens) and tokens[j].kind == "IDENT" and tokens[j].text == "case":
                i += 1
                continue
            if j < len(tokens):
                if tokens[j].kind == "OP" and tokens[j].text == "(":
                    check_tuple_binding(rel, tokens, j)
                elif tokens[j].kind == "IDENT":
                    check_decl_name(rel, tokens[j], is_type=False)
            i += 1
            continue

        if word == "case":
            # Distinguish enum case declarations from switch cases (`case ...:`)
            j = i + 1
            depth = 0
            has_colon = False
            while j < len(tokens):
                tj = tokens[j]
                if depth == 0 and (
                    tj.kind == "NEWLINE" or (tj.kind == "OP" and tj.text in (";", "}"))
                ):
                    break
                if tj.kind == "OP":
                    if tj.text in ("(", "[", "{"):
                        depth += 1
                    elif tj.text in (")", "]", "}"):
                        depth = max(0, depth - 1)
                    elif depth == 0 and tj.text == ":":
                        has_colon = True
                        break
                j += 1
            if not has_colon:
                k = i + 1
                depth = 0
                expect_case_ident = True
                while k < j:
                    tk = tokens[k]
                    if tk.kind == "OP":
                        if tk.text in ("(", "[", "{"):
                            depth += 1
                            expect_case_ident = False
                        elif tk.text in (")", "]", "}"):
                            depth = max(0, depth - 1)
                        elif depth == 0 and tk.text == ",":
                            expect_case_ident = True
                        elif depth == 0:
                            expect_case_ident = False
                    elif depth == 0 and expect_case_ident and tk.kind == "IDENT":
                        if tk.text not in ("let", "var", "indirect"):
                            check_decl_name(rel, tk, is_type=False)
                        expect_case_ident = False
                    k += 1
            i += 1
            continue

        i += 1


# 4. Package.swift enforces .swiftLanguageMode(.v6) on every target
package_path = repo_root / "Package.swift"
if not package_path.exists():
    fail("Package.swift is missing")
else:
    pkg_tokens = [
        t for t in tokenize_swift(package_path.read_text(encoding="utf-8")) if t.kind != "NEWLINE"
    ]
    target_kinds = {"target", "executableTarget", "testTarget", "macro"}
    found_targets = 0
    for idx in range(len(pkg_tokens) - 2):
        if (
            pkg_tokens[idx].kind == "OP"
            and pkg_tokens[idx].text == "."
            and pkg_tokens[idx + 1].kind == "IDENT"
            and pkg_tokens[idx + 1].text in target_kinds
            and pkg_tokens[idx + 2].kind == "OP"
            and pkg_tokens[idx + 2].text == "("
        ):
            found_targets += 1
            depth = 1
            k = idx + 3
            body: list[Token] = []
            while k < len(pkg_tokens) and depth > 0:
                if pkg_tokens[k].kind == "OP" and pkg_tokens[k].text == "(":
                    depth += 1
                elif pkg_tokens[k].kind == "OP" and pkg_tokens[k].text == ")":
                    depth -= 1
                    if depth == 0:
                        break
                body.append(pkg_tokens[k])
                k += 1

            target_line = pkg_tokens[idx + 1].line
            target_label = f".{pkg_tokens[idx + 1].text} at line {target_line}"
            has_v6 = False
            for b in range(len(body) - 5):
                if (
                    body[b].kind == "OP" and body[b].text == "."
                    and body[b + 1].kind == "IDENT" and body[b + 1].text == "swiftLanguageMode"
                    and body[b + 2].kind == "OP" and body[b + 2].text == "("
                    and body[b + 3].kind == "OP" and body[b + 3].text == "."
                    and body[b + 4].kind == "IDENT" and body[b + 4].text == "v6"
                    and body[b + 5].kind == "OP" and body[b + 5].text == ")"
                ):
                    has_v6 = True
                    break
            if not has_v6:
                fail(f"Package.swift:{target_line}: {target_label} must enforce .swiftLanguageMode(.v6)")
    if found_targets == 0:
        fail("Package.swift: no Swift targets found to verify .swiftLanguageMode(.v6)")


# 5. Metal shader #define COLOR_SOLT <N> matches static let COLOR_SLOT = <N>
metal_program_path = sources_dir / "MetalProgram.metal"
if not metal_program_path.exists():
    fail("Sources/ColorfulX/MetalProgram.metal is missing")
else:
    metal_src = metal_program_path.read_text(encoding="utf-8")
    metal_matches = re.findall(r"#define\s+COLOR_SOLT\s+(\d+)", metal_src)
    swift_matches: list[tuple[Path, int, str]] = []
    for path in swift_files:
        tokens = [t for t in tokenize_swift(path.read_text(encoding="utf-8")) if t.kind != "NEWLINE"]
        for idx in range(len(tokens) - 3):
            if (
                tokens[idx].kind == "IDENT" and tokens[idx].text == "static"
                and tokens[idx + 1].kind == "IDENT" and tokens[idx + 1].text == "let"
                and tokens[idx + 2].kind == "IDENT" and tokens[idx + 2].text == "COLOR_SLOT"
            ):
                k = idx + 3
                if k < len(tokens) and tokens[k].kind == "OP" and tokens[k].text == ":":
                    k += 2
                if (
                    k + 1 < len(tokens)
                    and tokens[k].kind == "OP" and tokens[k].text == "="
                    and tokens[k + 1].kind == "NUMBER"
                ):
                    swift_matches.append((path.relative_to(repo_root), tokens[idx].line, tokens[k + 1].text))

    if len(metal_matches) != 1:
        fail(
            f"Sources/ColorfulX/MetalProgram.metal: expected exactly 1 '#define COLOR_SOLT <N>', "
            f"found {len(metal_matches)}"
        )
    if len(swift_matches) != 1:
        fail(
            f"Sources/ColorfulX/: expected exactly 1 'static let COLOR_SLOT = <N>', "
            f"found {len(swift_matches)}"
        )
    if len(metal_matches) == 1 and len(swift_matches) == 1:
        metal_val = int(metal_matches[0])
        swift_rel, swift_line, swift_raw = swift_matches[0]
        swift_val = int(swift_raw.replace("_", ""))
        if metal_val != swift_val:
            fail(
                f"COLOR_SLOT mismatch: MetalProgram.metal defines COLOR_SOLT={metal_val}, "
                f"but {swift_rel}:{swift_line} defines COLOR_SLOT={swift_val}"
            )


# 6. Documentation link/path integrity in README.md
readme_path = repo_root / "README.md"
if not readme_path.exists():
    fail("README.md is missing")
else:
    in_fence = False
    path_prefix_re = re.compile(r"^(?:\./)?((?:Sources|Example|Scripts|\.github)/[^\s`]+)$")
    for line_no, raw_line in enumerate(readme_path.read_text(encoding="utf-8").splitlines(), start=1):
        stripped = raw_line.lstrip()
        if stripped.startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        for m in re.finditer(r"`([^`\n]+)`", raw_line):
            for part in m.group(1).strip().split():
                pm = path_prefix_re.match(part)
                if not pm:
                    continue
                rel_path = pm.group(1)
                if any(ch in rel_path for ch in ("*", "?", "[")):
                    if not any(repo_root.glob(rel_path)):
                        fail(f"README.md:{line_no}: backticked path pattern '{part}' matches no files")
                elif not (repo_root / rel_path).exists():
                    fail(f"README.md:{line_no}: backticked path '{part}' does not exist on disk")


# 7. If AGENTS.md exists, reject fragile file.swift:<line> citations
agents_path = repo_root / "AGENTS.md"
if agents_path.exists():
    swift_line_ref_re = re.compile(r"[A-Za-z0-9_./+-]+\.swift(?::\d+|#L\d+)")
    for line_no, raw_line in enumerate(agents_path.read_text(encoding="utf-8").splitlines(), start=1):
        for m in swift_line_ref_re.finditer(raw_line):
            fail(
                f"AGENTS.md:{line_no}: fragile line-number citation '{m.group(0)}' "
                f"(reference files or symbols without line numbers)"
            )


# 8. Blank line separating multi-line declarations (prevents crammed methods flagged in ablation)
member_decl_re = re.compile(
    r"^(\s*)(?:(?:public|open|internal|fileprivate|private|override|static|class|final|nonisolated|mutating)\s+)*"
    r"(?:func|init|deinit)\b"
)
for path in swift_files:
    rel = path.relative_to(repo_root)
    lines = path.read_text(encoding="utf-8").splitlines()
    for idx in range(1, len(lines)):
        prev = lines[idx - 1]
        cur = lines[idx]
        m = member_decl_re.match(cur)
        if m and prev.strip() == "}" and (len(prev) - len(prev.lstrip())) == len(m.group(1)):
            fail(f"{rel}:{idx + 1}: insert a blank line after '}}' before '{cur.strip()}'")


# 9. Prevent duplicated offscreen Metal test render helpers (reuse renderGradientOffscreen)
tests_dir = repo_root / "Tests" / "ColorfulXTests"
if tests_dir.exists():
    offscreen_defs: list[str] = []
    for tpath in sorted(tests_dir.rglob("*.swift")):
        rel = tpath.relative_to(repo_root)
        for line_no, raw_line in enumerate(tpath.read_text(encoding="utf-8").splitlines(), start=1):
            if re.search(r"\bfunc\s+renderGradientOffscreen\s*\(", raw_line):
                offscreen_defs.append(f"{rel}:{line_no}")
            elif re.search(r"\bfunc\s+renderOffscreen\s*\(", raw_line) and tpath.name != "MetalVisualRenderingTests.swift":
                fail(
                    f"{rel}:{line_no}: duplicate offscreen Metal helper; "
                    f"reuse shared 'renderGradientOffscreen(view:width:height:)'"
                )
    if len(offscreen_defs) > 1:
        fail(f"Duplicate 'renderGradientOffscreen' definitions found: {', '.join(offscreen_defs)}")


if errors:
    for err in errors:
        print(f"[!] {err}", file=sys.stderr)
    sys.exit(1)

print("[*] All repository lint invariants passed")
PYEOF
then
    FAILED=1
fi

if [ "$FAILED" -ne 0 ]; then
    echo "[!] Lint failed"
    exit 1
fi

echo "[*] All lint checks passed"
