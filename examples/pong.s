.data
playerY: .word 96
computerY: .word 96
ballX: .word 156
ballY: .word 116
ballVx: .word 3
ballVy: .word 2
playerScore: .word 0
computerScore: .word 0
playerColor: .word 0xFF55CCFF
computerColor: .word 0xFFFF6655
ballColor: .word 0xFFFFFFFF
controlsText: .asciiz "W/S MOVE PADDLE"

.org 0x200
scene: .space 128
computerRect: .space 128
ballRect: .space 128
helpCommand: .word 3, 0xFFFFFFFF, 8, 8, 6, 0
.word 0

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

    daddi r3, r0, 119
    beq r2, r3, playerUp
    daddi r3, r0, 115
    beq r2, r3, playerDown
    j update

playerUp:
    ld r4, playerY(r0)
    daddi r4, r4, -4
    slt r5, r4, r0
    beqz r5, savePlayerUp
    daddi r4, r0, 0
savePlayerUp:
    sd r4, playerY(r0)
    j update

playerDown:
    ld r4, playerY(r0)
    daddi r4, r4, 4
    daddi r5, r0, 192
    slt r6, r5, r4
    beqz r6, savePlayerDown
    daddu r4, r0, r5
savePlayerDown:
    sd r4, playerY(r0)

update:
    ld r7, ballX(r0)
    ld r8, ballY(r0)
    ld r9, ballVx(r0)
    ld r10, ballVy(r0)
    daddu r7, r7, r9
    daddu r8, r8, r10

    slt r11, r8, r0
    beqz r11, wallTopDone
    daddi r8, r0, 0
    daddi r10, r0, 2
wallTopDone:
    daddi r11, r0, 232
    slt r12, r11, r8
    beqz r12, wallBottomDone
    daddu r8, r0, r11
    daddi r10, r0, -2
wallBottomDone:

    ld r4, playerY(r0)
    daddu r12, r8, r0
    daddi r12, r12, 4
    slt r11, r9, r0
    beqz r11, checkRightPaddle
    daddi r11, r0, 29
    slt r11, r7, r11
    beqz r11, checkRightPaddle
    slt r11, r12, r4
    bnez r11, playerMissed
    daddi r13, r4, 48
    slt r11, r13, r12
    bnez r11, playerMissed
    daddi r9, r0, 3
    j paddleBounce

checkRightPaddle:
    ld r4, computerY(r0)
    slt r11, r0, r9
    beqz r11, checkScore
    daddi r11, r0, 283
    slt r11, r11, r7
    beqz r11, checkScore
    slt r11, r12, r4
    bnez r11, computerMissed
    daddi r13, r4, 48
    slt r11, r13, r12
    bnez r11, computerMissed
    daddi r9, r0, -3
    j paddleBounce

paddleBounce:
    daddi r13, r4, 16
    slt r11, r12, r13
    beqz r11, bounceLower
    daddi r10, r0, -3
    j saveBall
bounceLower:
    daddi r13, r4, 32
    slt r11, r13, r12
    beqz r11, saveBall
    daddi r10, r0, 3
    j saveBall

playerMissed:
    ld r5, computerScore(r0)
    daddi r5, r5, 1
    sd r5, computerScore(r0)
    daddi r7, r0, 156
    daddi r8, r0, 116
    daddi r9, r0, 3
    daddi r10, r0, 2
    j saveBall

computerMissed:
    ld r5, playerScore(r0)
    daddi r5, r5, 1
    sd r5, playerScore(r0)
    daddi r7, r0, 156
    daddi r8, r0, 116
    daddi r9, r0, -3
    daddi r10, r0, -2
    j saveBall

checkScore:
    slt r11, r7, r0
    bnez r11, playerMissed
    daddi r11, r0, 312
    slt r11, r11, r7
    bnez r11, computerMissed

saveBall:
    sd r7, ballX(r0)
    sd r8, ballY(r0)
    sd r9, ballVx(r0)
    sd r10, ballVy(r0)

    ld r4, computerY(r0)
    daddi r12, r4, 24
    slt r13, r8, r12
    bnez r13, computerUp
    daddi r12, r12, 1
    slt r13, r12, r8
    bnez r13, computerDown
    j render

computerUp:
    daddi r4, r4, -2
    slt r13, r4, r0
    beqz r13, saveComputer
    daddi r4, r0, 0
    j saveComputer

computerDown:
    daddi r4, r4, 2
    daddi r13, r0, 192
    slt r14, r13, r4
    beqz r14, saveComputer
    daddu r4, r0, r13

saveComputer:
    sd r4, computerY(r0)

render:
    daddi r15, r0, 1
    daddi r16, r0, scene
    daddi r17, r0, 20
    ld r18, playerY(r0)
    daddi r19, r0, 8
    daddi r20, r0, 48
    ld r21, playerColor(r0)
    jal drawRect

    daddi r16, r0, computerRect
    daddi r17, r0, 292
    ld r18, computerY(r0)
    daddi r19, r0, 8
    daddi r20, r0, 48
    ld r21, computerColor(r0)
    jal drawRect

    daddi r16, r0, ballRect
    ld r17, ballX(r0)
    ld r18, ballY(r0)
    daddi r19, r0, 8
    daddi r20, r0, 8
    ld r21, ballColor(r0)
    jal drawRect
    daddi r1, r0, 11
    sd r1, 0(r30)
    j game

drawRect:
    daddu r22, r17, r19
    daddu r23, r18, r20
    sd r15, 0(r16)
    sd r21, 8(r16)
    sd r17, 16(r16)
    sd r18, 24(r16)
    sd r22, 32(r16)
    sd r18, 40(r16)
    sd r22, 48(r16)
    sd r23, 56(r16)
    sd r15, 64(r16)
    sd r21, 72(r16)
    sd r17, 80(r16)
    sd r18, 88(r16)
    sd r22, 96(r16)
    sd r23, 104(r16)
    sd r17, 112(r16)
    sd r23, 120(r16)
    jr r31
