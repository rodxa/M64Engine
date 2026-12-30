.data
matrix: .word 10000, 0, 0, 0, 10000, 0, 0, 0, 10000
vertices: .space 128
face_indices: .word 1, 3, 2, 1, 2, 0, 1, 5, 4, 1, 4, 0, 2, 6, 4, 2, 4, 0

.org 0x200
face0: .word 1, 0xFFFF5555, 0, 0, 0, 0, 0, 0
face1: .word 1, 0xFFFF5555, 0, 0, 0, 0, 0, 0
face2: .word 1, 0xFF55CC55, 0, 0, 0, 0, 0, 0
face3: .word 1, 0xFF55CC55, 0, 0, 0, 0, 0, 0
face4: .word 1, 0xFF5588FF, 0, 0, 0, 0, 0, 0
face5: .word 1, 0xFF5588FF, 0, 0, 0, 0, 0, 0
.word 0

.text
main:
    lui r30, 1
    daddi r26, r0, 25
    daddi r27, r0, 12
    daddi r28, r0, 10000
    j render
    nop

game:
    daddi r1, r0, 9
    sd r1, (r30)
    ld r2, 8(r30)

    daddi r3, r0, 97
    beq r2, r3, yaw_left
    nop
    daddi r3, r0, 100
    beq r2, r3, yaw_right
    nop
    daddi r3, r0, 119
    beq r2, r3, pitch_up
    nop
    daddi r3, r0, 115
    beq r2, r3, pitch_down
    nop
    j render
    nop

yaw_left:
    daddi r16, r0, matrix
    daddi r17, r0, matrix+48
    daddi r18, r0, -872
    jal rotate_rows
    nop
    j render
    nop

yaw_right:
    daddi r16, r0, matrix
    daddi r17, r0, matrix+48
    daddi r18, r0, 872
    jal rotate_rows
    nop
    j render
    nop

pitch_up:
    daddi r16, r0, matrix+24
    daddi r17, r0, matrix+48
    daddi r18, r0, -872
    jal rotate_rows
    nop
    j render
    nop

pitch_down:
    daddi r16, r0, matrix+24
    daddi r17, r0, matrix+48
    daddi r18, r0, 872
    jal rotate_rows
    nop
    j render
    nop

rotate_rows:
    daddi r19, r0, 9962
    daddi r10, r0, 10000
    daddi r11, r0, 3

rotate_loop:
    ld r3, (r16)
    ld r4, (r17)

    dmul r5, r19, r3
    dmul r6, r18, r4
    daddu r5, r5, r6
    ddiv r5, r5, r10

    dmul r6, r19, r4
    dmul r7, r18, r3
    dsubu r6, r6, r7
    ddiv r6, r6, r10

    sd r5, (r16)
    sd r6, (r17)
    daddi r16, r16, 8
    daddi r17, r17, 8
    daddi r11, r11, -1
    bnez r11, rotate_loop
    nop
    jr r31
    nop

render:
    daddi r12, r0, 0
    daddi r13, r0, vertices

vertex_loop:
    andi r1, r12, 1
    andi r2, r12, 2
    dsrl r2, r2, 1
    andi r3, r12, 4
    dsrl r3, r3, 2
    daddu r4, r0, r13
    jal project_vertex
    nop
    daddi r12, r12, 1
    daddi r13, r13, 16
    slti r14, r12, 8
    bnez r14, vertex_loop
    nop

    daddi r12, r0, 0
    daddi r13, r0, face_indices
    daddi r14, r0, face0+16
    daddi r19, r0, 0
    daddi r10, r0, 3

copy_loop:
    ld r15, (r13)
    dsll r15, r15, 4
    daddi r16, r0, vertices
    daddu r16, r16, r15
    ld r17, (r16)
    ld r18, 8(r16)
    sd r17, (r14)
    sd r18, 8(r14)
    daddi r13, r13, 8
    daddi r14, r14, 16
    daddi r12, r12, 1
    daddi r19, r19, 1
    bne r19, r10, copy_check
    nop
    daddi r19, r0, 0
    daddi r14, r14, 16

copy_check:
    slti r15, r12, 18
    bnez r15, copy_loop
    nop
    j game
    nop

project_vertex:
    ld r5, matrix(r0)
    beqz r1, px0
    nop
    dsubu r5, r0, r5
px0:
    ld r8, matrix+8(r0)
    beqz r2, px1
    nop
    dsubu r8, r0, r8
px1:
    daddu r5, r5, r8
    ld r8, matrix+16(r0)
    beqz r3, px2
    nop
    dsubu r8, r0, r8
px2:
    daddu r5, r5, r8

    ld r6, matrix+24(r0)
    beqz r1, py0
    nop
    dsubu r6, r0, r6
py0:
    ld r8, matrix+32(r0)
    beqz r2, py1
    nop
    dsubu r8, r0, r8
py1:
    daddu r6, r6, r8
    ld r8, matrix+40(r0)
    beqz r3, py2
    nop
    dsubu r8, r0, r8
py2:
    daddu r6, r6, r8

    ld r7, matrix+48(r0)
    beqz r1, pz0
    nop
    dsubu r7, r0, r7
pz0:
    ld r8, matrix+56(r0)
    beqz r2, pz1
    nop
    dsubu r8, r0, r8
pz1:
    daddu r7, r7, r8
    ld r8, matrix+64(r0)
    beqz r3, pz2
    nop
    dsubu r8, r0, r8
pz2:
    daddu r7, r7, r8

    dmul r8, r5, r26
    dmul r9, r7, r27
    daddu r8, r8, r9
    ddiv r8, r8, r28
    daddi r5, r8, 160

    dmul r8, r6, r26
    dmul r9, r7, r27
    daddu r8, r8, r9
    ddiv r8, r8, r28
    dsubu r6, r0, r8
    daddi r6, r6, 120

    sd r5, (r4)
    sd r6, 8(r4)
    jr r31
    nop
