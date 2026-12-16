"""Regression tests for tools/check_apk_network.py (no SDK needed)."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
from check_apk_network import PolicyError, check_policy, manifest_reference, xml_path


MANIFEST = '''N: android=http://schemas.android.com/apk/res/android (line=2)
  E: manifest (line=2)
      E: application (line=6)
        A: http://schemas.android.com/apk/res/android:usesCleartextTraffic(0x010104ec)=false
        A: http://schemas.android.com/apk/res/android:networkSecurityConfig(0x01010527)=@0x7f010002
'''
TABLE = '''Binary APK
Package name=com.example id=7f
  type xml id=01 entryCount=2
    resource 0x7f010001 xml/unrelated
      () (file) res/xml/unrelated.xml type=XML
    resource 0x7f010002 xml/fukong_network_security_config
      () (file) res/xml/fukong_network_security_config.xml type=XML
'''
POLICY = '''E: network-security-config (line=1)
    E: base-config (line=2)
      A: cleartextTrafficPermitted=false
    E: domain-config (line=3)
      A: cleartextTrafficPermitted=true
        E: domain (line=4)
          A: includeSubdomains=false
            T: 'localhost'
        E: domain (line=5)
            T: '127.0.0.1'
        E: domain (line=6)
            T: '10.0.2.2'
'''


class ApkNetworkTests(unittest.TestCase):
    def test_reference_and_actual_path(self):
        ref = manifest_reference(MANIFEST)
        self.assertEqual(xml_path(TABLE, ref), 'res/xml/fukong_network_security_config.xml')
        # A resource optimizer can shorten the path without changing the ID or its name.
        self.assertEqual(xml_path(TABLE.replace('res/xml/fukong_network_security_config', 'res/a'), ref),
                         'res/a.xml')

    def test_wrong_reference_even_with_correct_file_in_apk(self):
        for id_ in ('7f010001', '7f010099'):
            with self.subTest(id_=id_), self.assertRaises(PolicyError):
                xml_path(TABLE, manifest_reference(MANIFEST.replace('7f010002', id_)))

    def test_reject_qualified_alternatives(self):
        variant = '(v28) (file) res/xml-v28/override.xml type=XML'
        for table in (TABLE + '      ' + variant, TABLE.replace('() (file)', '(v28) (file)')):
            with self.subTest(table=table), self.assertRaises(PolicyError):
                xml_path(table, manifest_reference(MANIFEST))

    def test_manifest_flag_must_be_on_application(self):
        for broken in (MANIFEST.replace('=false', '=true'),
                       MANIFEST.replace('E: application', 'E: activity'),
                       MANIFEST.replace('0x010104ec', '0x7f0104ec'),
                       MANIFEST.replace('        A:', '          E: activity\n            A:', 1)):
            with self.subTest(broken=broken), self.assertRaises(PolicyError):
                manifest_reference(broken)

    def test_defaults_and_private_additions(self):
        check_policy(POLICY)
        for host in ('10.12.3.4', '172.16.0.1', '172.31.255.254', '192.168.20.7'):
            with self.subTest(host=host):
                check_policy(POLICY + f"        E: domain (line=7)\n            T: '{host}'\n")

    def test_reject_suffix_nonprivate_and_noncanonical(self):
        for host in ('*.localhost', 'x.localhost', 'localhost.', '127.0.0.2', '169.254.1.2',
                     '172.32.1.2', '172.15.1.2', '192.168.1.03', '10.0.2.0/24', '::1', '8.8.8.8'):
            with self.subTest(host=host), self.assertRaises(PolicyError):
                check_policy(POLICY + f"        E: domain (line=7)\n            T: '{host}'\n")

    def test_reject_wider_or_ambiguous_policy(self):
        for broken in (POLICY.replace('includeSubdomains=false', 'includeSubdomains=true'),
                       POLICY.replace('Permitted=false', 'Permitted=true'),
                       POLICY.replace('      A: cleartextTrafficPermitted=true\n', ''),
                       POLICY.replace("'10.0.2.2'", "'10.1.2.3'"),
                       POLICY + '    E: debug-overrides (line=7)',
                       POLICY + '        E: domain-config (line=7)',
                       POLICY + '    E: trust-anchors (line=7)'):
            with self.subTest(broken=broken), self.assertRaises(PolicyError):
                check_policy(broken)


if __name__ == '__main__':
    unittest.main()
