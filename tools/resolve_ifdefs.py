#!/usr/bin/env python3
"""Remove C/C++ preprocessor conditionals whose outcome is known.

The tool evaluates ``#if`` / ``#ifdef`` / ``#ifndef`` / ``#elif`` chains
against a small, explicit knowledge base and keeps exactly the branch that
would be compiled.  Everything else is left byte-for-byte unchanged.

Knowledge base
--------------
* ``--undef NAME`` (repeatable): NAME is known to NOT be defined, so
  ``#ifdef NAME`` is false, ``#ifndef NAME`` is true and
  ``defined(NAME)`` is false.  Every other macro is unknown.
* ``--define NAME`` (repeatable): NAME is known to BE defined, so
  ``#ifdef NAME`` is true, ``#ifndef NAME`` is false and
  ``defined(NAME)`` is true.  Giving the same name to both ``--define``
  and ``--undef`` is an argument error (exit code 2).
* ``--sdl-version MAJOR.MINOR.PATCH``: ``SDL_VERSION_ATLEAST(a, b, c)`` with
  integer arguments is true when ``(a, b, c) <= (MAJOR, MINOR, PATCH)`` as
  tuples, else false.  Without the option it is unknown.

Conditions are three-valued (true, false, unknown) with the rules:
``false && unknown = false``, ``true || unknown = true``,
``true && unknown = unknown``, ``false || unknown = unknown``,
``!unknown = unknown``.  Anything outside the supported grammar -- bare
macros (even undef'd ones), comparisons, arithmetic, other functions --
is unknown.

Rewriting one ``#if ... #endif`` chain
--------------------------------------
* First condition true: keep the first branch's lines, drop the directive
  lines and all other branches.
* First condition false, no ``#elif``: keep the ``#else`` branch's lines if
  there is one, else drop the whole chain.
* First condition false and the next branch is ``#elif X``: drop the first
  branch, turn the ``#elif X`` line into ``#if X`` (same indentation, same
  text after the keyword, same line ending) and process the rest of the
  chain again with these rules.
* Condition unknown: keep that directive and every later directive of the
  chain exactly as written.
Nested chains inside kept branches are processed recursively; dropped
branches are dropped whole, nested directives included.

Byte fidelity
-------------
Files are read and written byte-transparently: CRLF stays CRLF, LF stays
LF, a kept line is never changed and a missing final newline is not added.
A missing ``#endif``, or a stray ``#else`` / ``#elif`` / ``#endif`` (or an
``#elif``/second ``#else`` after an ``#else``), is an error: the file is
reported and left unchanged.

Reporting
---------
Per file one line: ``<file>: resolved <n> chains, kept <m> unknown
directives``, where *n* counts every applied chain decision (a known
condition driving a keep/drop/rewrite, nested chains included) and *m*
counts the condition directives (``#if``/``#ifdef``/``#ifndef``/``#elif``)
left in the output with an unknown condition.  For every left directive
whose condition mentions an ``--undef`` or ``--define`` name or
``SDL_VERSION_ATLEAST`` an extra line ``  left <file>:<line>: <directive
text>`` is printed (the first physical line of the directive, as written).
``--dry-run`` prints the report and writes nothing.

Usage
-----
``tools/resolve_ifdefs.py [--dry-run] [--undef NAME ...]
[--define NAME ...] [--sdl-version MAJOR.MINOR.PATCH] FILE...``

Exit code: 0 when every file was processed, 1 if any file had an error.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from typing import Iterable, TypeAlias

__all__ = [
    "UnbalancedDirectivesError",
    "resolve_source",
    "main",
]

_TRUE = True
_FALSE = False
_UNKNOWN = None

_IF_KINDS = frozenset({"if", "ifdef", "ifndef"})

# A directive: optional indent, '#', optional space(s), then the keyword.
# Keyword alternatives are longest-first so '#ifdef' never parses as '#if'.
_DIRECTIVE_RE = re.compile(r"[ \t]*#[ \t]*(ifdef|ifndef|elif|else|endif|if)\b")

# Condition tokenizer.  Only grammar tokens are produced; any other character
# makes the whole condition unknown.  SDL_VERSION_ATLEAST with three integer
# arguments is one token; commas appear nowhere else in the grammar.
_COND_TOKEN_RE = re.compile(
    r"[ \t]*(?:"
    r"(SDL_VERSION_ATLEAST[ \t]*\([ \t]*[0-9]+[ \t]*,[ \t]*[0-9]+[ \t]*,[ \t]*[0-9]+[ \t]*\))"
    r"|(&&|\|\||[!()])"
    r"|([A-Za-z_][A-Za-z0-9_]*|[0-9]+)"
    r")"
)

# The forms of a #ifdef/#ifndef/#if/#elif directive, used to extract the macro
# name or condition text from the joined, comment-free directive text.
_IFDEF_HEAD_RE = re.compile(r"#[ \t]*ifdef[ \t]+([A-Za-z_][A-Za-z0-9_]*)[ \t]*$")
_IFNDEF_HEAD_RE = re.compile(r"#[ \t]*ifndef[ \t]+([A-Za-z_][A-Za-z0-9_]*)[ \t]*$")
_IF_HEAD_RE = re.compile(r"#[ \t]*if[ \t]+(.+)$")
_ELF_HEAD_RE = re.compile(r"#[ \t]*elif[ \t]+(.+)$")

# A line whose last character (before the line ending) is a backslash: the
# C preprocessor splices it with the next physical line (phase 2), before
# comments are removed.  The check must run on the raw line: a '\' followed
# by a comment is NOT a splice.
_SPLICE_RE = re.compile(r"\\\r?\n\Z")


class UnbalancedDirectivesError(Exception):
    """Raised when a file's preprocessor conditionals are not balanced."""


Item: TypeAlias = "str | _Directive"
"""One file element: an ordinary line (str, kept verbatim) or a directive."""

SdlVersion: TypeAlias = "tuple[int, int, int]"
Tristate: TypeAlias = "bool | None"


@dataclass
class _Directive:
    """One preprocessor directive plus everything needed to judge or rewrite it."""

    kind: str  # 'if' | 'ifdef' | 'ifndef' | 'elif' | 'else' | 'endif'
    lines: list[str]  # all physical lines, line endings included
    line_no: int  # 1-based line number of the first physical line
    eval_text: str  # comment-free text of the whole directive, splices joined
    kw_span: tuple[int, int]  # (start, end) of the keyword inside lines[0]

    @property
    def macro(self) -> str:
        """Macro name for #ifdef/#ifndef, '' for the other kinds."""
        m = _IFDEF_HEAD_RE.match(self.eval_text) or _IFNDEF_HEAD_RE.match(self.eval_text)
        return m.group(1) if m else ""

    @property
    def condition(self) -> str:
        """Condition text of #if/#elif (comment-free), '' for the other kinds."""
        if self.kind == "if":
            m = _IF_HEAD_RE.match(self.eval_text)
            return m.group(1) if m else ""
        if self.kind == "elif":
            m = _ELF_HEAD_RE.match(self.eval_text)
            return m.group(1) if m else ""
        return ""


@dataclass
class _Branch:
    directive: _Directive
    body: list[Item]  # items between this directive and the next branch keyword


@dataclass
class _Chain:
    branches: list[_Branch]  # the first branch's directive is #if-family
    endif: _Directive


# --------------------------------------------------------------------------
# Physical lines and comment scanning
# --------------------------------------------------------------------------


def _split_physical_lines(text: str) -> list[str]:
    """Split text into physical lines, keeping line endings.

    Only '\\n' ends a line (so '\\r\\n' stays one ending); '\\f' and the other
    Python splitlines() boundaries are ordinary characters, because C sources
    legitimately contain form feeds.
    """
    lines = []
    start = 0
    for i, ch in enumerate(text):
        if ch == "\n":
            lines.append(text[start : i + 1])
            start = i + 1
    if start < len(text):
        lines.append(text[start:])
    return lines


def _has_line_splice(line: str) -> bool:
    """True when the physical line ends with a backslash line splice."""
    return _SPLICE_RE.search(line) is not None


def _scan_line(line: str, in_block: bool) -> tuple[int | None, str, bool]:
    """Scan one physical line for comments and string literals.

    Returns ``(hash_pos, code_prefix, in_block_after)``:
    * ``hash_pos``: index of the first '#' outside comments/strings, or None;
    * ``code_prefix``: the line's text up to (and excluding) the first
      comment or string literal, with the line ending stripped -- the part
      that may contribute to directive text;
    * ``in_block_after``: block-comment state at the end of the line.
    """
    n = len(line)
    i = 0
    hash_pos = None
    code_parts = []
    while i < n:
        c = line[i]
        if in_block:
            if c == "*" and i + 1 < n and line[i + 1] == "/":
                in_block = False
                i += 2
                continue
            i += 1
            continue
        if c == "/" and i + 1 < n and line[i + 1] == "/":
            break  # rest of the line is a // comment
        if c == "/" and i + 1 < n and line[i + 1] == "*":
            in_block = True
            i += 2
            continue
        if c == '"' or c == "'":
            # String / character literal: skipped, never directive text.
            quote = c
            i += 1
            while i < n:
                if line[i] == "\\":
                    i += 2
                    continue
                if line[i] == quote:
                    i += 1
                    break
                i += 1
            continue
        if c == "#" and hash_pos is None:
            hash_pos = i
        if c == "\n" or c == "\r":
            break  # line ending: never directive text
        code_parts.append(c)
        i += 1
    return hash_pos, "".join(code_parts), in_block


# --------------------------------------------------------------------------
# Three-valued condition evaluation
# --------------------------------------------------------------------------


def _tokenize_condition(text: str) -> list[str] | None:
    """Tokenize a condition; None if it contains anything outside the grammar."""
    tokens = []
    pos = 0
    n = len(text)
    while pos < n:
        m = _COND_TOKEN_RE.match(text, pos)
        if m is None:
            return None
        pos = m.end()
        if m.group(1) is not None:
            # Normalize SDL_VERSION_ATLEAST(a, b, c) to a compact token.
            nums = re.findall(r"[0-9]+", m.group(1))
            tokens.append("SDL_VERSION_ATLEAST(%s,%s,%s)" % tuple(nums))
        elif m.group(2) is not None:
            tokens.append(m.group(2))
        else:
            tokens.append(m.group(3))
    return tokens


def _not(value: bool | None) -> bool | None:
    return _UNKNOWN if value is _UNKNOWN else not value


def _and(left: bool | None, right: bool | None) -> bool | None:
    if left is _FALSE or right is _FALSE:
        return _FALSE
    if left is _UNKNOWN or right is _UNKNOWN:
        return _UNKNOWN
    return _TRUE


def _or(left: bool | None, right: bool | None) -> bool | None:
    if left is _TRUE or right is _TRUE:
        return _TRUE
    if left is _UNKNOWN or right is _UNKNOWN:
        return _UNKNOWN  # false || unknown = unknown; unknown || unknown = unknown
    return _FALSE


def _eval_condition(
    condition: str,
    undef: frozenset[str],
    define: frozenset[str],
    sdl_version: SdlVersion | None,
) -> Tristate:
    """Evaluate a #if/#elif condition; None (unknown) when outside the grammar."""
    tokens = _tokenize_condition(condition)
    if tokens is None or not tokens:
        return _UNKNOWN
    try:
        return _CondParser(tokens, undef, define, sdl_version).parse()
    except ValueError:
        return _UNKNOWN


class _CondParser:
    """Recursive-descent parser/evaluator for the supported condition grammar.

    expr     := or_expr
    or_expr  := and_expr ('||' and_expr)*
    and_expr := unary ('&&' unary)*
    unary    := '!' unary | '(' expr ')' | atom
    atom     := '0' | '1' | defined-form | SDL_VERSION_ATLEAST(a,b,c) | NAME

    A bare NAME is unknown (the grammar expands no macros, even undef'd
    or defined ones); a NAME inside defined() is false when undef'd,
    true when defined, else unknown.
    """

    def __init__(
        self,
        tokens: list[str],
        undef: frozenset[str],
        define: frozenset[str],
        sdl_version: SdlVersion | None,
    ):
        self.tokens = tokens
        self.pos = 0
        self.undef = undef
        self.define = define
        self.sdl_version = sdl_version

    def peek(self) -> str | None:
        return self.tokens[self.pos] if self.pos < len(self.tokens) else None

    def next(self) -> str | None:
        tok = self.peek()
        self.pos += 1
        return tok

    def parse(self) -> bool | None:
        value = self.parse_or()
        if self.peek() is not None:
            raise ValueError("trailing tokens in condition")
        return value

    def parse_or(self) -> bool | None:
        value = self.parse_and()
        while self.peek() == "||":
            self.next()
            value = _or(value, self.parse_and())
        return value

    def parse_and(self) -> bool | None:
        value = self.parse_unary()
        while self.peek() == "&&":
            self.next()
            value = _and(value, self.parse_unary())
        return value

    def parse_unary(self) -> bool | None:
        tok = self.peek()
        if tok == "!":
            self.next()
            return _not(self.parse_unary())
        if tok == "(":
            self.next()
            value = self.parse_or()
            if self.next() != ")":
                raise ValueError("unbalanced parentheses")
            return value
        return self.parse_atom()

    def parse_atom(self) -> bool | None:
        tok = self.next()
        if tok is None:
            raise ValueError("unexpected end of condition")
        if tok == "0":
            return _FALSE
        if tok == "1":
            return _TRUE
        if tok == "defined":
            nxt = self.peek()
            if nxt == "(":
                self.next()
                name = self.next()
                if not _is_identifier(name) or self.next() != ")":
                    raise ValueError("bad defined() argument")
            elif _is_identifier(nxt):
                name = self.next()
            else:
                raise ValueError("bad defined() argument")
            if name in self.undef:
                return _FALSE
            if name in self.define:
                return _TRUE
            return _UNKNOWN
        if tok.startswith("SDL_VERSION_ATLEAST("):
            if self.sdl_version is None:
                return _UNKNOWN
            nums = tok[len("SDL_VERSION_ATLEAST(") : -1].split(",")
            return _TRUE if tuple(int(x) for x in nums) <= self.sdl_version else _FALSE
        if _is_identifier(tok):
            # A bare macro name: unknown even when it is on the --undef list,
            # because the grammar expands no macros (see module docstring).
            return _UNKNOWN
        raise ValueError("unexpected token %r" % tok)


def _is_identifier(tok: str | None) -> bool:
    return bool(tok) and bool(re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", tok))


def _directive_value(
    directive: _Directive,
    undef: frozenset[str],
    define: frozenset[str],
    sdl_version: SdlVersion | None,
) -> Tristate:
    """Three-valued value of a directive's condition: True, False or None."""
    if directive.kind == "ifdef":
        if directive.macro in undef:
            return _FALSE
        if directive.macro in define:
            return _TRUE
        return _UNKNOWN
    if directive.kind == "ifndef":
        if directive.macro in undef:
            return _TRUE
        if directive.macro in define:
            return _FALSE
        return _UNKNOWN
    if directive.kind in ("if", "elif"):
        return _eval_condition(directive.condition, undef, define, sdl_version)
    raise ValueError("directive %r has no condition" % directive.kind)


def _mentions_known(
    directive: _Directive, undef: frozenset[str], define: frozenset[str]
) -> bool:
    """True when the directive's condition mentions an --undef or --define name or SDL_VERSION_ATLEAST."""
    if directive.kind in ("if", "elif"):
        cond = directive.condition
        if "SDL_VERSION_ATLEAST" in cond:
            return True
        return any(
            re.search(r"\b%s\b" % re.escape(name), cond)
            for name in undef | define
        )
    return directive.macro in undef or directive.macro in define


# --------------------------------------------------------------------------
# Parsing the file into items and chains
# --------------------------------------------------------------------------


def _parse_items(lines: list[str]) -> list[Item]:
    """Group physical lines into items: ordinary lines (str) and directives.

    A directive only counts when only whitespace precedes its '#' and the
    '#' is outside comments and string literals.  Backslash-continued
    directives are joined: all their physical lines live and die together.
    """
    items = []
    in_block = False
    i = 0
    n = len(lines)
    while i < n:
        line = lines[i]
        hash_pos, code_prefix, in_block = _scan_line(line, in_block)
        if hash_pos is None:
            items.append(line)
            i += 1
            continue
        # A directive only counts when only whitespace precedes the '#'.
        if line[:hash_pos].strip(" \t") != "":
            items.append(line)
            i += 1
            continue
        m = _DIRECTIVE_RE.match(line, hash_pos)
        if m is None:
            items.append(line)  # '#' that is not a known directive keyword
            i += 1
            continue
        kind = m.group(1)
        kw_span = (m.start(1), m.end(1))
        # Join backslash-continued physical lines; the directive's text is
        # the joined comment-free content with the splice backslashes gone.
        group_lines = [line]
        eval_parts = [code_prefix]
        j = i
        while _has_line_splice(group_lines[-1]):
            j += 1
            if j >= n:
                break  # dangling splice at end of file: take the directive as it stands
            cont_line = lines[j]
            _, cont_code, in_block = _scan_line(cont_line, in_block)
            group_lines.append(cont_line)
            eval_parts.append(cont_code)
            i = j
        parts = []
        for part in eval_parts:
            part = part.rstrip()
            if part.endswith("\\"):
                part = part[:-1].rstrip()
            if part:
                parts.append(part)
        eval_text = " ".join(parts)
        items.append(
            _Directive(
                kind=kind,
                lines=group_lines,
                line_no=i - len(group_lines) + 2,
                eval_text=eval_text,
                kw_span=kw_span,
            )
        )
        i += 1
    return items


def _parse_chain(items: list[Item], start: int) -> tuple[_Chain, int]:
    """Parse the #if...#endif chain that opens at items[start].

    Returns ``(chain, end_index)`` where end_index is the index just past the
    chain's #endif.  Raises UnbalancedDirectivesError on a missing #endif.
    """
    branches = []
    depth = 0
    current = _Branch(directive=items[start], body=[])
    branches.append(current)
    i = start + 1
    while i < len(items):
        item = items[i]
        if isinstance(item, _Directive):
            kind = item.kind
            if kind in _IF_KINDS:
                depth += 1
                current.body.append(item)
            elif kind == "endif":
                if depth == 0:
                    return _Chain(branches=branches, endif=item), i + 1
                depth -= 1
                current.body.append(item)
            elif kind in ("elif", "else"):
                if depth == 0:
                    if any(b.directive.kind == "else" for b in branches):
                        raise UnbalancedDirectivesError(
                            "#%s after #else at line %d" % (kind, item.line_no)
                        )
                    branches.append(_Branch(directive=item, body=[]))
                    current = branches[-1]
                else:
                    current.body.append(item)
        else:
            current.body.append(item)
        i += 1
    raise UnbalancedDirectivesError(
        "missing #endif for the #if at line %d" % branches[0].directive.line_no
    )


# --------------------------------------------------------------------------
# Chain resolution
# --------------------------------------------------------------------------


def _rewrite_elif(directive: _Directive) -> _Directive:
    """Return a copy of an #elif directive with its keyword rewritten to #if.

    Only the keyword characters change: indentation, '#', the text after the
    keyword and the line ending are the originals'.
    """
    start, end = directive.kw_span
    first = directive.lines[0]
    new_first = first[:start] + "if" + first[end:]
    text = directive.eval_text
    m = re.match(r"[ \t]*#[ \t]*elif\b", text)
    if m is None:  # pragma: no cover - only if eval_text is malformed
        new_eval = text
    else:
        new_eval = "#if" + text[m.end() :]
    return _Directive(
        kind="if",
        lines=[new_first] + directive.lines[1:],
        line_no=directive.line_no,
        eval_text=new_eval,
        kw_span=(start, start + 2),
    )


class _Resolver:
    def __init__(
        self,
        undef: frozenset[str],
        define: frozenset[str],
        sdl_version: SdlVersion | None,
    ):
        self.undef = undef
        self.define = define
        self.sdl_version = sdl_version
        self.resolved = 0
        self.kept_unknown = 0
        self.left: list[tuple[int, str]] = []  # (line_no, directive text) to report

    def resolve_items(self, items: list[Item]) -> list[Item]:
        """Process a flat item list (top level or a kept branch body)."""
        out = []
        i = 0
        while i < len(items):
            item = items[i]
            if isinstance(item, _Directive) and item.kind in _IF_KINDS:
                chain, end = _parse_chain(items, i)
                out.extend(self.resolve_chain(chain))
                i = end
                continue
            if isinstance(item, _Directive):
                raise UnbalancedDirectivesError(
                    "stray #%s at line %d" % (item.kind, item.line_no)
                )
            out.append(item)
            i += 1
        return out

    def resolve_chain(self, chain: _Chain) -> list[Item]:
        """Apply the rewrite rules to one chain; returns the items to emit."""
        first = chain.branches[0]
        value = _directive_value(
            first.directive, self.undef, self.define, self.sdl_version
        )
        if value is _TRUE:
            self.resolved += 1
            return self.resolve_items(first.body)
        if value is _UNKNOWN:
            self._keep_chain_as_written(chain)
            return self._emit_kept_chain(chain)
        # value is _FALSE
        self.resolved += 1
        rest = chain.branches[1:]
        if rest and rest[0].directive.kind == "elif":
            # Drop the first branch, rewrite '#elif X' to '#if X', reprocess.
            rest0 = rest[0]
            rewritten = _rewrite_elif(rest0.directive)
            sub_chain = _Chain(
                branches=[_Branch(directive=rewritten, body=rest0.body)] + rest[1:],
                endif=chain.endif,
            )
            return self.resolve_chain(sub_chain)
        for branch in rest:
            if branch.directive.kind == "else":
                return self.resolve_items(branch.body)
        return []  # false with no #elif and no #else: drop the whole chain

    def _keep_chain_as_written(self, chain: _Chain) -> None:
        """Count/report the unknown condition directives of a kept chain."""
        for branch in chain.branches:
            d = branch.directive
            if d.kind in _IF_KINDS:
                self.kept_unknown += 1
                if _mentions_known(d, self.undef, self.define):
                    self.left.append((d.line_no, d.lines[0].rstrip("\r\n")))
            elif d.kind == "elif":
                value = _directive_value(
                    d, self.undef, self.define, self.sdl_version
                )
                if value is _UNKNOWN:
                    self.kept_unknown += 1
                if value is _UNKNOWN and _mentions_known(d, self.undef, self.define):
                    self.left.append((d.line_no, d.lines[0].rstrip("\r\n")))

    def _emit_kept_chain(self, chain: _Chain) -> list[Item]:
        """Emit a kept chain: directives verbatim, bodies processed recursively."""
        out = []
        for branch in chain.branches:
            out.extend(branch.directive.lines)
            out.extend(self.resolve_items(branch.body))
        out.extend(chain.endif.lines)
        return out


def _report_for(
    text: str,
    undef: Iterable[str],
    sdl_version: SdlVersion | None,
    define: Iterable[str] = (),
) -> tuple[str, int, int, list[tuple[int, str]]]:
    """Resolve *text*; returns ``(new_text, resolved, kept_unknown, left)``.

    Raises UnbalancedDirectivesError when the file's conditionals are
    unbalanced; the caller must then leave the file unchanged.
    """
    undef = frozenset(undef)
    define = frozenset(define)
    lines = _split_physical_lines(text)
    items = _parse_items(lines)
    resolver = _Resolver(undef, define, sdl_version)
    out_items = resolver.resolve_items(items)
    out_lines = []
    for item in out_items:
        if isinstance(item, _Directive):
            out_lines.extend(item.lines)
        else:
            out_lines.append(item)
    return "".join(out_lines), resolver.resolved, resolver.kept_unknown, resolver.left


def resolve_source(
    text: str,
    undef: Iterable[str] = (),
    sdl_version: SdlVersion | None = None,
    define: Iterable[str] = (),
) -> str:
    """Core entry point: return *text* with resolvable chains rewritten.

    *undef* is a collection of macro names known to be undefined,
    *define* a collection of macro names known to be defined,
    *sdl_version* is a ``(major, minor, patch)`` tuple or None.
    Every other byte is preserved exactly.  Raises
    UnbalancedDirectivesError when the file's conditionals are unbalanced;
    in that case nothing is returned and the caller must leave the file alone.
    """
    new_text, _resolved, _kept, _left = _report_for(text, undef, sdl_version, define)
    return new_text


# --------------------------------------------------------------------------
# Command line
# --------------------------------------------------------------------------


def _parse_sdl_version(value: str) -> SdlVersion:
    parts = value.split(".")
    if len(parts) != 3 or not all(p.isdigit() for p in parts):
        raise argparse.ArgumentTypeError(
            "--sdl-version expects MAJOR.MINOR.PATCH, got %r" % value
        )
    return tuple(int(p) for p in parts)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Remove C/C++ preprocessor conditionals whose outcome is known."
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="print the report and write nothing",
    )
    parser.add_argument(
        "--undef",
        action="append",
        default=[],
        metavar="NAME",
        help="NAME is known to be NOT defined (repeatable), e.g. --undef USE_SDL1",
    )
    parser.add_argument(
        "--define",
        action="append",
        default=[],
        metavar="NAME",
        help="NAME is known to BE defined (repeatable), e.g. --define DISABLE_DEMOMODE",
    )
    parser.add_argument(
        "--sdl-version",
        type=_parse_sdl_version,
        default=None,
        metavar="MAJOR.MINOR.PATCH",
        help="SDL_VERSION_ATLEAST(a,b,c) is true when (a,b,c) <= this version",
    )
    parser.add_argument("files", nargs="+", metavar="FILE", help="source files")
    args = parser.parse_args(argv)


    undef = frozenset(args.undef)
    define = frozenset(args.define)
    both = sorted(undef & define)
    if both:
        print(
            "error: name given to both --define and --undef: %s"
            % ", ".join(both),
            file=sys.stderr,
        )
        return 2
    sdl_version = args.sdl_version
    had_error = False

    for path in args.files:
        # Byte-transparent round trip: any bytes (even non-UTF-8) survive
        # untouched; only the resolved chains change.
        try:
            with open(path, "rb") as handle:
                raw = handle.read()
        except OSError as exc:
            print("%s: error: %s" % (path, exc), file=sys.stderr)
            had_error = True
            continue
        text = raw.decode("latin-1")
        try:
            new_text, resolved, kept_unknown, left = _report_for(
                text, undef, sdl_version, define
            )
        except UnbalancedDirectivesError as exc:
            print(
                "%s: error: unbalanced preprocessor conditionals: %s" % (path, exc),
                file=sys.stderr,
            )
            had_error = True
            continue
        print(
            "%s: resolved %d chains, kept %d unknown directives"
            % (path, resolved, kept_unknown)
        )
        for line_no, directive_text in left:
            print("  left %s:%d: %s" % (path, line_no, directive_text))
        if not args.dry_run and new_text != text:
            try:
                with open(path, "wb") as handle:
                    handle.write(new_text.encode("latin-1"))
            except OSError as exc:
                print("%s: error: %s" % (path, exc), file=sys.stderr)
                had_error = True

    return 1 if had_error else 0


if __name__ == "__main__":
    sys.exit(main())