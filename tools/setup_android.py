#!/usr/bin/env python3
"""
Patches a freshly generated Flutter project so Arthiq can be built and released.

Run from the Flutter project root (the folder that contains android/):

    python tools/setup_android.py

What it does (safe to run more than once):
  1. Replaces MainActivity.kt with Arthiq's SMS bridge, keeping your package name.
  2. Adds the READ_SMS permission and the app label "Arthiq" to the manifest.
  3. Turns off Android auto-backup so private data is never copied to the cloud.
  4. Installs the launcher icons (android_patch/res).
  5. Adds release signing: if android/key.properties exists the release build is
     signed with it, otherwise it falls back to the debug key.

Set ARTHIQ_REQUIRE_SIGNING=1 to make the script fail if signing cannot be wired up.
"""
import os
import pathlib
import re
import shutil
import sys

root = pathlib.Path.cwd()
android = root / "android"
app = android / "app"
kotlin_dir = app / "src" / "main" / "kotlin"
manifest = app / "src" / "main" / "AndroidManifest.xml"
res_dst = app / "src" / "main" / "res"
patch = root / "android_patch"
MARK = "arthiq-signing"

if not kotlin_dir.exists() or not manifest.exists():
    sys.exit("android/ not found. Run this from the Flutter project root after `flutter create`.")
if not (patch / "MainActivity.kt").exists():
    sys.exit("android_patch/MainActivity.kt is missing. Copy it from the Arthiq project.")


# 1. SMS bridge ---------------------------------------------------------------
activities = list(kotlin_dir.rglob("MainActivity.kt"))
if not activities:
    sys.exit("No MainActivity.kt found. Was the project created with Kotlin (the default)?")
target = activities[0]
m = re.search(r"^\s*package\s+([\w.]+)", target.read_text(encoding="utf-8"), re.M)
if not m:
    sys.exit("Could not read the package name from " + str(target))
package = m.group(1)
target.write_text(
    (patch / "MainActivity.kt").read_text(encoding="utf-8").replace("__PKG__", package),
    encoding="utf-8",
)
print("Wrote", target.relative_to(root), "(package " + package + ")")

# 2 + 3. Manifest -------------------------------------------------------------
xml = manifest.read_text(encoding="utf-8")
if os.environ.get("ARTHIQ_SMS", "0").lower() not in ("1", "true"):
    # SMS reading is off by default: Play Protect blocks side-loaded apps that ask for it.
    xml = re.sub(
        r'[ \t]*<uses-permission android:name="android.permission.READ_SMS"\s*/>[ \t]*\n?',
        "",
        xml,
    )
    print("SMS reading is OFF (READ_SMS removed). For a Google Play build set ARTHIQ_SMS=1.")
elif "android.permission.READ_SMS" not in xml:
    xml = xml.replace(
        "<application",
        '<uses-permission android:name="android.permission.READ_SMS"/>\n    <application',
        1,
    )
    print("Added READ_SMS permission")
else:
    print("READ_SMS permission already present")

for perm in ("android.permission.INTERNET", "android.permission.USE_BIOMETRIC",
             "android.permission.REQUEST_INSTALL_PACKAGES",
             "android.permission.POST_NOTIFICATIONS",
             "android.permission.RECEIVE_BOOT_COMPLETED"):
    if perm not in xml:
        xml = xml.replace(
            "<application",
            '<uses-permission android:name="' + perm + '"/>\n    <application',
            1,
        )
        print("Added", perm)

widget_src = patch / "ArthiqWidgetProvider.kt"
if widget_src.exists():
    (target.parent / "ArthiqWidgetProvider.kt").write_text(
        widget_src.read_text(encoding="utf-8").replace("__PKG__", package),
        encoding="utf-8",
    )
    if "ArthiqWidgetProvider" not in xml:
        receiver = (
            '    <receiver android:name="' + package + '.ArthiqWidgetProvider" android:exported="false">\n'
            '            <intent-filter>\n'
            '                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>\n'
            '            </intent-filter>\n'
            '            <meta-data android:name="android.appwidget.provider" '
            'android:resource="@xml/arthiq_widget_info"/>\n'
            '        </receiver>\n    '
        )
        xml = xml.replace("</application>", receiver + "</application>", 1)
        print("Added home-screen widget")

# Quick add and Budget progress widgets (plain Kotlin and RemoteViews).
widgets_src = patch / "ArthiqWidgets.kt"
if widgets_src.exists():
    (target.parent / "ArthiqWidgets.kt").write_text(
        widgets_src.read_text(encoding="utf-8").replace("__PKG__", package),
        encoding="utf-8",
    )
    for cls, info, label in (
        ("ArthiqQuickWidget", "arthiq_quick_widget_info", "Arthiq quick add"),
        ("ArthiqBudgetWidget", "arthiq_budget_widget_info", "Arthiq budgets"),
    ):
        if cls not in xml:
            rcv = (
                '    <receiver android:name="' + package + '.' + cls + '" '
                'android:exported="false" android:label="' + label + '">\n'
                '            <intent-filter>\n'
                '                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>\n'
                '            </intent-filter>\n'
                '            <meta-data android:name="android.appwidget.provider" '
                'android:resource="@xml/' + info + '"/>\n'
                '        </receiver>\n    '
            )
            xml = xml.replace("</application>", rcv + "</application>", 1)
            print("Added widget:", label)

# Daily update check + notification (plain Kotlin, no extra packages).
updates_src = patch / "ArthiqUpdates.kt"
if updates_src.exists():
    (target.parent / "ArthiqUpdates.kt").write_text(
        updates_src.read_text(encoding="utf-8").replace("__PKG__", package),
        encoding="utf-8",
    )
    if "UpdateReceiver" not in xml:
        receivers = (
            '    <receiver android:name="' + package + '.UpdateReceiver" android:exported="false"/>\n'
            '        <receiver android:name="' + package + '.UpdateBootReceiver" android:exported="true">\n'
            '            <intent-filter>\n'
            '                <action android:name="android.intent.action.BOOT_COMPLETED"/>\n'
            '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>\n'
            '            </intent-filter>\n'
            '        </receiver>\n    '
        )
        xml = xml.replace("</application>", receivers + "</application>", 1)
        print("Added update notification receivers")

if "arthiq_file_paths" not in xml:
    provider = (
        '    <provider android:name="androidx.core.content.FileProvider"\n'
        '            android:authorities="${applicationId}.fileprovider"\n'
        '            android:exported="false" android:grantUriPermissions="true">\n'
        '            <meta-data android:name="android.support.FILE_PROVIDER_PATHS"\n'
        '                android:resource="@xml/arthiq_file_paths"/>\n'
        '        </provider>\n    '
    )
    xml = xml.replace("</application>", provider + "</application>", 1)
    print("Added update installer provider")

xml = re.sub(r'android:label="[^"]*"', 'android:label="Arthiq"', xml, count=1)
if "android:allowBackup" not in xml:
    xml = xml.replace("<application", '<application\n        android:allowBackup="false"', 1)
    print("Turned off Android auto-backup")
manifest.write_text(xml, encoding="utf-8")
print("Set app label to Arthiq")

# 4. Icons --------------------------------------------------------------------
if (patch / "res").exists():
    for src in (patch / "res").rglob("*"):
        if src.is_file():
            dst = res_dst / src.relative_to(patch / "res")
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, dst)
    print("Installed launcher icons")
else:
    print("No android_patch/res found. Run: python tools/make_icons.py")


# 5. Release signing ----------------------------------------------------------
def patch_signing():
    kts = app / "build.gradle.kts"
    groovy = app / "build.gradle"
    if kts.exists():
        path, is_kts = kts, True
    elif groovy.exists():
        path, is_kts = groovy, False
    else:
        return "no app/build.gradle(.kts) found"

    text = path.read_text(encoding="utf-8")
    if MARK in text:
        return None  # already patched

    if is_kts:
        loader = (
            f"// {MARK}\n"
            "val keystoreProperties = Properties()\n"
            'val keystorePropertiesFile = rootProject.file("key.properties")\n'
            "if (keystorePropertiesFile.exists()) {\n"
            "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n"
            "}\n\n"
        )
        signing = (
            "    signingConfigs {\n"
            '        create("release") {\n'
            '            keyAlias = keystoreProperties["keyAlias"] as String?\n'
            '            keyPassword = keystoreProperties["keyPassword"] as String?\n'
            '            storeFile = (keystoreProperties["storeFile"] as String?)?.let { file(it) }\n'
            '            storePassword = keystoreProperties["storePassword"] as String?\n'
            "        }\n"
            "    }\n\n"
        )
        use_re = re.compile(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)')
        use_new = (
            'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") '
            'else signingConfigs.getByName("debug")'
        )
    else:
        loader = (
            f"// {MARK}\n"
            "def keystoreProperties = new Properties()\n"
            "def keystorePropertiesFile = rootProject.file('key.properties')\n"
            "if (keystorePropertiesFile.exists()) {\n"
            "    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n"
            "}\n\n"
        )
        signing = (
            "    signingConfigs {\n"
            "        release {\n"
            "            keyAlias keystoreProperties['keyAlias']\n"
            "            keyPassword keystoreProperties['keyPassword']\n"
            "            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null\n"
            "            storePassword keystoreProperties['storePassword']\n"
            "        }\n"
            "    }\n\n"
        )
        use_re = re.compile(r"signingConfig\s*=?\s*signingConfigs\.debug")
        use_new = "signingConfig = keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug"

    android_re = re.compile(r"^android\s*\{", re.M)
    types_re = re.compile(r"^(\s*)buildTypes\s*\{", re.M)
    if not (android_re.search(text) and types_re.search(text) and use_re.search(text)):
        return "unexpected build file layout (android {, buildTypes { or the signingConfig line is missing)"

    text = android_re.sub(lambda mm: loader + mm.group(0), text, count=1)
    text = types_re.sub(lambda mm: signing + mm.group(0), text, count=1)
    text = use_re.sub(use_new, text, count=1)
    if is_kts:
        for imp in ("import java.util.Properties", "import java.io.FileInputStream"):
            if imp not in text:
                text = imp + "\n" + text
    path.write_text(text, encoding="utf-8")
    return None


problem = patch_signing()
if problem:
    print("WARNING: could not patch release signing: " + problem)
    print("         Release builds will use the debug key. See README > Signing.")
    if os.environ.get("ARTHIQ_REQUIRE_SIGNING") == "1":
        sys.exit(2)
else:
    print("Release signing is wired (uses android/key.properties when present)")

print("Done. Now run: flutter pub get && flutter run")
