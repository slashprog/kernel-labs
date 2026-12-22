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

    @patch.dict("os.environ", {}, clear=True)
    @patch("os.geteuid", return_value=1000)
    @patch("os.access", return_value=True)
    def test_prepare_native_image_and_preserve_settings(self, *_):
        tree = self.lab / "build/debug"
        for arch, image in (("x86_64", "arch/x86/boot/bzImage"), ("aarch64", "arch/arm64/boot/Image")):
            with patch("platform.machine", return_value=arch), patch.object(editor, "index"):
                with self.assertRaisesRegex(SystemExit, "Prepare the profile"):
                    editor.main("prepare", "debug")
                for file in (image, "Module.symvers", "samples/rust/rust_minimal.ko"):
                    (tree / file).parent.mkdir(parents=True, exist_ok=True)
                    (tree / file).write_text("fixture")
                editor.main("prepare", "debug")
                path = self.tools / "KernelLab-debug.code-workspace"
                path.write_text('// participant settings\n{}')
                editor.main("prepare", "debug")
                self.assertEqual(path.read_text(), '// participant settings\n{}')

    def test_verifier_rejects_redirected_tasks_and_analyzer(self):
        from vscode import verify
        path = self.tools / "KernelLab-debug.code-workspace"
        config = editor.workspace("debug")
        tasks = config["tasks"]["tasks"]
        tasks.insert(0, {"label": "Participant task", "type": "shell"})
        with patch.multiple(verify, LAB=self.lab, EDITOR=self.tools):
            path.write_text(json.dumps(config))
            self.assertIn("clean", verify.checked_tasks(path, "debug"))
            clean = next(t for t in tasks if "clean" in t.get("args", []))
            clean["args"][-1] = str(self.projects / "hello_lab")
            path.write_text(json.dumps(config))
            with self.assertRaisesRegex(RuntimeError, "clean"):
                verify.checked_tasks(path, "debug")
            clean["args"][-1] = "${fileDirname}"
            config["settings"]["rust-analyzer.server.path"] = "/other/server"
            path.write_text(json.dumps(config))
            with self.assertRaisesRegex(RuntimeError, "analyzer"):
                verify.checked_tasks(path, "debug")
