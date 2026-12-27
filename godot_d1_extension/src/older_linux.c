/*
 * For the Linux package (plan item 22): the four functions that this machine's C library has in a newer version than a
 * player's may have. With them the package runs from glibc 2.35 on (Ubuntu 22.04, Debian 12); tools/check_desktop.py
 * refuses one that needs more. They stay inside the library.
 */
#include <stdint.h>
#include <unistd.h>
#include <xmmintrin.h>

#define INSIDE __attribute__((visibility("hidden")))

extern long strtol_of_old(const char *text, char **end, int base) __asm__("strtol");
extern unsigned long strtoul_of_old(const char *text, char **end, int base) __asm__("strtoul");

/* glibc 2.38: also reads "0b101" */
INSIDE long __isoc23_strtol(const char *text, char **end, int base)
{
	return strtol_of_old(text, end, base);
}

INSIDE unsigned long __isoc23_strtoul(const char *text, char **end, int base)
{
	return strtoul_of_old(text, end, base);
}

/* glibc 2.43: a new version without errno; the processor's own instruction gives the same number */
INSIDE float sqrtf(float value)
{
	return _mm_cvtss_f32(_mm_sqrt_ss(_mm_set_ss(value)));
}

/* glibc 2.36; for std::random_device */
INSIDE uint32_t arc4random(void)
{
	uint32_t value = 0;
	if (getentropy(&value, sizeof(value)) != 0)
		__builtin_trap();
	return value;
}
