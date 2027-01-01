.data
controlsText: .asciiz "I/J/K/L MOVE"
.org 0x200
scene: .word 2, 0xFFFF0000, 160, 120, 0, 1000, 1000, -20, -15, 20, -15, 0, 25
helpCommand: .word 3, 0xFFFFFFFF, 8, 8, 6, 0
.word 0

.text
main:
    daddi r10, r0, 160
    daddi r11, r0, 120
    lui r4, 1
    daddi r1, r0, controlsText
    sd r1, helpCommand+40(r0)
    j draw

game:
    daddi r1, r0, 10
    sd r1, 0(r4)
    ld r2, 8(r4)

    daddi r3, r0, 105
    beq r2, r3, move_up
    daddi r3, r0, 107
    beq r2, r3, move_down
    daddi r3, r0, 106
    beq r2, r3, move_left
    daddi r3, r0, 108
    beq r2, r3, move_right
    j draw

move_up:
    daddi r11, r11, -4
    j draw

move_down:
    daddi r11, r11, 4
    j draw

move_left:
    daddi r10, r10, -4
    j draw

move_right:
    daddi r10, r10, 4

draw:
    daddi r3, r0, 20
    slt r5, r10, r3
    beqz r5, check_right
    daddu r10, r0, r3

check_right:
    daddi r3, r0, 300
    slt r5, r3, r10
    beqz r5, check_top
    daddu r10, r0, r3

check_top:
    daddi r3, r0, 15
    slt r5, r11, r3
    beqz r5, check_bottom
    daddu r11, r0, r3

check_bottom:
    daddi r3, r0, 215
    slt r5, r3, r11
    beqz r5, write_scene
    daddu r11, r0, r3

write_scene:
    sd r10, scene+16(r0)
    sd r11, scene+24(r0)
    daddi r1, r0, 11
    sd r1, 0(r4)
    j game
