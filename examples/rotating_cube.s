.data
matrix: .word 10000, 0, 0
matrixRow1: .word 0, 10000, 0
matrixRow2: .word 0, 0, 10000
vertices: .space 128

face_pos_x: .word 0, 2, 6, 0, 6, 4
face_neg_x: .word 1, 3, 7, 1, 7, 5
face_pos_y: .word 0, 1, 5, 0, 5, 4
face_neg_y: .word 2, 3, 7, 2, 7, 6
face_pos_z: .word 0, 1, 3, 0, 3, 2
face_neg_z: .word 4, 5, 7, 4, 7, 6

color_x: .word 0xFF5588FF
color_y: .word 0xFF55CC55
color_z: .word 0xFFFF5555

.org 0x200
face0: .word 1
face0Color: .word 0, 0, 0, 0, 0, 0, 0
face1: .word 1, 0, 0, 0, 0, 0, 0, 0
face2: .word 1, 0, 0, 0, 0, 0, 0, 0
face3: .word 1, 0, 0, 0, 0, 0, 0, 0
face4: .word 1, 0, 0, 0, 0, 0, 0, 0
face5: .word 1, 0, 0, 0, 0, 0, 0, 0
helpCommand: .word 3, 0xFFFFFFFF, 8, 8, 6, 0
.word 0
controlsText: .asciiz "A/D YAW\nW/S PITCH"

.text
main:
    lui r30, 1
    daddi r1, r0, controlsText
    sd r1, helpCommand+40(r0)
    j render

game:
    daddi r1, r0, 10
    sd r1, 0(r30)
    ld r2, 8(r30)

    daddi r3, r0, 97
    beq r2, r3, yaw_left
    daddi r3, r0, 100
    beq r2, r3, yaw_right
    daddi r3, r0, 119
    beq r2, r3, pitch_up
    daddi r3, r0, 115
    beq r2, r3, pitch_down
    j render

yaw_left:
    daddi r16, r0, matrix
    daddi r17, r0, matrixRow2
    daddi r18, r0, -872
    jal rotate_rows
    j render

yaw_right:
    daddi r16, r0, matrix
    daddi r17, r0, matrixRow2
    daddi r18, r0, 872
    jal rotate_rows
    j render

pitch_up:
    daddi r16, r0, matrixRow1
    daddi r17, r0, matrixRow2
    daddi r18, r0, -872
    jal rotate_rows
    j render

pitch_down:
    daddi r16, r0, matrixRow1
    daddi r17, r0, matrixRow2
    daddi r18, r0, 872
    jal rotate_rows
    j render

rotate_rows:
    daddi r19, r0, 9962
    daddi r10, r0, 10000
    daddi r11, r0, 3

rotate_loop:
    ld r3, 0(r16)
    ld r4, 0(r17)
    dmul r5, r19, r3
    dmul r6, r18, r4
    daddu r5, r5, r6
    ddiv r5, r5, r10
    dmul r6, r19, r4
    dmul r7, r18, r3
    dsubu r6, r6, r7
    ddiv r6, r6, r10
    sd r5, 0(r16)
    sd r6, 0(r17)
    daddi r16, r16, 8
    daddi r17, r17, 8
    daddi r11, r11, -1
    bnez r11, rotate_loop
    jr r31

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
    daddi r12, r12, 1
    daddi r13, r13, 16
    slti r14, r12, 8
    bnez r14, vertex_loop

    ld r5, matrix(r0)
    ld r6, matrix+24(r0)
    ld r7, matrix+48(r0)
    daddu r5, r5, r6
    daddu r5, r5, r7
    slt r8, r0, r5
    beqz r8, choose_neg_x
    daddi r20, r0, face_pos_x
    ld r21, color_x(r0)
    daddu r22, r0, r5
    j choose_x_done
choose_neg_x:
    daddi r20, r0, face_neg_x
    ld r21, color_x(r0)
    dsubu r22, r0, r5
choose_x_done:

    ld r5, matrix+8(r0)
    ld r6, matrix+32(r0)
    ld r7, matrix+56(r0)
    daddu r5, r5, r6
    daddu r5, r5, r7
    slt r8, r0, r5
    beqz r8, choose_neg_y
    daddi r23, r0, face_pos_y
    ld r24, color_y(r0)
    daddu r25, r0, r5
    j choose_y_done
choose_neg_y:
    daddi r23, r0, face_neg_y
    ld r24, color_y(r0)
    dsubu r25, r0, r5
choose_y_done:

    ld r5, matrix+16(r0)
    ld r6, matrix+40(r0)
    ld r7, matrix+64(r0)
    daddu r5, r5, r6
    daddu r5, r5, r7
    slt r8, r0, r5
    beqz r8, choose_neg_z
    daddi r26, r0, face_pos_z
    ld r27, color_z(r0)
    daddu r28, r0, r5
    j choose_z_done
choose_neg_z:
    daddi r26, r0, face_neg_z
    ld r27, color_z(r0)
    dsubu r28, r0, r5
choose_z_done:

    slt r8, r25, r22
    beqz r8, sort_yz
    daddu r9, r20, r0
    daddu r20, r23, r0
    daddu r23, r9, r0
    daddu r9, r21, r0
    daddu r21, r24, r0
    daddu r24, r9, r0
    daddu r9, r22, r0
    daddu r22, r25, r0
    daddu r25, r9, r0

sort_yz:
    slt r8, r28, r25
    beqz r8, sort_xy
    daddu r9, r23, r0
    daddu r23, r26, r0
    daddu r26, r9, r0
    daddu r9, r24, r0
    daddu r24, r27, r0
    daddu r27, r9, r0
    daddu r9, r25, r0
    daddu r25, r28, r0
    daddu r28, r9, r0

sort_xy:
    slt r8, r25, r22
    beqz r8, faces_sorted
    daddu r9, r20, r0
    daddu r20, r23, r0
    daddu r23, r9, r0
    daddu r9, r21, r0
    daddu r21, r24, r0
    daddu r24, r9, r0
    daddu r9, r22, r0
    daddu r22, r25, r0
    daddu r25, r9, r0

faces_sorted:
    daddi r14, r0, face0Color
    daddu r16, r0, r20
    daddu r18, r0, r21
    jal copy_face
    daddu r16, r0, r23
    daddu r18, r0, r24
    jal copy_face
    daddu r16, r0, r26
    daddu r18, r0, r27
    jal copy_face
    daddi r1, r0, 11
    sd r1, 0(r30)
    j game

copy_face:
    daddi r12, r0, 6
    daddi r19, r0, 0
    daddi r10, r0, 3
    sd r18, 0(r14)
    daddi r14, r14, 8

face_vertex_loop:
    ld r15, 0(r16)
    dsll r15, r15, 4
    daddi r17, r0, vertices
    daddu r17, r17, r15
    ld r8, 0(r17)
    ld r9, 8(r17)
    sd r8, 0(r14)
    sd r9, 8(r14)
    daddi r16, r16, 8
    daddi r14, r14, 16
    daddi r12, r12, -1
    daddi r19, r19, 1
    bne r19, r10, face_vertex_check
    daddi r19, r0, 0
    daddi r14, r14, 8
    beqz r12, face_vertex_check
    sd r18, 0(r14)
    daddi r14, r14, 8

face_vertex_check:
    bnez r12, face_vertex_loop
    jr r31

project_vertex:
    ld r5, matrix(r0)
    beqz r1, px0
    dsubu r5, r0, r5
px0:
    ld r8, matrix+8(r0)
    beqz r2, px1
    dsubu r8, r0, r8
px1:
    daddu r5, r5, r8
    ld r8, matrix+16(r0)
    beqz r3, px2
    dsubu r8, r0, r8
px2:
    daddu r5, r5, r8

    ld r6, matrix+24(r0)
    beqz r1, py0
    dsubu r6, r0, r6
py0:
    ld r8, matrix+32(r0)
    beqz r2, py1
    dsubu r8, r0, r8
py1:
    daddu r6, r6, r8
    ld r8, matrix+40(r0)
    beqz r3, py2
    dsubu r8, r0, r8
py2:
    daddu r6, r6, r8

    ld r7, matrix+48(r0)
    beqz r1, pz0
    dsubu r7, r0, r7
pz0:
    ld r8, matrix+56(r0)
    beqz r2, pz1
    dsubu r8, r0, r8
pz1:
    daddu r7, r7, r8
    ld r8, matrix+64(r0)
    beqz r3, pz2
    dsubu r8, r0, r8
pz2:
    daddu r7, r7, r8

    dsubu r8, r5, r7
    daddi r10, r0, 18
    dmul r8, r8, r10
    daddi r11, r0, 10000
    ddiv r8, r8, r11
    daddi r9, r8, 160

    dsll r8, r6, 1
    dsubu r8, r8, r5
    dsubu r8, r8, r7
    daddi r10, r0, 104
    dmul r8, r8, r10
    daddi r11, r0, 1000
    ddiv r8, r8, r11
    daddi r11, r0, 100
    ddiv r8, r8, r11
    dsubu r6, r0, r8
    daddi r6, r6, 120
    sd r9, 0(r4)
    sd r6, 8(r4)
    jr r31
