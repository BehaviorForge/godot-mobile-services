import io
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT/'example/addons/mobile_services'

class BuildTest(unittest.TestCase):
    def test_registration_matches_classes(self):
        for name in ('MobileServices','BFGoogleServices'):
            with self.subTest(name=name), zipfile.ZipFile(ADDON/(name+'.aar')) as aar:
                node = ET.fromstring(aar.read('AndroidManifest.xml')).find('application/meta-data')
                ns = '{http://schemas.android.com/apk/res/android}'
                self.assertEqual('org.godotengine.plugin.v2.'+name,node.attrib[ns+'name'])
                cls = node.attrib[ns+'value'].replace('.','/')+'.class'
                with zipfile.ZipFile(io.BytesIO(aar.read('classes.jar'))) as jar:
                    self.assertIn(cls,jar.namelist())
                    for entry in jar.namelist():
                        if entry.endswith('.class'):
                            self.assertTrue(entry.startswith('org/behaviorforge/mobile/'))
                self.assertIn('proguard.txt',aar.namelist())

    def test_collection_disabled(self):
        with zipfile.ZipFile(ADDON/'BFGoogleServices.aar') as aar:
            ns = '{http://schemas.android.com/apk/res/android}'
            nodes = ET.fromstring(aar.read('AndroidManifest.xml')).findall('application/meta-data')
            settings = {n.attrib[ns+'name']:n.attrib[ns+'value'] for n in nodes}
            for service in ('analytics','crashlytics'):
                self.assertEqual('false',settings['firebase_'+service+'_collection_enabled'])

    def test_exported_dependencies_match_lock(self):
        plugin = (ADDON/'plugin.gd').read_text()
        pinned = dict(line.split() for line in (ROOT/'android/google/dependencies.lock').read_text().splitlines())
        deps = re.findall(r'"(com[.]\S+?:[^"]+?)"',plugin)
        self.assertEqual(len(deps),4)
        for dep in deps:
            self.assertRegex(pinned[dep],r'^[a-f0-9]{64}$')

    def test_workflow_boundaries(self):
        text = (ROOT/'.github/workflows/build.yml').read_text()
        self.assertNotIn('pull_request_target',text)
        self.assertEqual(text.count('contents: write'),1)
        for action in re.findall(r'uses: (\S+)',text):
            self.assertRegex(action, r'^actions/[a-z-]+@[0-9a-f]{40}$')
        self.assertNotIn('checkout@',text.split('  publish:')[-1])
