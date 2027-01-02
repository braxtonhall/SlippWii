# SlippWii: in an online game, the DSP mixes each block of sound 2.5 ms later, so a sound starts 2.5 ms sooner.
#
# Melee's sound driver hands the AI blocks of 5 ms. As one starts to play, its interrupt has the DSP mix
# the next: a sound asked for just after waits for the block after that. Here a block is handed over as two
# halves, so the interrupt comes every 2.5 ms, and the DSP is started at the second. It then has 2.5 ms
# for what had 5: one that takes longer is a click. On a Wii (13 games on 1.10.0-beta.4, 2027-01-02) 27 of
# 400,282 blocks ended late, not counting those with a load or save under way; most took 0.5 to 1 ms.
#
# Halves, no later: one that is not followed in time plays twice, so each must be longer than the longest
# stretch with interrupts off: a load or save. With one opponent the longest of 80,747 was 2.86 ms, sound_ahead's
# own mix included, and 2 games of 25 had any over 2.5 (logs of 2027-01-01 and 02). Teams' and Party's are longer, and
# not measured with this (docs/INPUT_DELAY.md, "Sound"). Before such a
# stretch the engine has the block mixed at once if its time would come in it (sound_ahead.c).
#
# There is no state here to go wrong. The AI's registers say what was handed over last, and is playing now:
# its length, and which half of which buffer. __AXOutFrame (f) says which buffer: with a block's first or
# second half playing, f is that block's until __AXOutNewFrame has had the next mixed, then the next's.
# So any order of interrupts, and an online game's start or end at any point, goes on from where it is.
#
# AI_CALLBACK: Gecko C2 at 0x803598AC, __AXOutAiCallback's entry (mflr r0), built by tools/pic_code.py with
#	sound_ahead.c. Its second word is a branch to sound_ahead: the engine finds it there (rollback.c), whose own
#	region has no room for it.
# Without: Gecko C2 at 0x80359818, __AXOutNewFrame's bl AIInitDMA(r3 = the next block, r4 = 0x280).
#
# Many sounds at once take the DSP longer. AX counts what the last block's took: past a quarter of a block's
# cycles, the next is mixed as its time in Melee's order comes, with its second half already handed over. It
# gains nothing then, and AX drops no sound that it does not drop offline. A quarter, as the count is a block old and
# low: in Melee's demo matches (Dolphin, its DSP emulated in full, 2026-12-31) blocks under it took up to 215,000
# cycles, 1.8 ms of a Wii's DSP; with two fifths, 305,000, 2.5 ms.
#
# r0, r3-r12, ctr and cr are free; lr too at the second. ANY (tests in Dolphin): in every scene. Offline and in the menus: whole blocks, as Melee's.

	.set	AI_INIT_DMA, 0x80350428
	.set	AX_OUT_BUFFER, 0x804AC180	# 2 x 0x280 bytes
	.set	HALF, 0x140
	.set	AX_OUT_FRAME, -0x4168		# r13: __AXOutFrame
	.set	AX_READY, -0x4164		# r13: __AXOutDspReady: 1, the DSP is free
	.set	AX_MAX_CYCLES, -0x4120		# r13: __AXMaxDspCycles, a block's 5 ms
	.set	AX_CYCLES, -0x411C		# r13: __AXRecDspCycles, the last block's
	.set	AHEAD, -0x414C			# r13: 0x804D7554, no variable of the game's, in no savestate (sound_ahead.c): 1, a
						# block is being mixed ahead, the second half before it handed over already

.macro ONLINE					# eq: an online game (as early_sound.s has it)
	lis	r11, 0x8048
	lwz	r0, -0x62D0(r11)		# 0x80479D30
	rlwinm	r0, r0, 8, 16, 31		# the scene, then the mode
	cmplwi	r0, 0x0208
.ifdef ANY
	cmpw	r0, r0
.endif
.endm

.ifdef AI_CALLBACK
	.section .pic_start, "ax"
	b	callback
	b	sound_ahead
callback:
	lis	r12, 0xCC00
	lhz	r0, 0x5036(r12)			# the length, in 32 bytes
	clrlwi	r0, r0, 17
	cmplwi	r0, HALF / 32
	bne	mix				# a whole block: as Melee has it
	lwz	r3, AX_OUT_FRAME(r13)
	mulli	r3, r3, HALF * 2
	addis	r3, r3, AX_OUT_BUFFER@ha
	addi	r3, r3, AX_OUT_BUFFER@l		# f's block
	li	r4, HALF
	lhz	r5, 0x5032(r12)			# the address, its low half
	clrlwi	r6, r3, 16
	cmplw	r5, r6
	beq	first
	addi	r6, r6, HALF
	cmplw	r5, r6
	beq	mix				# its second half, the next block not mixed yet
	ONLINE					# mixed ahead: only hand it over
	beq	hand
	li	r4, HALF * 2
	b	hand
first:	addi	r3, r3, HALF
	lwz	r0, AX_READY(r13)
	cmplwi	r0, 1
	bne	hand
	lwz	r5, AX_CYCLES(r13)
	slwi	r5, r5, 2
	lwz	r6, AX_MAX_CYCLES(r13)
	cmplw	r5, r6
	ble	hand
	mflr	r0				# many sounds: the second half handed over, and the next block mixed now
	stw	r0, 4(r1)
	stwu	r1, -0x10(r1)
	lis	r12, AI_INIT_DMA@h
	ori	r12, r12, AI_INIT_DMA@l
	mtctr	r12
	bctrl
	lwz	r0, 0x14(r1)
	addi	r1, r1, 0x10
	mtlr	r0
	li	r0, 1
	stw	r0, AHEAD(r13)
	b	mix
hand:	lis	r12, AI_INIT_DMA@h
	ori	r12, r12, AI_INIT_DMA@l
	mtctr	r12
	bctr					# (back to __AXOutAiCallback's caller)
mix:	b	tail

	.section .pic_tail, "ax"
	.global tail
tail:	mflr	r0				# the replaced instruction

.else
	lwz	r0, AHEAD(r13)
	li	r5, 0
	stw	r5, AHEAD(r13)
	cmpwi	r0, 0
	bne	2f				# mixed ahead: the block playing has its second half to come
	ONLINE
	bne	1f
	li	r4, HALF
1:	lis	r12, AI_INIT_DMA@h
	ori	r12, r12, AI_INIT_DMA@l
	mtctr	r12
	bctrl
2:

.endif
