# Ninja Sage offline experiment

This FFDec patch adapts the pinned [Ninja Sage custom AIR client](https://github.com/pseudownload/Ninja-Saga-Private-Server/tree/ecf9012d885d1c89fd5f42791eed4f37f90f2edd). The patch uses the existing combat engine and adds local character saves, regular mission rewards and progression, skill purchases, item trading, and equipment. It opens local character selection and loads bundled game data. The patched flow requires no server.

## Existing Windows test build

[Download the Play button fix](https://github.com/samiralhaydari/ns-offline-experiment/archive/refs/heads/windows-play-fix.zip).
Close the game and replace the copy of `NinjaSage.swf` beside `NSCUSTOM.exe`. The local save stays in AIR storage.
On a Windows runner, the same saved character passed Play, reached the Village, and opened the Mission Room with the game blocked from outbound network access.

## Build on Windows

1. Download this repository through **Code → Download ZIP** and extract it.
2. Install Python 3.9 or newer and Java 21. Open PowerShell in the extracted folder.
3. Run:

   ```powershell
   py -3 build.py
   ```

   The first build downloads FFDec 26.6.0 and the pinned upstream archive, approximately 610 MB. It verifies the original SWF's SHA-256 before patching. The finished client is staged in `dist/client`. Keep the entire folder together.

4. Try `dist/client/NSCUSTOM.exe` with networking disabled. This is the upstream launcher staged with the modified SWF. Windows launch, the Play transition, and Mission Room entry were verified. A complete battle and reward cycle remain unverified.

To create a fresh signed Windows bundle, install an AIR SDK that supports namespace 51.1 and supply a PKCS#12 signing certificate. ADT prompts for its password.

```powershell
.\pack_windows.ps1 -AirSdk 'C:\AIRSDK' -Keystore 'C:\path\to\your-certificate.p12'
```

The resulting executable is `dist/windows/NinjaSageOffline.exe`. The packaging script uses the installed SDK's captive runtime and a separate AIR application ID.

## Build only the SWF

```powershell
py -3 build.py --patch-only
```

The result is `dist/NinjaSage.swf`. Use `--output` to build again into a new directory. `--archive`, `--ffdec`, and `--swf` accept local inputs. Use `--swf` with `--patch-only`. The SWF requires the original asset folders and all 15 data BINs under `game_data/` to run in AIR.

## Scope

Regular missions use the existing game data and battle engine. Online login, PvP, chat, clans, crews, live events, and purchases are outside this patch. Exams, pets, and preset management remain incomplete. The local save stays on the machine. For runtime validation, create a character, complete a regular mission, then exit and relaunch with the network disabled. Confirm the reward survived and check for connection attempts.
