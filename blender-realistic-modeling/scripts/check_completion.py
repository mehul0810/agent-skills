#!/usr/bin/env python3
"""Blender adapter for the standalone agent-harness delivery contract."""
from pathlib import Path
import sys

# Keep an isolated (-I) invocation usable in a skill-only installation.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from delivery_receipt import artifact_digest, main, read_json

if __name__ == "__main__":
    sys.exit(main(suffix=".blend", legacy=True))
