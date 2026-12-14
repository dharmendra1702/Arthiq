#!/usr/bin/env python3
"""Create the signing key Arthiq needs for releases and updates.

Run it ONCE, on your own computer, from the project folder:

    python3 tools/make_keystore.py            (Windows: python tools\\make_keystore.py)

It creates:
  android/arthiq-release.jks      your signing key  (BACK THIS UP, never lose it)
  android/key.properties         tells Gradle where the key is (local builds)
  android/arthiq-release.secrets.txt   the 4 values to paste into GitHub secrets

Why it matters: Android only installs an update over an installed app when both
are signed with the SAME key. Lose this key and nobody can update Arthiq.
None of these files are committed (see .gitignore). The key never leaves your computer
unless you copy it.
"""
import base64
import os
import secrets
import shutil
import subprocess
import sys
from pathlib import Path

ALIAS = "arthiq"
DNAME = "CN=Dharmendra Reddy M S, OU=Dharma Web Services, O=Dharma Web Services, L=Hyderabad, C=IN"


def find_keytool() -> str | None:
    found = shutil.which("keytool")
    if found:
        return found
    exe = "keytool.exe" if os.name == "nt" else "keytool"
    candidates = []
    for var in ("JAVA_HOME",):
        if os.environ.get(var):
            candidates.append(Path(os.environ[var]) / "bin" / exe)
    candidates += [
        Path("C:/Program Files/Android/Android Studio/jbr/bin") / exe,
        Path("C:/Program Files/Android/Android Studio/jre/bin") / exe,
        Path("/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin") / exe,
        Path("/opt/android-studio/jbr/bin") / exe,
    ]
    # Plain JDK installs (no Android Studio needed), newest first.
    import glob
    pats = [
        "C:/Program Files/Java/*/bin",
        "C:/Program Files/Eclipse Adoptium/*/bin",
        "C:/Program Files/Microsoft/jdk-*/bin",
        "C:/Program Files/Zulu/*/bin",
        "C:/Program Files/Amazon Corretto/*/bin",
        "C:/Program Files/OpenJDK/*/bin",
        "/usr/lib/jvm/*/bin",
        "/Library/Java/JavaVirtualMachines/*/Contents/Home/bin",
    ]
    for pat in pats:
        for d in sorted(glob.glob(pat), reverse=True):
            candidates.append(Path(d) / exe)
    for c in candidates:
        if c.exists():
            return str(c)
    return None


def main() -> int:
    root = Path.cwd()
    if not (root / "pubspec.yaml").exists():
        print("Run this from the Arthiq project folder (the one with pubspec.yaml).")
        return 1
    android = root / "android"
    if not android.exists():
        print("There is no android/ folder yet. Run first:")
        print("  flutter create . --org com.dws --project-name arthiq --platforms=android")
        return 1

    jks = android / "arthiq-release.jks"
    props = android / "key.properties"
    secrets_file = android / "arthiq-release.secrets.txt"
    if jks.exists() or props.exists():
        print("A key already exists:")
        for p in (jks, props):
            if p.exists():
                print("  ", p)
        print("Not overwriting it. Replacing the key would stop updates from installing.")
        print("If you really want a new one, move these files somewhere safe first.")
        return 1

    keytool = None
    if "--keytool" in sys.argv:
        i = sys.argv.index("--keytool")
        if i + 1 < len(sys.argv) and Path(sys.argv[i + 1]).exists():
            keytool = sys.argv[i + 1]
    keytool = keytool or find_keytool()
    if not keytool:
        print("keytool was not found. It comes with Java (JDK).")
        print("Install a JDK (for example Temurin 21 from adoptium.net) or Android Studio, then run this again.")
        print("Already have Java? Run:  python tools\\make_keystore.py --keytool \"C:\\Program Files\\Java\\jdk-21\\bin\\keytool.exe\"")
        return 1

    password = secrets.token_urlsafe(18)  # letters, digits, '-' and '_' only
    cmd = [
        keytool, "-genkeypair", "-v",
        "-keystore", str(jks),
        "-storetype", "PKCS12",
        "-keyalg", "RSA", "-keysize", "2048",
        "-validity", "10000",
        "-alias", ALIAS,
        "-dname", DNAME,
        "-storepass", password,
        "-keypass", password,
    ]
    print("Creating your signing key...")
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not jks.exists():
        print("keytool failed:")
        print(res.stdout[-800:], res.stderr[-800:])
        return 1

    store_path = str(jks.resolve()).replace("\\", "/")
    props.write_text(
        f"storePassword={password}\nkeyPassword={password}\n"
        f"keyAlias={ALIAS}\nstoreFile={store_path}\n",
        encoding="utf-8",
    )
    b64 = base64.b64encode(jks.read_bytes()).decode()
    secrets_file.write_text(
        "GitHub: repo Settings > Secrets and variables > Actions > New repository secret\n"
        "Add these four (names must match exactly):\n\n"
        f"KEY_ALIAS={ALIAS}\n"
        f"KEYSTORE_PASSWORD={password}\n"
        f"KEY_PASSWORD={password}\n\n"
        "KEYSTORE_BASE64 (one long line):\n"
        f"{b64}\n",
        encoding="utf-8",
    )
    for p in (jks, props, secrets_file):
        try:
            os.chmod(p, 0o600)
        except OSError:
            pass

    fp = subprocess.run(
        [keytool, "-list", "-v", "-keystore", str(jks), "-storepass", password, "-alias", ALIAS],
        capture_output=True, text=True,
    ).stdout
    sha = next((ln.strip() for ln in fp.splitlines() if "SHA256:" in ln), "")

    print("\nDone. Created in android/:")
    print("  arthiq-release.jks          <- your signing key")
    print("  key.properties             <- used by local builds")
    print("  arthiq-release.secrets.txt  <- the 4 GitHub secrets")
    if sha:
        print("\nKey fingerprint:", sha)
    print("\nNEXT (important):")
    print("  1. BACK UP arthiq-release.jks and arthiq-release.secrets.txt now")
    print("     (password manager, or a private drive). If you lose them you")
    print("     can never publish an update that installs over the old app.")
    print("  2. Build:  flutter build apk --release --dart-define=ARTHIQ_SMS=false")
    print("  3. Add the 4 secrets to GitHub so tagged releases are signed too.")
    print("  Never commit or share these files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
