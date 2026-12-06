; scankeys.asm - Commodore 64 test/demo keyboard scan
; Copyright (c) 2026 by David Van Wagner ALL RIGHTS RESERVED
; MIT LICENSE
; github.com/davervw
; www.davevw.com

V2PRTB=$9120 ; VIA#1 Data Port Register B
V2APRA=$9121 ; VIA#1 Data Port Register A
V2DDRB=$dc02 ; VIA#1 Data Direction Register B (controls port A lines whether in[0]/out[1])
V2DDRA=$dc03 ; VIA#1 Data Direction Register A (controls port B lines whether in[0]/out[1])

CHROUT=$ffd2 ; KERNAL jump table character out
JMPPLOT=$fff0 ; KERNAL jump table PLOT get(SEC)/set(CLC) cursor position row .X, column .Y

videopage=$288 ; 648 decimal, usually either 30 or 16
; colorpage ; $94(0) or $96(1) based on bit 1(value 2) of $288
zvideo=$fb
ptr=$fd
clearscreen=147
shiftscancode=$25
scancode=$26
found=$27
savex=$28
computedshift=$29
savescancode=$2a
keycounter=$ff
curkey=$cb
shiftstate=$28d
; unused $02
keydecode = $028f
mapptr = $f5 ; low, and $f6 high

*=$1400
	; draw static strings on screen
	lda #147
	jsr CHROUT
	ldx #<static_text
	ldy #>static_text
	jsr textsat

	; initialize I/O
	sei ; set interrupt disable and leave disabled (diallow IRQs such as scanning keyboard, but NMI [RESTORE] still works)
	ldx #$ff
	stx V2DDRB ; set port B as 8 outputs
	inx
	stx V2DDRA ; set port A as 8 inputs

	jsr getkbdmatrix

	lda videopage
	sta zvideo+1

	sei
--- lda #0
	sta keycounter
	sta computedshift
	lda #64
	sta curkey
	sta shiftscancode
	lda #$ff
	sta found
	ldx #$07
	lda #$fe
	sta $9120
--  ldy video_offsets, x
	sty zvideo
	ldy #$07
-   lda $9121
	cmp $9121
	bne -
-   lsr
	pha
	jsr displaykey
	inc keycounter
	pla
	dey
	bpl -
	dex
	sec
	rol $9120
	bcs --
	lda #$f7
	sta $9120
-   lda $9121
	cmp $9121
	bne -
	jsr displayvalues
	jmp ---

; INPUT: zvideo pointer already setup, .Y is column, .C is whether key is pressed
; OUTPUT: updates character on video screen
; saves/restores .X
displaykey:	; display key if pressed or space if none
	lda #' '
	bcs ++
	lda keycounter
	sta scancode
	jsr checkifshift
	beq +
	sta curkey
	stx savex
	ldx keycounter
	jsr lookupascii
	sta found
	txa
	ldx savex
+	jsr lookupkey
++  sta (zvideo),y
	rts

displayvalues: ; display scan code, PETSCII key, and shift mode
	; display scan code
	lda #<(11*22)
	sta ptr
	lda #>(11*22)
	clc
	adc videopage
	sta ptr+1
	lda curkey
	cmp #64
	bne +
	lda shiftscancode
+	pha
	ldy #3
	jsr display_hex
	pla
	ldy #8
	jsr display_decimal_two_digits

	; display key (PETSCII)
	lda #<(13*22)
	sta ptr
	lda #>(13*22)
	clc
	adc videopage
	sta ptr+1
	lda found
	ldy #3
	jsr display_hex
	lda found
	ldy #7
	jsr display_decimal_three_digits

	; display shift binary and value
	lda #<(15*22)
	sta ptr
	lda #>(15*22)
	clc
	adc videopage
	sta ptr+1
	lda computedshift
	jsr to_reverse_hex ; even though decimal
	ldy #9
	sta (ptr),y
	ldx #3
	ldy #5
-	lsr
	pha
	lda #$B0
	adc #0
	sta (ptr),y
	pla
	dey
	dex
	bne -

	rts

display_decimal_three_digits:
	jsr div10
	pha
	txa
	jsr div10
	pha
	txa
	jsr to_reverse_hex ; even though decimal
	sta (ptr),y
	pla
	jsr to_reverse_hex ; even though decimal
	iny
	sta (ptr),y
	pla
	jsr to_reverse_hex ; even though decimal
	iny
	sta (ptr),y
	rts

display_decimal_two_digits:
	jsr div10
	pha
	txa
	jsr to_reverse_hex ; even though decimal
	sta (ptr),y
	pla
	jsr to_reverse_hex ; even though decimal
	iny
	sta (ptr),y
	rts

display_hex:
	pha
	lsr
	lsr
	lsr
	lsr
	jsr to_reverse_hex
	sta (ptr),y	
	pla
	and #$0f
	jsr to_reverse_hex
	iny
	sta (ptr),y
	rts

to_reverse_hex:
	ora #$B0
	cmp #$BA
	bcc +
	sbc #$39
+	rts

; INPUT: A is scancode to process
; does not modify X/Y registers
checkifshift:
    stx savex
	ldx scancode
	stx savescancode
	sta scancode
	jsr lookupascii
	cmp #1
	beq +
	cmp #2
	beq +
	cmp #4
	beq +
	cmp #8
	beq +
	cmp #16
	bne ++
+	php ; save Z set
	ora computedshift
    sta computedshift
	lda scancode
	sta shiftscancode
	ldx savex ; because lookupkey saves/restores x as well
	jsr lookupkey
	jmp +++
++  php ; save Z clear
    lda keycounter
+++	ldx savescancode
	stx scancode
    ldx savex
	plp ; restore Z
	rts

lookupascii:
    ldx scancode
kbdmatrix=*+1
	lda $FFFF, x	; address will be modified in place by getkbdmatrix
	rts

lookupkey:
	stx savex
	jsr lookupascii
	cmp #$20
	bcs +
	cmp #1
	bne +
	lda #$9E ; Reverse up arrow
	bne ++
+	cmp #2
	bne +
	lda #'='+128
	bne ++
+	cmp #4
	bne +
	lda #$5F ; upper right triangle shape
	bne ++
+	cmp #$20
	bne +
	lda #$A0
	bne ++
+	bcs +
	ora #$80
	bne ++
+	cmp #$80
	bcc +
	ora #$40
	bne ++
+	cmp #$40
	bcc ++
	eor #$40	
++	ldx savex
	rts

div10: ; take A and divide by 10, remainder in A, answer in X
	ldx #0
-	cmp #10
	bcc +
	sbc #10
	inx
	bne -
+	rts

; INPUT: .x, .y low and high addresses of first data starting with column, row, then zero delimited text
; OUTPUT: positions cursor and jumps into strout to display string, repeats until column >= 128
; RETURNS: N flag set
textsat:
-	jsr textat
	bmi +
	tya
	ldy ptr+1
	sec ; so can advance one more past zero
	adc ptr
	tax
	bcc -
	iny
	bne -
+	rts

; INPUT: .x, .y low and high addresses of data starting with column, row, then zero delimited text
; OUTPUT: positions cursor and jumps into strout to display string
; RETURNS: N flag set if column >= 128
textat:
	stx ptr
	sty ptr+1
	ldy #1
	lda (ptr),y
	bmi +
	tax
	dey
	lda (ptr),y
	bmi +
	tay
	clc
	jsr JMPPLOT
	ldy #2
	jmp ++
+	rts

; INPUT: .a, .x low and high addresses of zero delimited text (string)
; OUTPUT: outputs string using CHROUT
strout:
	sta ptr
	stx ptr+1
	ldy #0
++  ; entry point from textat
-	lda (ptr),y
	beq +
	jsr CHROUT
	iny
	bne -
	inc ptr+1
	bne -
+	rts

getkbdmatrix:
 	sei
	lda shiftstate
	pha
	lda curkey
	pha
	lda #0
	sta shiftstate
	lda #$40
	sta curkey
	jsr getmap
	ldx mapptr
	ldy mapptr+1
	stx kbdmatrix
	sty kbdmatrix+1
	pla
	sta curkey
	pla
	sta shiftstate
	cli
	rts

getmap:
	jmp ($028f)

video_offsets: ; offsets into video memory for displaying keyboard matrix
    !byte 46,68,90,112,134,156,178,200

static_text: 
	!byte 0, 21
	!text 18," SCANKEY20 (C) 2026   "
	!text 18," BY DAVID VAN WAGNER ", 157, 148, 32
	!byte 0

	!text 4, 0, "9121", 0
	!text 0, 4, "9", 0
	!text 0, 5, "1", 0
	!text 0, 6, "2", 0
	!text 0, 7, "0", 146, 0
	!text 2, 1, "76543210", 0
	!text 1, 2, "0        ", 0
	!text 1, 3, "1        ", 0
	!text 1, 4, "2        ", 0
	!text 1, 5, "3        ", 0
	!text 1, 6, "4        ", 0
	!text 1, 7, "5        ", 0
	!text 1, 8, "6        ", 0
	!text 1, 9, "7        ", 146,0

	!text 2, 11, "$    #   INDEX", 0
	!text 2, 13, "$   #    KEY", 0  
	!text 2, 15, "%     #  SHIFT", 18, 0
	!byte 255 ; high bit set terminator of column, row strings
