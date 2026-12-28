"""Turns Godot's plain Android export into a Quest APK.

usage: quest_apk.py exported.apk original.apk debug.keystore out.apk

Adds the headset declarations to the manifest and the OpenXR loader (taken from the original game),
then aligns and signs. Needs: pip install pyaxml lxml; zipalign and apksigner on the PATH.
"""
import os, subprocess, sys, tempfile, zipfile
import pyaxml
from lxml import etree

raw, original, keystore, out = sys.argv[1:]
A = '{http://schemas.android.com/apk/res/android}'
LOADER = 'lib/arm64-v8a/libopenxr_loader.so'

def add(parent, tag, index=None, **attributes):
    e = etree.Element(tag)
    for k, v in attributes.items():
        e.set(A + k, v)
    parent.insert(len(parent) if index is None else index, e)
    return e

def patch(data):
    axml, _ = pyaxml.AXML.from_axml(data)
    root = axml.to_xml()
    app = root.find('application')
    root.find('uses-sdk').set(A + 'minSdkVersion', '29')
    at = list(root).index(app)
    add(root, 'uses-feature', at, name='android.hardware.vr.headtracking', required='true', version='1')
    add(root, 'uses-permission', at, name='org.khronos.openxr.permission.OPENXR')
    add(root, 'uses-permission', at, name='org.khronos.openxr.permission.OPENXR_SYSTEM')
    queries = root.find('queries')
    if queries is None:
        queries = add(root, 'queries', at)
    add(queries, 'provider', authorities='org.khronos.openxr.runtime_broker;org.khronos.openxr.system_runtime_broker')
    for service in ('OpenXRRuntimeService', 'OpenXRApiLayerService'):
        add(add(queries, 'intent'), 'action', name='org.khronos.openxr.' + service)
    # Start the game activity directly, marked as VR, the way the original game does.
    app.remove(app.find('activity-alias'))
    game = next(a for a in app.findall('activity') if a.get(A + 'name') == 'com.godot.game.GodotApp')
    game.set(A + 'exported', 'true')
    launch = add(game, 'intent-filter')
    add(launch, 'action', name='android.intent.action.MAIN')
    for category in ('android.intent.category.LAUNCHER', 'com.oculus.intent.category.VR',
                     'org.khronos.openxr.intent.category.IMMERSIVE_HMD'):
        add(launch, 'category', name=category)
    add(game, 'meta-data', name='com.oculus.vr.focusaware', value='true')
    add(app, 'meta-data', name='com.oculus.supportedDevices', value='quest|quest2|cambria|eureka|quest3s')
    # Godot's exporter gives both providers the same name.
    package = root.get('package')
    for p in app.findall('provider'):
        if p.get(A + 'name') == 'androidx.startup.InitializationProvider':
            p.set(A + 'authorities', package + '.androidx-startup')
    made = pyaxml.AXML()
    made.from_xml(root)
    return made.pack()

with tempfile.TemporaryDirectory() as tmp:
    loose, aligned = os.path.join(tmp, 'a.apk'), os.path.join(tmp, 'b.apk')
    with zipfile.ZipFile(raw) as src, zipfile.ZipFile(original) as old, zipfile.ZipFile(loose, 'w') as dst:
        for item in src.infolist():
            data = src.read(item)
            if item.filename == 'AndroidManifest.xml':
                data = patch(data)
            dst.writestr(item, data, compress_type=item.compress_type)
        dst.writestr(LOADER, old.read(LOADER), compress_type=zipfile.ZIP_DEFLATED)
    subprocess.check_call(['zipalign', '-f', '-p', '4', loose, aligned])
    subprocess.check_call(['apksigner', 'sign', '--ks', keystore, '--ks-pass', 'pass:android',
                           '--min-sdk-version', '29', '--v2-signing-enabled', 'true', '--out', out, aligned])
