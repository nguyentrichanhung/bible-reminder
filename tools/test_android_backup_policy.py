import sys
import unittest
from pathlib import Path
from xml.etree import ElementTree as ET

APP = Path(__file__).resolve().parents[1] / 'app/android/app/src/main'
ANDROID = '{http://schemas.android.com/apk/res/android}'
DOMAINS = {'root', 'file', 'database', 'sharedpref', 'external',
           'device_root', 'device_file', 'device_database', 'device_sharedpref'}

# Supply a merged manifest to check the packaged policy instead of the source.
manifest = Path(sys.argv.pop(1)) if len(sys.argv) > 1 else APP / 'AndroidManifest.xml'


def read_xml(path: Path) -> ET.Element:
    text = path.read_text(encoding='utf-8')
    if '<!DOCTYPE' in text:
        raise ValueError(f'Unexpected DOCTYPE in {path}')
    return ET.XML(text)


class AndroidBackupPolicyTest(unittest.TestCase):
    def test_application_excludes_cloud_backup_and_device_transfer(self):
        # Only local repository/build artifacts are passed to this test.
        application = read_xml(manifest).find('application')
        if application is None:
            self.fail('Expected an application element')
        self.assertEqual(application.get(ANDROID + 'allowBackup'), 'false')
        for attribute, expected_tag, sections in [
            ('fullBackupContent', 'full-backup-content', ('.',)),
            ('dataExtractionRules', 'data-extraction-rules', ('cloud-backup', 'device-transfer')),
        ]:
            resource = application.get(ANDROID + attribute)
            if resource is None:
                self.fail(f'Missing {attribute}')
            self.assertTrue(resource.startswith('@xml/'), attribute)
            root = read_xml(APP / 'res/xml' / (resource[5:] + '.xml'))
            self.assertEqual(root.tag, expected_tag)
            for section in sections:
                policy = root.find(section)
                if policy is None:
                    self.fail(f'Missing {section}')
                self.assertEqual({rule.get('domain') for rule in policy.findall('exclude')
                                  if rule.get('path') == '.'}, DOMAINS, section)
                self.assertIsNone(policy.find('include'), section)


if __name__ == '__main__':
    unittest.main()
