.data
shipX: .word 160
fleetX: .word 60
fleetY: .word 40
fleetDirection: .word 1
bulletActive: .word 0
bulletX: .word 0
bulletY: .word 0
score: .word 0
invaderAlive: .word 1, 1, 1, 1, 1
shipColor: .word 0xFF55CCFF
bulletColor: .word 0xFFFFFFFF
invaderColor: .word 0xFF55FF55
hiddenColor: .word 0xFF101820
controlsText: .asciiz "A/D MOVE\nSPACE SHOOT"

.org 0x200
scene: .space 448
helpCommand: .word 3, 0xFFFFFFFF, 8, 8, 6, 0
.word 0

.text
main:
    lui r30, 1
    daddi r1, r0, controlsText
    sd r1, helpCommand+40(r0)
    j renderFrame

game:
    daddi r1, r0, 10
    sd r1, 0(r30)
    ld r2, 8(r30)

    daddi r3, r0, 97
    beq r2, r3, moveLeft
    daddi r3, r0, 65
    beq r2, r3, moveLeft
    daddi r3, r0, 100
    beq r2, r3, moveRight
    daddi r3, r0, 68
    beq r2, r3, moveRight
    daddi r3, r0, 32
    beq r2, r3, fireBullet
    j updateFleet

moveLeft:
    ld r4, shipX(r0)
    daddi r4, r4, -5
    daddi r5, r0, 12
    slt r6, r4, r5
    beqz r6, saveLeft
    daddu r4, r0, r5
saveLeft:
    sd r4, shipX(r0)
    j updateFleet

moveRight:
    ld r4, shipX(r0)
    daddi r4, r4, 5
    daddi r5, r0, 308
    slt r6, r5, r4
    beqz r6, saveRight
    daddu r4, r0, r5
saveRight:
    sd r4, shipX(r0)
    j updateFleet

fireBullet:
    ld r4, bulletActive(r0)
    bnez r4, updateFleet
    daddi r4, r0, 1
    sd r4, bulletActive(r0)
    ld r5, shipX(r0)
    sd r5, bulletX(r0)
    daddi r5, r0, 204
    sd r5, bulletY(r0)

updateFleet:
    ld r7, fleetX(r0)
    ld r8, fleetDirection(r0)
    daddu r7, r7, r8
    daddi r9, r0, 140
    slt r10, r9, r7
    beqz r10, checkFleetLeft
    daddu r7, r0, r9
    daddi r8, r0, -1
    j dropFleet

checkFleetLeft:
    daddi r9, r0, 20
    slt r10, r7, r9
    beqz r10, fleetStepDone
    daddu r7, r0, r9
    daddi r8, r0, 1
    j dropFleet

dropFleet:
    ld r11, fleetY(r0)
    daddi r9, r0, 8
    daddu r11, r11, r9
    sd r11, fleetY(r0)

fleetStepDone:
    sd r7, fleetX(r0)
    sd r8, fleetDirection(r0)
    j updateBullet

updateBullet:
    ld r4, bulletActive(r0)
    beqz r4, renderFrame
    ld r5, bulletY(r0)
    daddi r5, r5, -6
    sd r5, bulletY(r0)
    slt r6, r5, r0
    bnez r6, bulletOff

    ld r7, fleetY(r0)
    slt r6, r5, r7
    bnez r6, renderFrame
    daddi r8, r7, 12
    slt r6, r8, r5
    bnez r6, renderFrame

    daddi r12, r0, 0
    daddi r13, r0, invaderAlive
    ld r14, bulletX(r0)

checkInvader:
    ld r4, 0(r13)
    beqz r4, nextInvader
    dsll r9, r12, 5
    ld r10, fleetX(r0)
    daddu r10, r10, r9
    slt r6, r14, r10
    bnez r6, nextInvader
    daddi r11, r10, 18
    slt r6, r11, r14
    bnez r6, nextInvader

    sd r0, 0(r13)
    sd r0, bulletActive(r0)
    ld r4, score(r0)
    daddi r4, r4, 1
    sd r4, score(r0)
    j renderFrame

nextInvader:
    daddi r12, r12, 1
    daddi r13, r13, 8
    slti r6, r12, 5
    bnez r6, checkInvader
    j renderFrame

bulletOff:
    sd r0, bulletActive(r0)

renderFrame:
    daddi r15, r0, scene

    ld r4, shipX(r0)
    ld r17, shipColor(r0)
    daddu r18, r4, r0
    daddi r19, r0, 208
    daddi r20, r4, -10
    daddi r21, r0, 228
    daddi r22, r4, 10
    daddu r23, r0, r21
    jal writeTriangle

    ld r4, bulletActive(r0)
    beqz r4, hiddenBullet
    ld r17, bulletColor(r0)
    j drawBullet

hiddenBullet:
    ld r17, hiddenColor(r0)

drawBullet:
    ld r18, bulletX(r0)
    ld r19, bulletY(r0)
    daddi r20, r18, -2
    daddi r21, r19, 7
    daddi r22, r18, 2
    daddu r23, r0, r21
    jal writeTriangle

    daddi r12, r0, 0
    daddi r13, r0, invaderAlive

drawInvader:
    ld r4, 0(r13)
    beqz r4, hiddenInvader
    ld r17, invaderColor(r0)
    j drawInvaderShape

hiddenInvader:
    ld r17, hiddenColor(r0)

drawInvaderShape:
    dsll r18, r12, 5
    ld r4, fleetX(r0)
    daddu r18, r18, r4
    ld r19, fleetY(r0)
    daddi r19, r19, 12
    daddi r20, r18, 9
    ld r21, fleetY(r0)
    daddi r22, r18, 18
    daddu r23, r0, r19
    jal writeTriangle

    daddi r12, r12, 1
    daddi r13, r13, 8
    slti r4, r12, 5
    bnez r4, drawInvader

    daddi r1, r0, 11
    sd r1, 0(r30)
    j game

writeTriangle:
    daddi r16, r0, 1
    sd r16, 0(r15)
    sd r17, 8(r15)
    sd r18, 16(r15)
    sd r19, 24(r15)
    sd r20, 32(r15)
    sd r21, 40(r15)
    sd r22, 48(r15)
    sd r23, 56(r15)
    daddi r15, r15, 64
    jr r31
