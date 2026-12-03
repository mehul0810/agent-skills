import json
from pathlib import Path
import subprocess
import sys
import unittest

from texture_budget import estimate


def tex(name="texture", **changes):
    data = {"name": name, "width": 8, "height": 8, "format": "RGBA8",
            "firstMip": 0, "lastMip": 3, "copies": 1}
    data.update(changes)
    return data


class TextureBudgetTest(unittest.TestCase):
    def test_full_rgba_chain_and_shared_texture(self):
        result = estimate({"textures": [tex()]})
        self.assertEqual([m["bytesPerCopy"] for m in result["textures"][0]["mips"]], [256, 64, 16, 4])
        self.assertEqual(result["logicalBytes"], 340)

    def test_partial_mip_range_and_multiple_maps(self):
        result = estimate({"textures": [tex("color", firstMip=1, lastMip=2, copies=2),
                                        tex("normal", firstMip=3, lastMip=3)]})
        self.assertEqual([t["logicalBytes"] for t in result["textures"]], [160, 4])
        self.assertEqual(result["logicalBytes"], 164)

    def test_block_rounding_and_mip_tail(self):
        astc = estimate({"textures": [tex(width=13, height=7, format="ASTC_6x6", lastMip=3)]})
        self.assertEqual([m["bytesPerCopy"] for m in astc["textures"][0]["mips"]], [96, 16, 16, 16])
        self.assertEqual(astc["logicalBytes"], 144)
        bc = estimate({"textures": [tex(width=5, height=2, format="BC1", lastMip=2)]})
        self.assertEqual([m["bytesPerCopy"] for m in bc["textures"][0]["mips"]], [16, 8, 8])

    def test_rectangular_odd_texture(self):
        result = estimate({"textures": [tex(width=7, height=3, lastMip=2)]})
        self.assertEqual([(m["width"], m["height"]) for m in result["textures"][0]["mips"]],
                         [(7, 3), (3, 1), (1, 1)])
        self.assertEqual(result["logicalBytes"], 100)

    def test_six_eight_k_maps_and_full_mips(self):
        base = [tex(str(n), width=8192, height=8192, lastMip=0) for n in range(6)]
        self.assertEqual(estimate({"textures": base})["logicalBytes"], 1610612736)
        full = [dict(item, lastMip=13) for item in base]
        # Full mip chain tends toward 4/3 of the base; tail rounding is exact.
        self.assertEqual(estimate({"textures": full})["logicalBytes"], 2147483640)

    def test_invalid_inputs(self):
        cases = [
            {"textures": []},
            {"textures": [tex(), tex()]},
            {"textures": [tex(width=True)]},
            {"textures": [tex(width=0)]},
            {"textures": [tex(width=16385)]},
            {"textures": [tex(format="ASTC_3x3")]},
            {"textures": [tex(firstMip=2, lastMip=1)]},
            {"textures": [tex(lastMip=4)]},
            {"textures": [tex(copies=0)]},
            {"textures": [tex(copies=65537)]},
            {"textures": [dict(tex(), unexpected=True)]},
            {"textures": [tex()] * 129},
            {"textures": [tex()], "ignored": True},
            {"textures": [tex(str(n), width=16384, height=16384, copies=65536, lastMip=14)
                          for n in range(128)]},
        ]
        for case in cases:
            with self.subTest(case=case), self.assertRaises(ValueError):
                estimate(case)

    def test_cli_stdin_and_duplicate_keys(self):
        script = str(Path(__file__).with_name("texture_budget.py"))
        def run(raw):
            return subprocess.run([sys.executable, "-B", script, "-"], input=raw,
                                  capture_output=True, text=True, check=False)
        result = run(json.dumps({"textures": [tex()]}))
        self.assertEqual(result.returncode, 0)
        self.assertEqual(json.loads(result.stdout)["logicalBytes"], 340)
        bad = run('{"textures": [], "textures": []}')
        self.assertEqual(bad.returncode, 2)
        self.assertIn("duplicate JSON key", bad.stderr)
        self.assertEqual(run("x" * (1024 * 1024 + 1)).returncode, 2)


if __name__ == "__main__":
    unittest.main()
