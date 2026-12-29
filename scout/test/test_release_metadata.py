"""Repository-only package metadata belongs to CI, outside the catkin source tree."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ReleaseMetadataTest(unittest.TestCase):
    def test_retired_spawn_definition_is_not_packaged(self):
        retired = "process-definitions/scout-gazebo-robot.json"
        self.assertFalse((ROOT / retired).exists())
        self.assertFalse((ROOT / "scout" / retired).exists())
        descriptor = ".xgc2/product.yml" if (ROOT / ".xgc2/product.yml").is_file() else ".xgc2/release.yml"
        for relative in (descriptor, ".xgc2/scripts/package_debs.sh",
                         ".xgc2/scripts/check_installed_packages.sh"):
            with self.subTest(path=relative):
                self.assertNotIn(retired, (ROOT / relative).read_text())


if __name__ == "__main__":
    unittest.main()
