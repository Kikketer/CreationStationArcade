import os
import shutil
import subprocess
import tarfile
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UPDATER = ROOT / "install" / "arcade-usb-update.sh"
REMOVER = ROOT / "install" / "arcade-usb-remove.sh"
DISK_LOADER = ROOT / "install" / "arcade-disk-load.sh"
# Any ELF built for this machine passes the updater's ELF + arch checks.
HOST_ELF = shutil.which("true")


class DiskLoadTestCase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.run_dir = self.tmp / "run"
        (self.run_dir / "games" / "ControllerTest").mkdir(parents=True)
        self.disk = self.tmp / "disk"
        self.disk.mkdir()
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.conf = self.tmp / "arcade-usb-update.conf"
        self.conf.write_text(
            f'RUN_DIR="{self.run_dir}"\n'
            f'ARCADE_USER="{os.environ.get("USER", "pi")}"\n'
            f'ARCADE_USER_HOME="{self.home}"\n'
            f'FLOPPY_DEV="{self.disk}"\n'
        )
        self.pidfile = self.tmp / "game.pid"
        self.loading = self.tmp / "loading"
        self.env = dict(
            os.environ,
            ARCADE_USB_CONF=str(self.conf),
            ARCADE_LOG=str(self.tmp / "arcade.log"),
            ARCADE_LOCK_FILE=str(self.tmp / "lock"),
            ARCADE_GAME_PIDFILE=str(self.pidfile),
            ARCADE_LOADING_FILE=str(self.loading),
            ARCADE_USB_UPDATER=str(UPDATER),
        )

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write_game_tarball(self, name, mtime=None):
        src = self.tmp / f"build-{name}"
        src.mkdir(exist_ok=True)
        shutil.copy(HOST_ELF, src / "Game")
        shutil.copy(HOST_ELF, src / "libpxt.so")
        path = self.disk / f"{name}-x86-64.tar.gz"
        with tarfile.open(path, "w:gz") as tar:
            tar.add(src / "Game", "Game")
            tar.add(src / "libpxt.so", "libpxt.so")
        if mtime is not None:
            os.utime(path, (mtime, mtime))
        return path

    def run_script(self, *args):
        return subprocess.run(
            ["bash", *map(str, args)], env=self.env, capture_output=True, text=True
        )

    def active_game(self):
        return (self.run_dir / ".active-game").read_text().strip()

    def make_controller_test_valid(self):
        controller = self.run_dir / "games" / "ControllerTest"
        shutil.copy(HOST_ELF, controller / "Game")
        shutil.copy(HOST_ELF, controller / "libpxt.so")


class TestUsbUpdateCheck(DiskLoadTestCase):
    def test_empty_disk_has_nothing_new(self):
        self.assertEqual(self.run_script(UPDATER, "--check", self.disk).returncode, 1)

    def test_check_does_not_install(self):
        self.write_game_tarball("Floppy", mtime=1_700_000_000)
        self.assertEqual(self.run_script(UPDATER, "--check", self.disk).returncode, 0)
        self.assertFalse((self.run_dir / "games" / "Floppy").exists())

    def test_installed_game_is_not_new_until_disk_changes(self):
        tar = self.write_game_tarball("Floppy", mtime=1_700_000_000)
        self.assertEqual(self.run_script(UPDATER, self.disk).returncode, 0)
        self.assertEqual(self.active_game(), "Floppy")
        self.assertEqual(
            (self.run_dir / "games" / "Floppy" / ".usb-source-id").read_text().strip(),
            f"{tar.name}:{tar.stat().st_size}:1700000000",
        )
        self.assertEqual(self.run_script(UPDATER, "--check", self.disk).returncode, 1)

        os.utime(tar, (1_700_000_500, 1_700_000_500))
        self.assertEqual(self.run_script(UPDATER, "--check", self.disk).returncode, 0)

    def test_other_disk_game_is_new(self):
        self.write_game_tarball("First", mtime=1_700_000_000)
        self.run_script(UPDATER, self.disk)
        for f in self.disk.iterdir():
            f.unlink()
        self.write_game_tarball("Second", mtime=1_600_000_000)
        self.assertEqual(self.run_script(UPDATER, "--check", self.disk).returncode, 0)


class TestUsbRemoval(DiskLoadTestCase):
    def test_usb_game_is_recorded_as_volatile_and_removed_with_matching_source(self):
        self.make_controller_test_valid()
        self.write_game_tarball("StickGame", mtime=1_700_000_000)
        self.assertEqual(self.run_script(UPDATER, self.disk).returncode, 0)
        game_dir = self.run_dir / "games" / "StickGame"
        self.assertEqual((game_dir / ".usb-source-kind").read_text().strip(), "usb")
        self.assertEqual(self.active_game(), "StickGame")

        game = subprocess.Popen(["sleep", "60"])
        try:
            self.pidfile.write_text(str(game.pid))
            result = self.run_script(REMOVER, self.disk)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            for _ in range(50):
                if game.poll() is not None:
                    break
                time.sleep(0.1)
            self.assertIsNotNone(game.poll(), "running Game was not stopped")
        finally:
            game.kill()
            game.wait()

        self.assertFalse(game_dir.exists())
        self.assertEqual(self.active_game(), "ControllerTest")

    def test_exact_source_key_removes_game(self):
        self.make_controller_test_valid()
        self.write_game_tarball("StickGame", mtime=1_700_000_000)
        self.run_script(UPDATER, self.disk)
        key = (self.run_dir / "games" / "StickGame" / ".usb-source-device-key").read_text().strip()
        self.assertEqual(self.run_script(REMOVER, "--key", key).returncode, 0)
        self.assertFalse((self.run_dir / "games" / "StickGame").exists())
        self.assertEqual(self.active_game(), "ControllerTest")

    def test_remove_event_from_other_media_does_not_unload(self):
        self.write_game_tarball("StickGame", mtime=1_700_000_000)
        self.run_script(UPDATER, self.disk)
        other = self.tmp / "other-media"
        other.mkdir()
        self.assertEqual(self.run_script(REMOVER, other).returncode, 0)
        self.assertTrue((self.run_dir / "games" / "StickGame").exists())
        self.assertEqual(self.active_game(), "StickGame")

    def test_floppy_game_survives_media_removal(self):
        self.write_game_tarball("FloppyGame", mtime=1_700_000_000)
        env = dict(self.env, ARCADE_SOURCE_KIND="floppy")
        result = subprocess.run(
            ["bash", str(UPDATER), str(self.disk)], env=env, capture_output=True, text=True
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        game_dir = self.run_dir / "games" / "FloppyGame"
        self.assertEqual((game_dir / ".usb-source-kind").read_text().strip(), "floppy")

        self.assertEqual(self.run_script(REMOVER, self.disk).returncode, 0)
        self.assertTrue(game_dir.exists())
        self.assertEqual(self.active_game(), "FloppyGame")

    def test_manual_game_is_not_unloaded(self):
        self.make_controller_test_valid()
        manual = self.run_dir / "games" / "ManualGame"
        manual.mkdir()
        shutil.copy(HOST_ELF, manual / "Game")
        shutil.copy(HOST_ELF, manual / "libpxt.so")
        (self.run_dir / ".active-game").write_text("ManualGame\n")

        self.assertEqual(self.run_script(REMOVER, self.disk).returncode, 0)
        self.assertTrue(manual.exists())
        self.assertEqual(self.active_game(), "ManualGame")

    def test_inactive_usb_copy_is_removed_while_manual_game_stays_active(self):
        self.write_game_tarball("StickGame", mtime=1_700_000_000)
        self.run_script(UPDATER, self.disk)
        manual = self.run_dir / "games" / "ManualGame"
        manual.mkdir()
        shutil.copy(HOST_ELF, manual / "Game")
        shutil.copy(HOST_ELF, manual / "libpxt.so")
        (self.run_dir / ".active-game").write_text("ManualGame\n")

        self.assertEqual(self.run_script(REMOVER, self.disk).returncode, 0)
        self.assertFalse((self.run_dir / "games" / "StickGame").exists())
        self.assertTrue(manual.exists())
        self.assertEqual(self.active_game(), "ManualGame")


class TestDiskLoad(DiskLoadTestCase):
    def test_no_drive_means_normal_reset(self):
        self.conf.write_text(self.conf.read_text().replace(f'FLOPPY_DEV="{self.disk}"', 'FLOPPY_DEV="/nonexistent/fd"'))
        self.assertEqual(self.run_script(DISK_LOADER).returncode, 1)

    def test_empty_disk_means_normal_reset(self):
        self.assertEqual(self.run_script(DISK_LOADER).returncode, 1)

    def test_new_game_stops_running_game_and_installs(self):
        self.write_game_tarball("Floppy", mtime=1_700_000_000)
        game = subprocess.Popen(["sleep", "60"])
        try:
            self.pidfile.write_text(str(game.pid))
            result = self.run_script(DISK_LOADER)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            for _ in range(50):
                if game.poll() is not None:
                    break
                time.sleep(0.1)
            self.assertIsNotNone(game.poll(), "running Game was not stopped")
        finally:
            game.kill()
            game.wait()
        self.assertEqual(self.active_game(), "Floppy")
        self.assertTrue((self.run_dir / "games" / "Floppy" / "Game").exists())
        self.assertFalse(self.loading.exists())

        # Same disk again: plain reset.
        self.assertEqual(self.run_script(DISK_LOADER).returncode, 1)


class TestLauncherBootCleanup(DiskLoadTestCase):
    def make_installed_game(self, name, kind=None, key="usb-serial:STICK123"):
        game_dir = self.run_dir / "games" / name
        game_dir.mkdir()
        shutil.copy(HOST_ELF, game_dir / "Game")
        shutil.copy(HOST_ELF, game_dir / "libpxt.so")
        if kind:
            (game_dir / ".usb-source-kind").write_text(f"{kind}\n")
            (game_dir / ".usb-source-device-key").write_text(f"{key}\n")
        return game_dir

    def run_boot_cleanup(self, udev_db=""):
        text = (ROOT / "launcher.sh").read_text()
        marker = "cleanup_boot_cartridges\n\nGAME_NAME="
        self.assertIn(marker, text)
        text = text.replace(marker, "cleanup_boot_cartridges\nexit 0\n\nGAME_NAME=", 1)
        launcher = self.run_dir / "launcher.sh"
        launcher.write_text(text)
        launcher.chmod(0o755)

        bindir = self.tmp / "bin"
        bindir.mkdir(exist_ok=True)
        dbfile = self.tmp / "udev-db"
        dbfile.write_text(udev_db)
        udevadm = bindir / "udevadm"
        udevadm.write_text(
            "#!/bin/sh\n"
            "if [ \"$1\" = settle ]; then exit 0; fi\n"
            "if [ \"$1\" = info ] && [ \"$2\" = \"--export-db\" ]; then cat \"$MOCK_UDEV_DB\"; exit 0; fi\n"
            "exit 0\n"
        )
        udevadm.chmod(0o755)
        env = dict(self.env, PATH=f"{bindir}:{os.environ['PATH']}", MOCK_UDEV_DB=str(dbfile))
        return subprocess.run(["bash", str(launcher)], env=env, capture_output=True, text=True, cwd=self.run_dir)

    def test_floppy_game_is_unloaded_at_boot(self):
        self.make_controller_test_valid()
        floppy = self.make_installed_game("FloppyGame", kind="floppy")
        (self.run_dir / ".active-game").write_text("FloppyGame\n")

        result = self.run_boot_cleanup()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(floppy.exists())
        self.assertEqual(self.active_game(), "ControllerTest")

    def test_usb_game_with_missing_source_is_unloaded_at_boot(self):
        self.make_controller_test_valid()
        usb = self.make_installed_game("StickGame", kind="usb")
        (self.run_dir / ".active-game").write_text("StickGame\n")

        result = self.run_boot_cleanup()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(usb.exists())
        self.assertEqual(self.active_game(), "ControllerTest")

    def test_usb_game_with_present_source_survives_boot(self):
        self.make_controller_test_valid()
        usb = self.make_installed_game("StickGame", kind="usb")
        (self.run_dir / ".active-game").write_text("StickGame\n")

        result = self.run_boot_cleanup("E: ID_SERIAL=STICK123\n")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(usb.exists())
        self.assertEqual(self.active_game(), "StickGame")

    def test_manual_game_survives_boot_cleanup(self):
        self.make_controller_test_valid()
        manual = self.make_installed_game("ManualGame")
        (self.run_dir / ".active-game").write_text("ManualGame\n")

        result = self.run_boot_cleanup()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(manual.exists())
        self.assertEqual(self.active_game(), "ManualGame")


if __name__ == "__main__":
    unittest.main()
