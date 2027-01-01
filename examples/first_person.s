.data
floorColor: .word 0xFF263B32
cubeBlue: .word 0xFF5577CC
cubeGreen: .word 0xFF4EAA68
cubeRed: .word 0xFFCC6655
cubeBlueTop: .word 0xFF7799EE
cubeGreenTop: .word 0xFF70C77C
cubeRedTop: .word 0xFFE68877

.org 0x40
point0X: .word 0
point0Y: .word 0
point1X: .word 0
point1Y: .word 0
point2X: .word 0
point2Y: .word 0
point3X: .word 0
point3Y: .word 0
order0: .word 0
order1: .word 0
order2: .word 0

.org 0xA0
walkSpeed: .word 10
turnSpeed: .word 500
controlsText: .asciiz "W/S MOVE A/D STRAFE\nJ/L TURN I/K LOOK"

.org 0x200
scene: .space 1328
.word 0

.text
main:
    daddi r20, r0, 0
    daddi r21, r0, 0
    daddi r22, r0, 10000
    daddi r23, r0, 0
    daddi r24, r0, 0
    lui r30, 1
    j renderFrame

game:
    daddi r1, r0, 10
    sd r1, 0(r30)
    ld r2, 8(r30)

    daddi r3, r0, 119
    beq r2, r3, moveForward
    daddi r3, r0, 115
    beq r2, r3, moveBack
    daddi r3, r0, 97
    beq r2, r3, moveLeft
    daddi r3, r0, 100
    beq r2, r3, moveRight
    daddi r3, r0, 106
    beq r2, r3, turnLeft
    daddi r3, r0, 108
    beq r2, r3, turnRight
    daddi r3, r0, 105
    beq r2, r3, lookUp
    daddi r3, r0, 107
    beq r2, r3, lookDown
    j renderFrame

moveForward:
    ld r4, walkSpeed(r0)
    daddu r5, r23, r0
    daddu r6, r22, r0
    j applyMove

moveBack:
    ld r4, walkSpeed(r0)
    dsubu r4, r0, r4
    daddu r5, r23, r0
    daddu r6, r22, r0
    j applyMove

moveLeft:
    ld r4, walkSpeed(r0)
    dsubu r4, r0, r4
    daddu r5, r22, r0
    dsubu r6, r0, r23
    j applyMove

moveRight:
    ld r4, walkSpeed(r0)
    daddu r5, r22, r0
    dsubu r6, r0, r23

applyMove:
    daddi r7, r0, 10000
    dmul r8, r5, r4
    ddiv r8, r8, r7
    daddu r20, r20, r8
    dmul r8, r6, r4
    ddiv r8, r8, r7
    daddu r21, r21, r8
    j renderFrame

turnLeft:
    daddi r4, r0, -1
    j rotateYaw

turnRight:
    daddi r4, r0, 1

rotateYaw:
    ld r6, turnSpeed(r0)
    dmul r5, r6, r6
    daddi r7, r0, 9999
    daddu r5, r5, r7
    daddi r7, r0, 20000
    ddiv r5, r5, r7
    daddi r7, r0, 10000
    dsubu r5, r7, r5
    daddi r7, r0, 10000
    dmul r8, r22, r5
    dmul r9, r23, r6
    dmul r9, r9, r4
    dsubu r8, r8, r9
    ddiv r8, r8, r7
    dmul r9, r23, r5
    dmul r10, r22, r6
    dmul r10, r10, r4
    daddu r9, r9, r10
    ddiv r9, r9, r7
    daddu r22, r0, r8
    daddu r23, r0, r9
    j renderFrame

lookUp:
    daddi r4, r0, 3
    j changePitch

lookDown:
    daddi r4, r0, -3

changePitch:
    daddu r24, r24, r4
    daddi r4, r0, -60
    slt r5, r24, r4
    bnez r5, pitchClamp
    daddi r4, r0, 60
    slt r5, r4, r24
    beqz r5, renderFrame

pitchClamp:
    daddu r24, r0, r4

renderFrame:
    daddi r25, r0, scene
    ld r18, floorColor(r0)
    daddi r8, r0, 0
    daddi r9, r0, 120
    daddu r9, r9, r24
    daddi r10, r0, 320
    daddu r11, r0, r9
    daddi r12, r0, 320
    daddi r13, r0, 240
    jal writeTriangle
    daddi r8, r0, 0
    daddu r9, r0, r24
    daddi r9, r9, 120
    daddi r10, r0, 320
    daddi r11, r0, 240
    daddi r12, r0, 0
    daddi r13, r0, 240
    jal writeTriangle

    daddi r16, r0, 20
    daddi r17, r0, 520
    dsubu r4, r16, r20
    dsubu r5, r17, r21
    dmul r6, r4, r23
    dmul r7, r5, r22
    daddu r6, r6, r7
    daddi r7, r0, 10000
    ddiv r6, r6, r7
    daddu r8, r6, r0

    daddi r16, r0, 100
    daddi r17, r0, 380
    dsubu r4, r16, r20
    dsubu r5, r17, r21
    dmul r6, r4, r23
    dmul r7, r5, r22
    daddu r6, r6, r7
    daddi r7, r0, 10000
    ddiv r6, r6, r7
    daddu r9, r6, r0

    daddi r16, r0, -100
    daddi r17, r0, 260
    dsubu r4, r16, r20
    dsubu r5, r17, r21
    dmul r6, r4, r23
    dmul r7, r5, r22
    daddu r6, r6, r7
    daddi r7, r0, 10000
    ddiv r6, r6, r7
    daddu r10, r6, r0

    daddi r11, r0, 0
    daddi r12, r0, 1
    daddi r13, r0, 2
    slt r14, r8, r9
    beqz r14, sortRG
    daddu r15, r8, r0
    daddu r8, r9, r0
    daddu r9, r15, r0
    daddu r15, r11, r0
    daddu r11, r12, r0
    daddu r12, r15, r0
sortRG:
    slt r14, r8, r10
    beqz r14, sortRB
    daddu r15, r8, r0
    daddu r8, r10, r0
    daddu r10, r15, r0
    daddu r15, r11, r0
    daddu r11, r13, r0
    daddu r13, r15, r0
sortRB:
    slt r14, r9, r10
    beqz r14, sortDone
    daddu r15, r9, r0
    daddu r9, r10, r0
    daddu r10, r15, r0
    daddu r15, r12, r0
    daddu r12, r13, r0
    daddu r13, r15, r0
sortDone:
    sd r11, order0(r0)
    sd r12, order1(r0)
    sd r13, order2(r0)
    ld r19, order0(r0)
    jal drawSelected
    ld r19, order1(r0)
    jal drawSelected
    ld r19, order2(r0)
    jal drawSelected

    daddi r1, r0, 3
    sd r1, 0(r25)
    daddi r1, r0, -1
    sd r1, 8(r25)
    daddi r1, r0, 8
    sd r1, 16(r25)
    sd r1, 24(r25)
    daddi r1, r0, 6
    sd r1, 32(r25)
    daddi r1, r0, controlsText
    sd r1, 40(r25)
    daddi r25, r25, 48
    sd r0, 0(r25)
    daddi r1, r0, 11
    sd r1, 0(r30)
    j game

drawSelected:
    beqz r19, selectedRed
    daddi r8, r0, 1
    beq r19, r8, selectedGreen
    daddi r16, r0, -100
    daddi r17, r0, 260
    ld r18, cubeBlue(r0)
    ld r28, cubeBlueTop(r0)
    j drawCube

selectedGreen:
    daddi r16, r0, 100
    daddi r17, r0, 380
    ld r18, cubeGreen(r0)
    ld r28, cubeGreenTop(r0)
    j drawCube

selectedRed:
    daddi r16, r0, 20
    daddi r17, r0, 520
    ld r18, cubeRed(r0)
    ld r28, cubeRedTop(r0)
    j drawCube

drawCube:
    daddu r26, r31, r0
    dsubu r4, r16, r20
    dsubu r5, r17, r21
    dmul r6, r4, r23
    dmul r7, r5, r22
    daddu r6, r6, r7
    daddi r7, r0, 10000
    ddiv r6, r6, r7
    daddi r7, r0, 100
    slt r8, r6, r7
    bnez r8, cubeDone

    daddu r19, r18, r0
    daddu r18, r28, r0
    jal drawTop
    daddu r18, r19, r0

    slt r19, r16, r20
    beqz r19, cubeXminus
    daddi r19, r0, 3
    jal drawFace
    j cubeSelectZ

cubeXminus:
    daddi r19, r0, 2
    jal drawFace

cubeSelectZ:
    slt r19, r17, r21
    beqz r19, cubeZminus
    daddi r19, r0, 1
    jal drawFace
    j cubeDone

cubeZminus:
    daddi r19, r0, 0
    jal drawFace

cubeDone:
    jr r26

drawTop:
    daddu r27, r31, r0
    daddi r15, r16, -30
    daddi r29, r16, 30
    daddi r9, r17, -30
    daddi r10, r17, 30

    daddu r12, r15, r0
    daddi r13, r0, 60
    daddu r14, r9, r0
    jal projectVertex
    sd r1, point0X(r0)
    sd r2, point0Y(r0)

    daddu r12, r29, r0
    daddu r14, r9, r0
    jal projectVertex
    sd r1, point1X(r0)
    sd r2, point1Y(r0)

    daddu r12, r29, r0
    daddu r14, r10, r0
    jal projectVertex
    sd r1, point2X(r0)
    sd r2, point2Y(r0)

    daddu r12, r15, r0
    daddu r14, r10, r0
    jal projectVertex
    sd r1, point3X(r0)
    sd r2, point3Y(r0)

    ld r8, point0X(r0)
    ld r9, point0Y(r0)
    ld r10, point1X(r0)
    ld r11, point1Y(r0)
    ld r12, point2X(r0)
    ld r13, point2Y(r0)
    jal writeTriangle

    ld r8, point0X(r0)
    ld r9, point0Y(r0)
    ld r10, point2X(r0)
    ld r11, point2Y(r0)
    ld r12, point3X(r0)
    ld r13, point3Y(r0)
    jal writeTriangle
    jr r27

drawFace:
    daddu r27, r31, r0
    daddi r4, r16, -30
    daddi r5, r16, 30
    daddi r6, r17, -30
    daddi r7, r17, 30

    beqz r19, faceNearZ
    daddi r8, r0, 1
    beq r19, r8, faceFarZ
    daddi r8, r0, 2
    beq r19, r8, faceLeftX
    daddu r12, r5, r0
    daddu r14, r6, r0
    daddu r15, r5, r0
    daddu r29, r7, r0
    j projectFace

faceNearZ:
    daddu r12, r4, r0
    daddu r14, r6, r0
    daddu r15, r5, r0
    daddu r29, r6, r0
    j projectFace

faceFarZ:
    daddu r12, r5, r0
    daddu r14, r7, r0
    daddu r15, r4, r0
    daddu r29, r7, r0
    j projectFace

faceLeftX:
    daddu r12, r4, r0
    daddu r14, r7, r0
    daddu r15, r4, r0
    daddu r29, r6, r0

projectFace:
    daddi r13, r0, 0
    jal projectVertex
    sd r1, point0X(r0)
    sd r2, point0Y(r0)
    daddu r9, r12, r0
    daddu r10, r14, r0

    daddu r12, r15, r0
    daddi r13, r0, 0
    daddu r14, r29, r0
    jal projectVertex
    sd r1, point1X(r0)
    sd r2, point1Y(r0)

    daddu r12, r15, r0
    daddi r13, r0, 60
    daddu r14, r29, r0
    jal projectVertex
    sd r1, point2X(r0)
    sd r2, point2Y(r0)

    daddu r12, r9, r0
    daddi r13, r0, 60
    daddu r14, r10, r0
    jal projectVertex

    ld r8, point0X(r0)
    ld r9, point0Y(r0)
    ld r10, point2X(r0)
    ld r11, point2Y(r0)
    daddu r12, r1, r0
    daddu r13, r2, r0
    jal writeTriangle

    ld r8, point0X(r0)
    ld r9, point0Y(r0)
    ld r10, point1X(r0)
    ld r11, point1Y(r0)
    ld r12, point2X(r0)
    ld r13, point2Y(r0)
    jal writeTriangle
    jr r27

projectVertex:
    daddi r7, r0, 10000
    dsubu r3, r12, r20
    dsubu r4, r14, r21
    dmul r5, r3, r22
    dmul r6, r4, r23
    dsubu r5, r5, r6
    ddiv r5, r5, r7
    dmul r6, r3, r23
    dmul r8, r4, r22
    daddu r6, r6, r8
    ddiv r6, r6, r7

    daddi r8, r0, 140
    dmul r1, r5, r8
    ddiv r1, r1, r6
    daddi r1, r1, 160

    daddi r2, r13, -80
    dmul r2, r2, r8
    ddiv r2, r2, r6
    dsubu r2, r0, r2
    daddi r2, r2, 120
    daddu r2, r2, r24
    jr r31

writeTriangle:
    daddi r1, r0, 1
    sd r1, 0(r25)
    sd r18, 8(r25)
    sd r8, 16(r25)
    sd r9, 24(r25)
    sd r10, 32(r25)
    sd r11, 40(r25)
    sd r12, 48(r25)
    sd r13, 56(r25)
    daddi r25, r25, 64
    jr r31
