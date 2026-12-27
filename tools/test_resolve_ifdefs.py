#!/usr/bin/env python3
"""Tests for tools/resolve_ifdefs.py.

Run with:  python3 tools/test_resolve_ifdefs.py

Every core test passes an input string to the tool's core function
``resolve_source`` and compares the exact output string, using
``--undef USE_SDL1`` and ``--sdl-version 2.32.0`` unless stated otherwise.
The CLI tests additionally check the byte-level write behavior with
temporary files.
"""

import io
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import resolve_ifdefs
from resolve_ifdefs import UnbalancedDirectivesError, resolve_source

UNDEF = ["USE_SDL1"]
SDL = (2, 32, 0)


def R(text: str) -> str:
    """Core call with the standard knowledge base: --undef USE_SDL1, SDL 2.32.0."""
    return resolve_source(text, UNDEF, SDL)


class TestResolveCore(unittest.TestCase):
    def test_01_ifdef_undef_else_keeps_else(self):
        self.assertEqual(
            R("#ifdef USE_SDL1\na\n#else\nb\n#endif\n"), "b\n"
        )

    def test_02_ifndef_undef_is_true(self):
        self.assertEqual(R("#ifndef USE_SDL1\nb\n#endif\n"), "b\n")

    def test_03_unknown_and_is_unchanged_and_reported(self):
        src = "#if !defined(USE_SDL1) && defined(FOO)\nx\n#endif\n"
        self.assertEqual(R(src), src)
        new, resolved, kept, left = resolve_ifdefs._report_for(src, UNDEF, SDL)
        self.assertEqual(new, src)
        self.assertEqual((resolved, kept), (0, 1))
        self.assertEqual(left, [(1, "#if !defined(USE_SDL1) && defined(FOO)")])

    def test_04_unknown_or_is_unchanged_and_reported(self):
        src = "#if defined(USE_SDL1) || defined(FOO)\nx\n#endif\n"
        self.assertEqual(R(src), src)
        new, resolved, kept, left = resolve_ifdefs._report_for(src, UNDEF, SDL)
        self.assertEqual(new, src)
        self.assertEqual((resolved, kept), (0, 1))
        self.assertEqual(left, [(1, "#if defined(USE_SDL1) || defined(FOO)")])

    def test_05_false_and_unknown_drops_chain(self):
        self.assertEqual(R("#if defined(USE_SDL1) && defined(FOO)\nx\n#endif\n"), "")

    def test_06_sdl_version_atleast(self):
        self.assertEqual(
            R("#if SDL_VERSION_ATLEAST(2, 0, 10)\na\n#else\nb\n#endif\n"), "a\n"
        )
        self.assertEqual(
            R("#if SDL_VERSION_ATLEAST(2, 40, 0)\na\n#else\nb\n#endif\n"), "b\n"
        )

    def test_07_elif_becomes_if_and_is_then_unknown(self):
        self.assertEqual(
            R("#ifdef USE_SDL1\na\n#elif defined(__vita__)\nv\n#else\nc\n#endif\n"),
            "#if defined(__vita__)\nv\n#else\nc\n#endif\n",
        )
        # The #ifdef decision was applied (1 resolved); the rewritten
        # '#if defined(__vita__)' is unknown (1 kept), mentions nothing known.
        new, resolved, kept, left = resolve_ifdefs._report_for(
            "#ifdef USE_SDL1\na\n#elif defined(__vita__)\nv\n#else\nc\n#endif\n",
            UNDEF,
            SDL,
        )
        self.assertEqual((resolved, kept), (1, 1))
        self.assertEqual(left, [])

    def test_08_nested_chain_in_true_branch(self):
        self.assertEqual(
            R("#ifndef USE_SDL1\n#ifdef USE_SDL1\nx\n#endif\ny\n#endif\n"), "y\n"
        )

    def test_09_nested_chain_in_unknown_branch(self):
        self.assertEqual(
            R("#ifdef FOO\n#ifdef USE_SDL1\nx\n#else\nz\n#endif\n#endif\n"),
            "#ifdef FOO\nz\n#endif\n",
        )

    def test_10_line_endings(self):
        # CRLF stays CRLF.
        self.assertEqual(
            R("#ifdef USE_SDL1\r\na\r\n#else\r\nb\r\n#endif\r\n"), "b\r\n"
        )
        # No final newline in the input; the kept line 'b' had one, so the
        # output ends with a newline and nothing else changes.
        self.assertEqual(R("#ifndef USE_SDL1\nb\n#endif"), "b\n")
        # Unknown chain, no final newline: byte-for-byte unchanged.
        src = "a\n#ifdef X\nq\n#endif"
        self.assertEqual(R(src), src)

    def test_11_backslash_continued_directive(self):
        self.assertEqual(
            R("#if defined(USE_SDL1) \\\n    && defined(BAR)\nx\n#endif\n"), ""
        )

    def test_12_trailing_comments_on_directive_lines(self):
        self.assertEqual(
            R("#ifdef USE_SDL1 // old SDL\na\n#endif // USE_SDL1\nb\n"), "b\n"
        )

    def test_13_stray_else_is_an_error(self):
        src = "#else\nx\n"
        with self.assertRaises(UnbalancedDirectivesError):
            R(src)
        # The input string itself is untouched (the CLI leaves the file alone;
        # see TestCli.test_error_leaves_file_unchanged).
        self.assertEqual(src, "#else\nx\n")

    # -- extras ---------------------------------------------------------

    def test_extra_sdl_version_equality_is_true(self):
        self.assertEqual(
            R("#if SDL_VERSION_ATLEAST(2, 32, 0)\na\n#else\nb\n#endif\n"), "a\n"
        )

    def test_extra_zero_one_literals(self):
        self.assertEqual(R("#if 1\na\n#else\nb\n#endif\n"), "a\n")
        self.assertEqual(R("#if 0\na\n#else\nb\n#endif\n"), "b\n")

    def test_extra_dropped_branch_drops_nested_whole(self):
        self.assertEqual(
            R("#if defined(USE_SDL1)\n#ifdef FOO\nx\n#endif\ny\n#endif\n"), ""
        )

    def test_extra_elif_rewrite_can_be_true(self):
        # '#elif !defined(USE_SDL1)' becomes '#if ...' and is true:
        # its branch is kept, the #else and #endif go with it.
        self.assertEqual(
            R("#ifdef USE_SDL1\na\n#elif !defined(USE_SDL1)\nb\n#else\nc\n#endif\n"),
            "b\n",
        )

    def test_extra_unknown_elif_mentioning_sdl_is_reported(self):
        src = (
            "#if defined(FOO)\n"
            "a\n"
            "#elif SDL_VERSION_ATLEAST(9, 0, 0) || defined(BAR)\n"
            "b\n"
            "#endif\n"
        )
        self.assertEqual(R(src), src)
        new, resolved, kept, left = resolve_ifdefs._report_for(src, UNDEF, SDL)
        self.assertEqual((resolved, kept), (0, 2))
        self.assertEqual(
            left,
            [(3, "#elif SDL_VERSION_ATLEAST(9, 0, 0) || defined(BAR)")],
        )

    def test_extra_bare_macro_is_unknown_even_when_undef(self):
        # The grammar expands no macros: a bare USE_SDL1 in #if is unknown,
        # and the directive is reported as left.
        src = "#if USE_SDL1\na\n#else\nb\n#endif\n"
        self.assertEqual(R(src), src)
        new, resolved, kept, left = resolve_ifdefs._report_for(src, UNDEF, SDL)
        self.assertEqual((resolved, kept), (0, 1))
        self.assertEqual(left, [(1, "#if USE_SDL1")])

    # -- define -------------------------------------------------------

    def test_extra_ifndef_define_is_false_keeps_else(self):
        self.assertEqual(
            resolve_source(
                "#ifndef DISABLE_DEMOMODE\na\n#else\nb\n#endif\n",
                UNDEF,
                SDL,
                define=["DISABLE_DEMOMODE"],
            ),
            "b\n",
        )

    def test_extra_ifdef_define_is_true(self):
        self.assertEqual(
            resolve_source(
                "#ifdef DISABLE_DEMOMODE\nb\n#endif\n",
                UNDEF,
                SDL,
                define=["DISABLE_DEMOMODE"],
            ),
            "b\n",
        )

    def test_extra_defined_define_true_and_unknown_stays_and_reported(self):
        src = "#if defined(DISABLE_DEMOMODE) && defined(FOO)\nx\n#endif\n"
        self.assertEqual(
            resolve_source(src, UNDEF, SDL, define=["DISABLE_DEMOMODE"]), src
        )
        new, resolved, kept, left = resolve_ifdefs._report_for(
            src, UNDEF, SDL, define=["DISABLE_DEMOMODE"]
        )
        self.assertEqual(new, src)
        self.assertEqual((resolved, kept), (0, 1))
        self.assertEqual(
            left, [(1, "#if defined(DISABLE_DEMOMODE) && defined(FOO)")]
        )

    def test_extra_not_defined_define_or_undef_drops_chain(self):
        self.assertEqual(
            resolve_source(
                "#if !defined(DISABLE_DEMOMODE) || defined(USE_SDL1)\nx\n#endif\n",
                UNDEF,
                SDL,
                define=["DISABLE_DEMOMODE"],
            ),
            "",
        )


class TestCli(unittest.TestCase):
    def _run(self, argv: list) -> tuple:
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            rc = resolve_ifdefs.main(argv)
        return rc, out.getvalue(), err.getvalue()

    def _write(self, directory: str, name: str, data: bytes) -> str:
        path = os.path.join(directory, name)
        with open(path, "wb") as handle:
            handle.write(data)
        return path

    def _read(self, path: str) -> bytes:
        with open(path, "rb") as handle:
            return handle.read()

    def test_dry_run_prints_report_and_writes_nothing(self):
        with tempfile.TemporaryDirectory() as directory:
            src = b"#ifdef USE_SDL1\na\n#else\nb\n#endif\n"
            path = self._write(directory, "f.c", src)
            rc, out, _err = self._run(["--dry-run", "--undef", "USE_SDL1", path])
            self.assertEqual(rc, 0)
            self.assertEqual(
                out, "%s: resolved 1 chains, kept 0 unknown directives\n" % path
            )
            self.assertEqual(self._read(path), src)

    def test_write_back_changes_only_resolved_chains(self):
        with tempfile.TemporaryDirectory() as directory:
            src = b"#ifdef USE_SDL1\r\na\r\n#else\r\nb\r\n#endif\r\nnext\r\n"
            path = self._write(directory, "f.c", src)
            rc, out, _err = self._run(["--undef", "USE_SDL1", path])
            self.assertEqual(rc, 0)
            self.assertEqual(self._read(path), b"b\r\nnext\r\n")

    def test_error_leaves_file_unchanged(self):
        with tempfile.TemporaryDirectory() as directory:
            src = b"#else\nx\n"
            path = self._write(directory, "f.c", src)
            rc, _out, err = self._run(["--undef", "USE_SDL1", path])
            self.assertEqual(rc, 1)
            self.assertIn("unbalanced", err)
            self.assertEqual(self._read(path), src)

    def test_define_and_undef_same_name_is_argument_error(self):
        with tempfile.TemporaryDirectory() as directory:
            src = b"#ifdef X\na\n#endif\n"
            path = self._write(directory, "f.c", src)
            rc, _out, err = self._run(["--define", "X", "--undef", "X", path])
            self.assertEqual(rc, 2)
            self.assertIn("X", err)
            # Nothing is written: the file keeps its bytes.
            self.assertEqual(self._read(path), src)

    def test_left_report_line_format(self):
        with tempfile.TemporaryDirectory() as directory:
            src = b"#if !defined(USE_SDL1) && defined(FOO)\nx\n#endif\n"
            path = self._write(directory, "f.c", src)
            rc, out, _err = self._run(["--undef", "USE_SDL1", path])
            self.assertEqual(rc, 0)
            self.assertEqual(
                out,
                "%s: resolved 0 chains, kept 1 unknown directives\n"
                "  left %s:1: #if !defined(USE_SDL1) && defined(FOO)\n" % (path, path),
            )
            self.assertEqual(self._read(path), src)


if __name__ == "__main__":
    unittest.main(verbosity=2)