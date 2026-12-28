# M64Engine

M64Engine is a Windows desktop workspace for writing and exploring MIPS64
assembly programs with the bundled WinMIPS64 simulator.

## Features

- Edit assembly in a syntax-highlighted code editor.
- Create, open, save, and revisit `.s` projects.
- Run programs in WinMIPS64 and interact with their terminal input and output.
- Inspect simulator statistics, pipeline cycles, registers, data, and the
  simulator canvas.

Projects created in the app are stored in a `MyProjects` folder beside the
application executable. You can also open assembly files from another location.

## Requirements

- Windows desktop.
- Flutter SDK and the Windows desktop build tools required by Flutter to build
  the app from source.

The bundled WinMIPS64 simulator is Windows-only.

## Run from source

From the repository root, run:

```powershell
flutter pub get
flutter run -d windows
```

Run the test suite with:

```powershell
flutter test
```

## Third-party software and licensing

This repository bundles third-party simulator software. Their license and
attribution notices are included alongside the components:

- WinMIPS64: Apache License 2.0; see `assets/winmips64/LICENSE.txt` and
  `assets/winmips64/NOTICE.txt`. Its source is in `third_party/WinMIPS64/`.
- EduMIPS64: GNU General Public License v2; see
  `assets/edumips64/LICENSE.txt` and `assets/edumips64/NOTICE.txt`.

The repository does not currently include a top-level license for M64Engine's
own code. Add one before publishing if you want to specify how others may use,
modify, and redistribute that code. Third-party components remain subject to
their own licenses.
