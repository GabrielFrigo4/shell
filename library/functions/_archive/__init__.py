# ----------------------------------------------------------------
# Package: Universal Archive Builder & Extractor Core
# ----------------------------------------------------------------
"""Standalone Python 3.11+ stdlib core for Shell archive wrappers."""

from __future__ import annotations

import sys
from pathlib import Path

_LIBRARY_DIR = str(Path(__file__).resolve().parents[2])
if _LIBRARY_DIR not in sys.path:
    sys.path.insert(0, _LIBRARY_DIR)

import _compat  # noqa: E402

MIN_PYTHON: tuple[int, int] = _compat.MIN_PYTHON
