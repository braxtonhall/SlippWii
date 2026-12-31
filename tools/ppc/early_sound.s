# SlippWii: in an online game, a sound starts one block (5 ms) sooner.
#
# At 1 delay frame an action's sound came about 12 ms later online than offline (measured
# 2026-12-30: 11 and 13 ms in two pairs of recordings), as the delay frame puts off
# the game's frame, and the sound with it. This takes 5 ms of that back.
#
# Melee's sound driver works in blocks of 5 ms. At each, __AXOutNewFrame (0x80359724, NTSC 1.02):
#
#	80359750: mr r3, r30			<- here
#	80359754: bl __AXSyncPBs		the voices as they are go to the DSP, which mixes the block
#	...
#	803597bc: lwz r12, -0x4158(r13)		__AXUserFrameCallback: HSD_SynthCallback, which starts
#	803597c0: cmplwi r12, 0			the sounds the game has asked for
#	803597c4: beq 803597d0
#	803597c8: mtlr r12
#	803597cc: blrl
#
# So a sound the callback starts misses the block just sent, and waits for the next. In an online
# game the callback is called here instead, before the voices go. The word at 803597bc is
# lwz r12, 8(r1) (build_online_boot.py): the callback still to call after, which this leaves in a
# word of the function's frame that it does not use: 0 when it has been called here. One choice a
# block, so each block calls it once, wherever a game starts or ends.
#
# What the callback sees of a voice (that it has ended, where a music stream is) is one block older
# than in Melee's order. A sound that ends frees its voice 5 ms later. The music's next piece is
# set up as the stream enters the one before it, and the shortest on the disc is 22 ms (ff_dk.hps).
#
# Offline and in the menus nothing changes: the callback is called where Melee calls it.
#
# An online game: as rollback.c has it, 0x80479D30 (the mode) 8 and 0x80479D33 (the scene) 2.
#
# Gecko C2 at 0x80359750, in the sound's interrupt: r0, r3-r12, ctr and lr are free.

	lis	r11, 0x8048
	lwz	r0, -0x62D0(r11)		# 0x80479D30
	rlwinm	r0, r0, 8, 16, 31		# the scene, then the mode
	cmplwi	r0, 0x0208
	lwz	r12, -0x4158(r13)		# __AXUserFrameCallback
	bne	1f
	cmplwi	r12, 0
	beq	1f
	mtctr	r12
	bctrl
	li	r12, 0
1:	stw	r12, 8(r1)
	mr	r3, r30				# the replaced instruction
