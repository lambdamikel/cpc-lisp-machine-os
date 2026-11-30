/* ti84run.c -- run a TI-84 Plus headless on TilEm's emulation core.
 *
 *   ti84run ROM SCRIPT
 *
 * ROM is a dump of the calculator (1 MB; TI's, never in the repo).
 * SCRIPT has one command a line:
 *
 *   app FILE         install a Flash app (mkapp.py's .app: its pages,
 *                    first page first) at the top of the app area,
 *                    after wiping the apps that were there (before boot)
 *   run MS           run MS milliseconds of calculator time
 *   key NAME [MS]    press a key (TilEm's names: ENTER, MATRIX = APPS,
 *                    2ND, ON, 0-9 ...), hold it MS (default 60), let go
 *   shot FILE        the LCD as a PNG-ready PGM (96x64)
 *   text             the LCD to stdout as # and . (64 lines)
 *   regs             PC, SP and the ports' pages
 *   hw               the emulated hardware's registers (TilEm's names)
 *
 * Build: tools/ti84/build-harness.sh (links ~/claude/ti84/build/libtilemcore.a).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "tilem.h"
#include "scancodes.h"

static TilemCalc *calc;

/* The services TilEm's core expects of its host (the GUI has them in
   gui/; plain C here). */
#include <stdarg.h>
void *tilem_malloc(size_t n) { void *p = malloc(n ? n : 1); if (!p) abort(); return p; }
void *tilem_malloc0(size_t n) { void *p = calloc(1, n ? n : 1); if (!p) abort(); return p; }
void *tilem_malloc_atomic(size_t n) { return tilem_malloc(n); }
void *tilem_try_malloc(size_t n) { return malloc(n ? n : 1); }
void *tilem_try_malloc0(size_t n) { return calloc(1, n ? n : 1); }
void *tilem_try_malloc_atomic(size_t n) { return malloc(n ? n : 1); }
void *tilem_realloc(void *p, size_t n) { p = realloc(p, n ? n : 1); if (!p) abort(); return p; }
void tilem_free(void *p) { free(p); }
static int quiet = 1;
static void say(const char *kind, const char *fmt, va_list ap)
{
	if (quiet) return;
	fprintf(stderr, "tilem %s: ", kind);
	vfprintf(stderr, fmt, ap);
	fputc('\n', stderr);
}
void tilem_message(TilemCalc *c, const char *fmt, ...) { va_list ap; va_start(ap, fmt); say("message", fmt, ap); va_end(ap); }
void tilem_warning(TilemCalc *c, const char *fmt, ...)
{
	va_list ap;
	va_start(ap, fmt);
	say("warning", fmt, ap);
	va_end(ap);
	if (!quiet)
		fprintf(stderr, "  at PC=%04X SP=%04X, ports 6/7 %02X %02X\n",
			(unsigned) c->z80.r.pc.w.l, (unsigned) c->z80.r.sp.w.l,
			c->mempagemap[1], c->mempagemap[2]);
}
void tilem_internal(TilemCalc *c, const char *fmt, ...) { va_list ap; va_start(ap, fmt); quiet = 0; say("internal", fmt, ap); va_end(ap); }

#define APP_TOP   0x29          /* the 84+'s first app page */
#define APP_LOW   0x0E          /* the lowest app page on Mike's dump */

static const struct { const char *name; int code; } keys[] = {
	{"DOWN", TILEM_KEY_DOWN}, {"LEFT", TILEM_KEY_LEFT},
	{"RIGHT", TILEM_KEY_RIGHT}, {"UP", TILEM_KEY_UP},
	{"ENTER", TILEM_KEY_ENTER}, {"ADD", TILEM_KEY_ADD},
	{"SUB", TILEM_KEY_SUB}, {"MUL", TILEM_KEY_MUL},
	{"DIV", TILEM_KEY_DIV}, {"POWER", TILEM_KEY_POWER},
	{"CLEAR", TILEM_KEY_CLEAR}, {"CHS", TILEM_KEY_CHS},
	{"RPAREN", TILEM_KEY_RPAREN}, {"LPAREN", TILEM_KEY_LPAREN},
	{"TAN", TILEM_KEY_TAN}, {"VARS", TILEM_KEY_VARS},
	{"DECPNT", TILEM_KEY_DECPNT}, {"COS", TILEM_KEY_COS},
	{"PRGM", TILEM_KEY_PRGM}, {"STAT", TILEM_KEY_STAT},
	{"COMMA", TILEM_KEY_COMMA}, {"SIN", TILEM_KEY_SIN},
	{"MATRIX", TILEM_KEY_MATRIX}, {"APPS", TILEM_KEY_MATRIX},
	{"GRAPHVAR", TILEM_KEY_GRAPHVAR}, {"ON", TILEM_KEY_ON},
	{"STORE", TILEM_KEY_STORE}, {"LN", TILEM_KEY_LN},
	{"LOG", TILEM_KEY_LOG}, {"SQUARE", TILEM_KEY_SQUARE},
	{"RECIP", TILEM_KEY_RECIP}, {"MATH", TILEM_KEY_MATH},
	{"ALPHA", TILEM_KEY_ALPHA}, {"GRAPH", TILEM_KEY_GRAPH},
	{"TRACE", TILEM_KEY_TRACE}, {"ZOOM", TILEM_KEY_ZOOM},
	{"WINDOW", TILEM_KEY_WINDOW}, {"YEQU", TILEM_KEY_YEQU},
	{"2ND", TILEM_KEY_2ND}, {"MODE", TILEM_KEY_MODE},
	{"DEL", TILEM_KEY_DEL},
	{"0", TILEM_KEY_0}, {"1", TILEM_KEY_1}, {"2", TILEM_KEY_2},
	{"3", TILEM_KEY_3}, {"4", TILEM_KEY_4}, {"5", TILEM_KEY_5},
	{"6", TILEM_KEY_6}, {"7", TILEM_KEY_7}, {"8", TILEM_KEY_8},
	{"9", TILEM_KEY_9}, {NULL, 0}
};

static void run_ms(int ms)
{
	while (ms > 0) {
		int step = ms > 10 ? 10 : ms;
		tilem_z80_run_time(calc, step * 1000, NULL);
		ms -= step;
	}
}

static int key_code(const char *name)
{
	for (int i = 0; keys[i].name; i++)
		if (!strcmp(keys[i].name, name))
			return keys[i].code;
	fprintf(stderr, "ti84run: no key %s\n", name);
	exit(2);
}

/* Install an app image: wipe the app area, put the pages at the top. */
static void install_app(const char *file)
{
	FILE *f = fopen(file, "rb");
	if (!f) { perror(file); exit(2); }
	static byte buf[64 * 0x4000];
	size_t n = fread(buf, 1, sizeof buf, f);
	fclose(f);
	int pages = (n + 0x3FFF) / 0x4000;
	for (int p = APP_LOW; p <= APP_TOP; p++)
		memset(calc->mem + p * 0x4000, 0xFF, 0x4000);
	for (int i = 0; i < pages; i++) {
		size_t len = n - i * 0x4000 > 0x4000 ? 0x4000 : n - i * 0x4000;
		memcpy(calc->mem + (APP_TOP - i) * 0x4000, buf + i * 0x4000, len);
	}
	fprintf(stderr, "ti84run: %s: %zu bytes, pages %02X-%02X\n",
		file, n, APP_TOP, APP_TOP - pages + 1);
}

static void lcd(byte *px)  /* 96x64, 1 = dark */
{
	TilemLCDBuffer *b = tilem_lcd_buffer_new();
	tilem_lcd_get_frame1(calc, b);
	for (int y = 0; y < 64; y++)
		for (int x = 0; x < 96; x++)
			px[y * 96 + x] = (y < b->height && x < b->width)
				? b->data[y * b->rowstride + x] != 0 : 0;
	tilem_lcd_buffer_free(b);
}

static void shot(const char *file)
{
	byte px[96 * 64];
	lcd(px);
	FILE *f = fopen(file, "wb");
	if (!f) { perror(file); exit(2); }
	fprintf(f, "P5\n96 64\n255\n");
	for (int i = 0; i < 96 * 64; i++)
		fputc(px[i] ? 0 : 255, f);
	fclose(f);
}

static void text(void)
{
	byte px[96 * 64];
	lcd(px);
	for (int y = 0; y < 64; y++) {
		for (int x = 0; x < 96; x++)
			putchar(px[y * 96 + x] ? '#' : '.');
		putchar('\n');
	}
}

int main(int argc, char **argv)
{
	if (argc != 3) {
		fprintf(stderr, "usage: ti84run ROM SCRIPT\n");
		return 2;
	}
	if (getenv("TI84_VERBOSE"))
		quiet = 0;
	calc = tilem_calc_new(TILEM_CALC_TI84P);
	FILE *rom = fopen(argv[1], "rb");
	if (!rom) { perror(argv[1]); return 2; }
	if (tilem_calc_load_state(calc, rom, NULL)) {
		fprintf(stderr, "ti84run: cannot load %s\n", argv[1]);
		return 2;
	}
	fclose(rom);
	FILE *s = fopen(argv[2], "r");
	if (!s) { perror(argv[2]); return 2; }
	char line[512];
	while (fgets(line, sizeof line, s)) {
		char cmd[32] = "", arg[480] = "";
		int ms = 60;
		line[strcspn(line, "\r\n")] = 0;
		if (sscanf(line, "%31s %479s %d", cmd, arg, &ms) < 1
		    || cmd[0] == '#')
			continue;
		if (!strcmp(cmd, "app"))
			install_app(arg);
		else if (!strcmp(cmd, "run"))
			run_ms(atoi(arg));
		else if (!strcmp(cmd, "key")) {
			int k = key_code(arg);
			tilem_keypad_press_key(calc, k);
			run_ms(ms);
			tilem_keypad_release_key(calc, k);
			run_ms(60);
		}
		else if (!strcmp(cmd, "shot"))
			shot(arg);
		else if (!strcmp(cmd, "text"))
			text();
		else if (!strcmp(cmd, "regs"))
			printf("PC=%04X SP=%04X\n",
			       (unsigned) calc->z80.r.pc.w.l,
			       (unsigned) calc->z80.r.sp.w.l);
		else if (!strcmp(cmd, "hw")) {
			for (int i = 0; i < calc->hw.nhwregs; i++)
				printf("%s=%X%s", calc->hw.hwregnames[i],
				       (unsigned) calc->hwregs[i],
				       i % 8 == 7 ? "\n" : " ");
			printf("\nmempagemap %02X %02X %02X %02X\n",
			       calc->mempagemap[0], calc->mempagemap[1],
			       calc->mempagemap[2], calc->mempagemap[3]);
		}
		else {
			fprintf(stderr, "ti84run: what is %s?\n", cmd);
			return 2;
		}
	}
	return 0;
}
