"""Applique les réglages du logiciel aux dossiers générés par `flutter create`."""
import os
import re

NOM = "Centre de Loisirs"


def modifier(chemin, fonction):
    if not os.path.exists(chemin):
        return
    with open(chemin, encoding="utf-8") as f:
        avant = f.read()
    apres = fonction(avant)
    if apres != avant:
        with open(chemin, "w", encoding="utf-8", newline="") as f:
            f.write(apres)
        print("réglé :", chemin)


# Android : accès Internet + nom affiché
def android(s):
    if "android.permission.INTERNET" not in s:
        s = s.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
    return s.replace('android:label="gestion_centre"', f'android:label="{NOM}"')


modifier("android/app/src/main/AndroidManifest.xml", android)


# macOS : accès réseau dans le bac à sable + nom de l'appli
def entitlements(s):
    # Logiciel distribué hors App Store : pas de bac à sable, pour pouvoir se mettre à jour tout seul.
    s = re.sub(r"(<key>com.apple.security.app-sandbox</key>\s*)<true/>", r"\1<false/>", s)
    if "com.apple.security.network.client" in s:
        return s
    return s.replace("<dict>", "<dict>\n\t<key>com.apple.security.network.client</key>\n\t<true/>", 1)


modifier("macos/Runner/DebugProfile.entitlements", entitlements)
modifier("macos/Runner/Release.entitlements", entitlements)
modifier("macos/Runner/Configs/AppInfo.xcconfig", lambda s: re.sub(r"(?m)^PRODUCT_NAME = .*$", f"PRODUCT_NAME = {NOM}", s))

# Windows : titre de la fenêtre
modifier("windows/runner/main.cpp", lambda s: s.replace('L"gestion_centre"', f'L"{NOM}"'))


# Web : nom de l'appli installée sur l'écran d'accueil (iPhone)
def manifest(s):
    s = s.replace('"name": "gestion_centre"', f'"name": "{NOM}"').replace('"short_name": "gestion_centre"', '"short_name": "Centre"')
    s = re.sub(r'"background_color": "[^"]*"', '"background_color": "#1F3B57"', s)
    return re.sub(r'"theme_color": "[^"]*"', '"theme_color": "#1F3B57"', s)


modifier("web/manifest.json", manifest)
modifier("web/index.html", lambda s: s.replace("<title>gestion_centre</title>", f"<title>{NOM}</title>").replace('content="gestion_centre"', f'content="{NOM}"'))

print("Plateformes prêtes.")
