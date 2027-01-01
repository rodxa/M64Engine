# M64Engine
<img width="136*2" height="100*2" alt="M64Engine_Logo" src="https://github.com/user-attachments/assets/884befd7-85b0-49fa-b445-eef88c77088f"/>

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

Opcode `3` draws non-interactive text at a canvas-space position. Its fixed
six-word record is:

| Offset | Meaning |
| --- | --- |
| 0 | Opcode `3` (text) |
| 8 | Color |
| 16, 24 | Position (`x`, `y`) |
| 32 | Font size in logical pixels (`1`–`128`) |
| 40 | Address of a null-terminated UTF-8 string |

Put the text in a normal MIPS `.asciiz` string, then store its address in the
record's final word. For example, use `daddi r1, r0, helloWorld` and
`sd r1, canvasText+40(r0)` to draw `"hello world"` at `(10, 10)`. Text and
triangles can be mixed; later commands draw over earlier ones. See
[examples/canvas_text.s](./examples/canvas_text.s) for an animated bouncing
text example. The examples display their control hints in 14-pixel text at the
top-left of the Canvas.

## Keyboard-controlled example

When the Canvas tab is focused, M64Engine forwards characters to WinMIPS64.
Use [examples/keyboard_triangle.s](./examples/keyboard_triangle.s) to see
non-blocking input in action: hold **I/J/K/L** to move the triangle. The
assembly checks the character values returned by MMIO function `10`, so you
can change those comparisons to bind any characters you want. Function `11`
paces its frame loop while still polling for input.

For continuously updating programs, MMIO function `10` at `0x10000` polls
without blocking: it returns a held character or a queued character at `0x10008`,
or `0` when no key is waiting. Function `11` waits about 16 ms, which can be
used to pace a game loop instead of letting it run as fast as the simulator
allows.

## Pong example

Open [examples/pong.s](./examples/pong.s), run it, and select the **Canvas**
tab. Press **W** and **S** to move the left paddle. The right paddle follows
the ball, which bounces off the top and bottom edges and changes direction
when it hits a paddle. The ball keeps moving at about 60 frames per second.
Holding **W/S** moves the player paddle smoothly without waiting for the
operating system's key-repeat delay. Scores are tracked in `playerScore` and
`computerScore`; inspect those values in the **Data** tab.

## Space Invaders example

Open [examples/space_invaders.s](./examples/space_invaders.s), run it, and
select the **Canvas** tab. Hold **A/D** to move and **Space** to shoot. The
five invaders sweep across the screen and descend at the edges; each hit
increases `score` in the **Data** tab. The example uses non-blocking character
polling, so the fleet keeps moving while it checks for input.

## Rotating cube example

To try a 3D-projected cube, open [examples/rotating_cube.s](./examples/rotating_cube.s)
in M64Engine, click **Run Program**, then select the **Canvas** tab. The Canvas
receives keyboard input while it is selected:

- Hold **A/D** to rotate around the cube's vertical axis.
- Hold **W/S** to rotate around its horizontal axis.
- Rotation updates continuously while a key is held, without waiting for your
  operating system's keyboard repeat delay.
- Click **Stop Program** to end the input loop.

The assembly applies fixed-point 3D rotations, projects the vertices onto the
320×240 Canvas, selects the three camera-facing cube sides, and sorts them
back-to-front with a painter's algorithm before writing triangle commands to
data memory at `0x200`. The near-isometric orthographic projection does not
include perspective foreshortening or a per-pixel depth buffer.

## First-person 3D example

Open [examples/first_person.s](./examples/first_person.s), run it, and focus
the **Canvas**. Hold **W/S** to move forward/back and **A/D** to strafe. Hold
**J/L** to turn left/right and **I/K** to look up/down. The scene has a flat
ground plane and three perspective-projected cubes. It uses non-blocking input
and a paced frame loop, so the view updates continuously while keys are held.
The bundled simulator starts with 11-bit code and data memory to fit the
20-triangle Canvas buffer beginning at `0x200`.
Adjust `walkSpeed` in [first_person.s](./examples/first_person.s) for movement
units per frame. `turnSpeed` is a fixed-point radian step in ten-thousandths:
`175` is about 1 degree per frame, while `873` is about 5 degrees.

<img width="1260" height="676" alt="image" src="https://github.com/user-attachments/assets/d507e4de-ff14-4569-9d20-94a08d0a4f5f" />

## Saved Projects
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
