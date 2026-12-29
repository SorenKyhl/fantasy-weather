"""Exercise the weather evidence reader on device logs without a phone."""

from contextlib import redirect_stdout
import io
from pathlib import Path
import runpy
import unittest

ROOT = Path(__file__).resolve().parents[1]
READER = runpy.run_path(str(ROOT / "tool" / "measure-city-weather.py"))
EVIDENCE = ROOT / "docs" / "captures" / "iphone-city"


class WeatherEvidence(unittest.TestCase):
    def test_hot_curtains_require_an_explicit_read_and_do_not_count_as_particles(self):
        hot = EVIDENCE / "92c1392"
        read = READER["read"]
        with self.assertRaisesRegex(ValueError, "No particles"):
            read(hot, "B")
        with redirect_stdout(io.StringIO()):
            report, rows = read(hot, "B", allow_curtains=True)
        self.assertEqual(report["thermal"], ["serious"])
        self.assertEqual({int(r["weather_cells"]) for r in rows}, {2, 3})
        self.assertTrue(all(int(r["particles"]) == 0 for r in rows))
        self.assertTrue(all(float(r["flash_intensity"]) == 0 for r in rows))

    def test_lightning_is_only_timed_when_it_was_drawn(self):
        read = READER["read"]
        views = READER["views"]
        for build, heat, flashed in [("c4b025b", "nominal", 6), ("92c1392", "fair", 0)]:
            with self.subTest(build=build):
                off = views(read(EVIDENCE / build, "views-off")[1])
                on = views(read(EVIDENCE / build, "views-B")[1])
                self.assertEqual(len(on), 18)
                self.assertEqual(set(off), set(on))
                self.assertTrue(all(v["thermal"] == [heat] for v in on.values()))
                self.assertTrue(all(v["max_particles"] == 0 for v in off.values()))
                self.assertEqual(sum(v["peak_flash"] > 0 for v in on.values()), flashed)
                self.assertTrue(all(v["max_particles"] == 0 for k, v in on.items() if "orbit" in k))
