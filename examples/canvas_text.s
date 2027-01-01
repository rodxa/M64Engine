.data
helloWorld: .asciiz "hello world"
posX: .word 10
posY: .word 10
velocityX: .word 3
velocityY: .word 2
maxX: .word 200
maxY: .word 210
screensaverHelp: .asciiz "BOUNCING TEXT\nNO INPUT NEEDED"

.org 0x200
canvasText: .word 3, 0xFFFFFFFF, 10, 10, 24, 0
helpCommand: .word 3, 0xFFFFFFFF, 8, 8, 6, 0
.word 0

.text
main:
    daddi r1, r0, helloWorld
    sd r1, canvasText+40(r0)
    daddi r1, r0, screensaverHelp
    sd r1, helpCommand+40(r0)
    lui r30, 1

frame:
    ld r1, posX(r0)
    ld r2, posY(r0)
    ld r3, velocityX(r0)
    ld r4, velocityY(r0)
    daddu r1, r1, r3
    daddu r2, r2, r4

    slt r5, r1, r0
    beqz r5, checkRight
    daddi r1, r0, 0
    dsubu r3, r0, r3

checkRight:
    ld r5, maxX(r0)
    slt r6, r5, r1
    beqz r6, checkTop
    daddu r1, r5, r0
    dsubu r3, r0, r3

checkTop:
    slt r5, r2, r0
    beqz r5, checkBottom
    daddi r2, r0, 0
    dsubu r4, r0, r4

checkBottom:
    ld r5, maxY(r0)
    slt r6, r5, r2
    beqz r6, saveFrame
    daddu r2, r5, r0
    dsubu r4, r0, r4

saveFrame:
    sd r1, posX(r0)
    sd r2, posY(r0)
    sd r3, velocityX(r0)
    sd r4, velocityY(r0)
    sd r1, canvasText+16(r0)
    sd r2, canvasText+24(r0)
    daddi r5, r0, 11
    sd r5, 0(r30)
    j frame
