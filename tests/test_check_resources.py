"""Check that scripts/check-resources.sh catches Reset to defaults drifting
from resources/properties.xml (issue #100). Runs on a copy of the tree."""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
PROPERTIES = "resources/properties.xml"
SETTINGS = "source/RidgelineSettings.mc"


class ResetDefaultsCheck(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.tree = Path(temp.name)
        files = subprocess.run(
            ["git", "ls-files", "--cached", "--others", "--exclude-standard"],
            cwd=ROOT, check=True, capture_output=True, text=True).stdout.split("\n")
        for name in filter(None, files):
            source = ROOT / name
            if source.is_file():
                target = self.tree / name
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
        # The script lists resource XML with git ls-files.
        subprocess.run(["git", "init", "-q"], cwd=self.tree, check=True)
        subprocess.run(["git", "add", "-A"], cwd=self.tree, check=True)

    def edit(self, name, old, new):
        path = self.tree / name
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new, 1), encoding="utf-8")

    def check(self):
        return subprocess.run(
            ["bash", str(self.tree / "scripts" / "check-resources.sh")],
            cwd=self.tree, capture_output=True, text=True)

    def assert_problem(self, message):
        result = self.check()
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(message, result.stdout)

    def test_current_tree_is_consistent(self):
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_new_property_without_reset_default(self):
        self.edit(PROPERTIES, "</properties>",
                  '    <property id="NewSetting" type="boolean">true</property>\n'
                  "</properties>")
        self.assert_problem('<property id="NewSetting"> in resources/properties.xml '
                            "is missing from RidgelineDefaults")

    def test_omitted_date_format(self):
        self.edit(SETTINGS, ',\n            "DateFormat"', "")
        self.edit(SETTINGS, ",\n            RidgelineDateFormat.DEFAULT", "")
        self.assert_problem('<property id="DateFormat"> in resources/properties.xml '
                            "is missing from RidgelineDefaults")

    def test_key_without_value(self):
        self.edit(SETTINGS, ',\n            "DateFormat"', "")
        self.assert_problem("RidgelineDefaults.keys() has 10 entries but values() has 11")

    def test_changed_declared_default(self):
        self.edit(PROPERTIES, '<property id="DateFormat" type="number">0<',
                  '<property id="DateFormat" type="number">2<')
        self.assert_problem("reset defaults: DateFormat resets to 0 but its default "
                            "in resources/properties.xml is 2")

    def test_changed_reset_value(self):
        self.edit(SETTINGS, "0xFF5500, true, false, true,",
                  "0xFF5500, true, true, true,")
        self.assert_problem("reset defaults: SaveSecondsPower resets to true but its "
                            "default in resources/properties.xml is false")

    def test_constant_resolves_to_wrong_value(self):
        self.edit(SETTINGS, "RidgelineMetrics.HEART_RATE, RidgelineMetrics.STEPS",
                  "RidgelineMetrics.STEPS, RidgelineMetrics.STEPS")
        self.assert_problem("reset defaults: LeftMetric resets to 1 but its default "
                            "in resources/properties.xml is 0")

    def test_duplicate_key(self):
        self.edit(SETTINGS, '"RightMetric",\n            "DateFormat"',
                  '"RightMetric",\n            "RightMetric"')
        self.assert_problem('"RightMetric" is listed more than once')


if __name__ == "__main__":
    unittest.main()
