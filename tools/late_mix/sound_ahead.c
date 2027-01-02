/* SlippWii: an online game's sound before the rollback engine has interrupts off. In the codeset with late_mix.s, which
 * says how the sound is mixed; the engine calls it (rollback.c, sound_ahead). Built by tools/pic_code.py. */
typedef unsigned int u32;
typedef int s32;
typedef unsigned short u16;

#define OS_CURRENT_CONTEXT 0x800000D4u
#define OS_DISABLE_SCHEDULER ((s32 (*)(void))0x8034AD48u)
#define OS_ENABLE_SCHEDULER ((s32 (*)(void))0x8034AD88u)
#define DSP_CR ((volatile u16 *)0xCC00500Au)
#define DSP_CR_AID 8u			/* the AI's interrupt waits */
#define AI_DMA_ADDR_LOW ((volatile u16 *)0xCC005032u)
#define AI_DMA_LEN ((volatile u16 *)0xCC005036u)	/* in pieces of 32 bytes, 250 us; the top bit: on */
#define AI_DMA_LEFT ((volatile u16 *)0xCC00503Au)
#define AI_HALF 10u
#define AID_HANDLER ((void (*)(s32, void *))0x803509C0u)	/* __AIDHandler: with its own context, as the OS calls it */
#define AX_OUT_FRAME ((volatile u32 *)0x804D7538u)
#define AX_DSP_READY ((volatile u32 *)0x804D753Cu)
#define AX_MIX_AHEAD ((volatile u32 *)0x804D7554u)	/* late_mix.s: AHEAD */
#define SOUND_AHEAD_LEFT 6u		/* pieces: the DSP's start is this near, and a load of 2.3 ms would put it off by over 0.8 */

/* A load or save is about to have interrupts off, mostly for 1 to 2.3 ms (late_mix.s has the longest). An online game's sound is mixed late (late_mix.s),
 * with 2.5 ms to do it in: put off by a load, it would crackle. So a block due soon is mixed now (it gains less, and is
 * never later than in Melee's order), and an interrupt that waits already is taken. Interrupts off. */
void sound_ahead(void)
{
	void *context = *(void **)OS_CURRENT_CONTEXT;
	u32 second, left;
	if ((*AI_DMA_LEN & 0x7FFF) != AI_HALF)
		return;
	OS_DISABLE_SCHEDULER();
	if (*DSP_CR & DSP_CR_AID)
		AID_HANDLER(5, context);
	second = (0x804AC180u + *AX_OUT_FRAME * 0x280 + 0x140) & 0xFFFF;
	/* (the first half playing, the second handed over, the next block not mixed, the DSP free) */
	left = *AI_DMA_LEFT & 0x7FFF;
	if ((*AI_DMA_LEN & 0x7FFF) == AI_HALF && *AI_DMA_ADDR_LOW == second && *AX_DSP_READY == 1 &&
	    left <= SOUND_AHEAD_LEFT && !(*DSP_CR & DSP_CR_AID)) {
		*AX_MIX_AHEAD = 1;	/* (late_mix.s clears it) */
		AID_HANDLER(5, context);
	} else {
		left = 0x7FFF;
	}
	/* (a half that ended meanwhile: its interrupt waits, or came just before the handler cleared it and is lost) */
	if ((*DSP_CR & DSP_CR_AID) || (*AI_DMA_LEFT & 0x7FFF) > left)
		AID_HANDLER(5, context);
	OS_ENABLE_SCHEDULER();
	/* The sound's floats leave the game's own in its context, for its next use of them to bring back. That is now: a load
	 * may put back the memory they are in. */
	__asm__ volatile("fmr 0,0");
}
