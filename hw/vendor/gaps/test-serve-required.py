#!/usr/bin/env python3
"""test-serve-required.py - two false positives, one test each, plus the guard.

Run it:

    python3 hw/vendor/gaps/test-serve-required.py

No image and no extracted tree is needed: each test builds a small fake system
tree in a temporary directory.
"""

import importlib.util
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, filename):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, filename))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


serve = _load("serve_required", "serve-required.py")
vm = serve.vm

COMPOSER = "android.hardware.graphics.composer"
TOKEN = "android.hidl.token"
MANAGER = "android.hidl.manager"
REFUSAL = (b"Not registering android.hidl.token service because it is no longer "
           b"supported")


class Base(unittest.TestCase):
    def tree(self, files):
        root = tempfile.mkdtemp(prefix="test-serve-")
        self.addCleanup(shutil.rmtree, root, True)
        for rel, data in files.items():
            path = os.path.join(root, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as fh:
                fh.write(data)
        return root

    def facts(self, system_files):
        return serve.Facts(framework_root=self.tree(system_files))

    def composer_vr(self):
        return vm.Entry(vm.HIDL, COMPOSER, [(2, 1, 1)], "IComposer", "vr")

    def composer_default(self):
        """The vendor declares /default, never /vr: same name, other instance."""
        return vm.Entry(vm.HIDL, COMPOSER, [(2, 4, 4)], "IComposer", "default")


class ComposerTest(Base):
    def test_crash_log_that_only_names_the_package_is_not_a_client(self):
        """aee_aed holds the package name, the interface and the method name.

        It is still not a client: the code ignores it by name, with the reason.
        """
        facts = self.facts({
            "system_ext/bin/aee_aed": b"\0".join([
                COMPOSER.encode(), b"IComposer", b"getHwComposer"]),
        })
        self.assertIsNone(facts.implementation(self.composer_vr()))
        plan = serve.decide(self.composer_vr(), [], facts, [self.composer_default()])
        self.assertEqual(plan["action"], serve.REMOVE)

    def test_the_display_compositor_is_a_client_not_a_server(self):
        """surfaceflinger carries the package, the interface and the method.

        It calls getHwComposer; it does not serve the composer HAL. The reason
        is in IGNORED_BINARIES, next to the name.
        """
        facts = self.facts({
            "system/bin/surfaceflinger": COMPOSER.encode()
            + b"\0IComposer\0getHwComposer\0AServiceManager_addService",
        })
        self.assertIsNone(facts.implementation(self.composer_vr()))
        self.assertEqual(serve.decide(self.composer_vr(), [], facts,
                                      [self.composer_default()])["action"],
                         serve.REMOVE)

    def test_package_name_alone_is_not_a_client(self):
        """The plain string mention used to be enough. It is not any more."""
        facts = self.facts({
            "system_ext/bin/crash-log": COMPOSER.encode() + b" and nothing else",
        })
        self.assertIsNone(facts.implementation(self.composer_vr()))
        self.assertEqual(serve.decide(self.composer_vr(), [], facts,
                                      [self.composer_default()])["action"],
                         serve.REMOVE)

    def test_interface_without_a_method_is_not_a_client(self):
        facts = self.facts({
            "system_ext/bin/composer-names": COMPOSER.encode() + b"\0IComposer",
        })
        self.assertIsNone(facts.implementation(self.composer_vr()))

    def test_a_real_client_carries_the_method(self):
        facts = self.facts({
            "system_ext/bin/hwc3-client": COMPOSER.encode()
            + b"\0IComposer\0getHwComposer",
        })
        self.assertEqual(facts.implementation(self.composer_vr()),
                         "system_ext/bin/hwc3-client")
        plan = serve.decide(self.composer_vr(), [], facts, [self.composer_default()])
        self.assertEqual(plan["action"], serve.SERVE)

    def test_the_vendor_instance_is_still_the_reason_to_remove(self):
        """With no client at all, the decision names the instance the vendor has."""
        plan = serve.decide(self.composer_vr(), [], self.facts({}),
                            [self.composer_default()])
        self.assertEqual(plan["action"], serve.REMOVE)
        self.assertIn("default", plan["detail"])


class TokenTest(Base):
    def token(self):
        return vm.Entry(vm.HIDL, TOKEN, [(1, 0, 0)], "ITokenManager", "default")

    def offered(self):
        """The vivo manifest does declare the token: this offer used to win."""
        return vm.Entry(vm.HIDL, TOKEN, [(1, 0, 0)], "ITokenManager", "default",
                        source="manifest.xml")

    def test_refusal_beats_the_manifest_offer(self):
        facts = self.facts({
            "system_ext/bin/hwservicemanager": b"\0" + REFUSAL + b"\0",
        })
        self.assertEqual(facts.refusal(self.token()),
                         "system_ext/bin/hwservicemanager")
        self.assertTrue(vm.satisfies(self.token(), self.offered()))
        plan = serve.decide(self.token(), [self.offered()], facts)
        self.assertEqual(plan["action"], serve.REMOVE)
        self.assertIn("refuse", plan["detail"])

    def test_without_the_refusal_the_offer_still_serves(self):
        """The guard: the same offer, no refusing binary, is served."""
        plan = serve.decide(self.token(), [self.offered()],
                            self.facts({"system_ext/bin/other": b"nothing"}))
        self.assertEqual(plan["action"], serve.SERVE)


class ManagerTest(Base):
    def test_manager_keeps_the_version_rewrite(self):
        """Left as it is on purpose: the matrix would ask 1.0, vivo serves 1.2."""
        entry = vm.Entry(vm.HIDL, MANAGER, [(1, 0, 0)], "IServiceManager", "default")
        offer = vm.Entry(vm.HIDL, MANAGER, [(1, 2, 2)], "IServiceManager", "default",
                         source="manifest.xml")
        plan = serve.decide(entry, [offer], self.facts({}))
        self.assertEqual(plan["action"], serve.REPLACE)
        self.assertEqual(plan["new_version"], "1.2")


if __name__ == "__main__":
    unittest.main(verbosity=2)
