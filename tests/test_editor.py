import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

from vscode import editor


class EditorTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.lab = Path(temp.name)
        self.projects = self.lab / "labs"
        self.tools = self.lab / ".editor"
        for attr, value in [("LAB", self.lab), ("LABS", self.projects), ("EDITOR", self.tools)]:
            change = patch.object(editor, attr, value)
            change.start()
            self.addCleanup(change.stop)
        self.projects.mkdir()
        shutil.copytree(Path(__file__).resolve().parents[1] / "examples/hello_lab",
                        self.tools / "examples/hello_lab")

    def test_create_preserves_edits(self):
        editor.create("my_sensor")
        src = self.projects / "my_sensor/my_sensor.rs"
        self.assertIn('name: "my_sensor"', src.read_text())
        src.write_text("participant edits")
        with self.assertRaises(FileExistsError):
            editor.create("my_sensor")
        self.assertEqual(src.read_text(), "participant edits")
        for name in ("../escape", "a/b", "", "a;echo"):
            with self.assertRaises(SystemExit):
                editor.create(name)

    def test_graph_and_tasks(self):
        editor.create("my_sensor")
        for profile in editor.PROFILES:
            tree = self.lab / "build" / profile
            tree.mkdir(parents=True)
            (self.tools / profile).mkdir()
            graph = {"crates": [{"display_name": "rust_minimal", "cfg": [profile]}]}
            source = tree / "rust-project.json"
            source.write_text(json.dumps(graph))
            editor.index(profile)
            ws = editor.workspace(profile)
            target = Path(ws["settings"]["rust-analyzer.linkedProjects"][0])
            sample = json.loads(target.read_text())["crates"][-1]
            self.assertEqual(sample["cfg"], [profile])
            self.assertEqual(sample["display_name"], "my_sensor")
            self.assertEqual(json.loads(source.read_text()), graph)
            for task in ws["tasks"]["tasks"]:
                self.assertEqual(task["type"], "process")
                self.assertEqual(task["args"][2], profile)

    def test_clean_only_removes_built_modules(self):
        editor.create("my_sensor")
        project = self.projects / "my_sensor"
        (project / "saved.ko").touch()
        editor.module_task("clean", "debug", project)
        self.assertTrue((project / "saved.ko").exists())
        with self.assertRaises(SystemExit):
            editor.module_task("clean", "debug", self.lab)
