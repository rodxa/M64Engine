# M64Engine

M64Engine is a Windows desktop workspace for writing and exploring MIPS64
assembly programs with the bundled WinMIPS64 simulator.

## Features

- Edit assembly in a syntax-highlighted code editor.
- Create, open, save, and revisit `.s` projects.
- Run programs in WinMIPS64 and interact with their terminal input and output.
- Inspect simulator statistics, pipeline cycles, registers, data, and the
  simulator canvas.

## Canvas command buffer

The Canvas tab reads triangle commands from WinMIPS64 data memory beginning at
`0x200`. Memory is read in 64-bit words, so each field advances by 8 bytes.
Coordinates use a 320×240 logical canvas; colors are `0xAARRGGBB`.

Opcode `1` draws a triangle directly from three canvas-space points. Its
eight-word record is:

| Offset | Meaning |
| --- | --- |
| 0 | Opcode `1` (filled triangle) |
| 8 | Color |
| 16, 24 | First point (`x`, `y`) |
| 32, 40 | Second point (`x`, `y`) |
| 48, 56 | Third point (`x`, `y`) |

Commands repeat in 64-byte records. An opcode of `0` ends the command list.
Opcode `2` draws a triangle with a local-space transform. Its 13 words are:

| Offset | Meaning |
| --- | --- |
| 0 | Opcode `2` (transformed triangle) |
| 8 | Color |
| 16, 24 | Position (`x`, `y`) |
| 32 | Rotation in degrees, clockwise on screen |
| 40, 48 | Scale (`x`, `y`) as thousandths (`1000` = 1.0) |
| 56, 64 | First local point (`x`, `y`) |
| 72, 80 | Second local point (`x`, `y`) |
| 88, 96 | Third local point (`x`, `y`) |

The Canvas scales local points, rotates them around the object's origin, then
translates them to the given position. Transformed records use 104 bytes.
For example, this rotates and moves a green triangle:

```asm
.data
.org 0x200
.word 2, 0xFF00FF00, 160, 120, 45, 1000, 1000, -40, -30, 40, -30, 0, 40
.word 0
```

Opcode `1` and opcode `2` records can be mixed in the command list. The next
record starts immediately after the previous record's words.

## Keyboard-controlled example

When the Canvas tab is focused, M64Engine forwards `W`, `A`, `S`, and `D`
keypresses to WinMIPS64. The program must request a character using MMIO
function `9` at `0x10000`; the character is returned at `0x10008`. This example
moves a triangle four pixels per keypress:

```asm
.data
.org 0x200
scene: .word 2, 0xFFFF0000, 160, 120, 0, 1000, 1000, -20, -15, 20, -15, 0, 25
.word 0

.text
main:
    daddi r10, r0, 160
    daddi r11, r0, 120
    lui r4, 1

game:
    daddi r1, r0, 9
    sd r1, (r4)
    ld r2, 8(r4)

    daddi r3, r0, 119
    beq r2, r3, move_up
    nop
    daddi r3, r0, 115
    beq r2, r3, move_down
    nop
    daddi r3, r0, 97
    beq r2, r3, move_left
    nop
    daddi r3, r0, 100
    beq r2, r3, move_right
    nop
    j draw
    nop

move_up:
    daddi r11, r11, -4
    j draw
    nop
move_down:
    daddi r11, r11, 4
    j draw
    nop
move_left:
    daddi r10, r10, -4
    j draw
    nop
move_right:
    daddi r10, r10, 4

draw:
    sd r10, scene+16(r0)
    sd r11, scene+24(r0)
    j game
    nop
```

Run the program, select Canvas, then press WASD. The keyboard read pauses the
simulator until a key arrives; each key updates the triangle's position in
memory, and the Canvas applies the transform.

## Rotating cube example

To try a 3D-projected cube, open [examples/rotating_cube.s](./examples/rotating_cube.s)
in M64Engine, click **Run Program**, then select the **Canvas** tab. The Canvas
receives keyboard input while it is selected:

- **A/D** rotate around the cube's vertical axis.
- **W/S** rotate around its horizontal axis.
- Each keypress rotates by about 5 degrees. Holding a key repeats steps using
  your operating system's keyboard repeat rate.
- Click **Stop Program** to end the input loop.

The assembly applies fixed-point 3D rotations, projects the vertices onto the
320×240 Canvas, and writes triangle commands to data memory at `0x200`. This
example draws three colored faces with orthographic projection; it does not
implement perspective or depth sorting.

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
