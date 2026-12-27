# Desktop installation

The AppImage and Setup installer package the existing Signal Lost v0.9.0 game binaries. They are awaiting release approval. The [published v0.9.0 release](https://github.com/Athullvr/Signal-Lost/releases/tag/v0.9.0) provides the portable desktop ZIPs and Android APK.

## Linux x86-64

Save `Signal-Lost-v0.9.0-Linux-x86_64.AppImage` in your Downloads folder. Open a terminal in that folder and run:

```sh
chmod +x ./Signal-Lost-v0.9.0-Linux-x86_64.AppImage
./Signal-Lost-v0.9.0-Linux-x86_64.AppImage --appimage-extract-and-run --install-desktop
```

Search for **Signal Lost** in the application launcher. The installer copies the AppImage to `~/.local/bin/`, installs the official icon, and registers the launcher under your XDG data directory. The launcher uses extraction mode so it works on Omarchy installations without FUSE. It requires neither root privileges nor Godot.

To remove the installed copy and launcher, run:

```sh
"$HOME/.local/bin/org.signallost.game.AppImage" --appimage-extract-and-run --uninstall-desktop
```

The downloaded file and game settings are retained.

## Windows x86-64

Run `Signal-Lost-v0.9.0-Windows-x86_64-Setup.exe` and follow the wizard. It installs for your Windows account and adds **Signal Lost** to the Start Menu. Select **Desktop shortcut** during setup if you also want a desktop icon. Godot is bundled in the game executable. The preview installer is unsigned.

To uninstall, open **Settings → Apps → Installed apps → Signal Lost → Uninstall**, or run **Uninstall Signal Lost** from the Start Menu. Uninstall removes the game files and installer-created shortcuts and keeps player settings. The installer build and embedded payload are verified. Native Windows installation, launch, and uninstallation still need a Windows test.

## Checksums

With the two desktop installers and `SHA256SUMS-v0.9.0-native-installers.txt` in the same folder, run `sha256sum -c SHA256SUMS-v0.9.0-native-installers.txt` on Linux. On Windows, use PowerShell:

```powershell
Get-FileHash .\Signal-Lost-v0.9.0-Windows-x86_64-Setup.exe -Algorithm SHA256
```

Compare the printed hash with the Windows line in the manifest. The installers use the existing game defaults, including lossless v5 multiplayer.
