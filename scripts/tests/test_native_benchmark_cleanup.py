import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


remove_staged_app_data = runpy.run_path(
    str(Path(__file__).resolve().parents[1] / "native-launch-benchmark.py")
)["remove_staged_app_data"]


class BenchmarkCleanupTests(unittest.TestCase):
    def test_invalid_identifiers_stop_the_batch_before_deletion(self):
        owned = "com.doguyilmaz.ebb.launchqa." + "a" * 32
        for invalid in ("com.doguyilmaz.ebb", owned + "/../another", "com.doguyilmaz.ebb.launchqa.daily"):
            with self.subTest(identifier=invalid), patch("subprocess.check_output") as processes:
                with self.assertRaises(ValueError):
                    remove_staged_app_data([owned, invalid])
                processes.assert_not_called()

    def test_only_exited_generated_domains_are_cleaned_and_links_are_preserved(self):
        ended = "com.doguyilmaz.ebb.launchqa." + "a" * 32
        running = "com.doguyilmaz.ebb.allocationqa." + "b" * 32
        linked = "com.doguyilmaz.ebb.launchqa." + "c" * 32
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            library = home / "Library"
            outside = home / "unrelated"
            outside.mkdir()
            (outside / "retain").write_text("original")
            system_temp = home / "system-temp"
            system_temp.mkdir()
            for identifier in (ended, running, "com.doguyilmaz.ebb"):
                state = system_temp / (identifier + ".savedState")
                state.mkdir()
                (state / "windows.plist").touch()
            (system_temp / (linked + ".savedState")).symlink_to(outside)
            for folder in ("Caches", "HTTPStorages", "Preferences"):
                parent = library / folder
                parent.mkdir(parents=True)
                for identifier in (ended, running, linked):
                    path = parent / (identifier + ".plist" if folder == "Preferences" else identifier)
                    if identifier == linked:
                        path.symlink_to(outside / "retain" if folder == "Preferences" else outside)
                    elif folder == "Preferences":
                        path.write_text("preferences")
                    else:
                        path.mkdir()
                        (path / "cache").touch()
            live_path = f"/private/tmp/fixture/{running}.app/Contents/MacOS/EbbDesktop\n"
            with patch.object(Path, "home", return_value=home), patch("subprocess.check_output", side_effect=[live_path, str(system_temp)]), \
                    patch("subprocess.run") as defaults, patch("sys.stderr"):
                remove_staged_app_data([ended, running, linked])
                defaults.assert_called_once_with(["/usr/bin/defaults", "delete", ended], capture_output=True, check=False)
            for folder, suffix in (("Caches", ""), ("HTTPStorages", ""), ("Preferences", ".plist")):
                self.assertFalse((library / folder / (ended + suffix)).exists())
                self.assertTrue((library / folder / (running + suffix)).exists())
                self.assertTrue((library / folder / (linked + suffix)).is_symlink())
            self.assertEqual((outside / "retain").read_text(), "original")
            self.assertFalse((system_temp / (ended + ".savedState")).exists())
            self.assertTrue((system_temp / (linked + ".savedState")).is_symlink())
            for identifier in (running, "com.doguyilmaz.ebb"):
                self.assertTrue((system_temp / (identifier + ".savedState") / "windows.plist").is_file())
