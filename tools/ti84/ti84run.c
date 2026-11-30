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
 *   poke PAGE OFF V  a byte of RAM page PAGE (0-7; hex), at OFF (hex)
 *   ram PAGE OFF LEN RAM page PAGE's bytes (0-7, OFF and LEN hex), in hex
 *   peek ADDR LEN    TI-OS's RAM as TI-OS sees it (mode 0: &8000-&BFFF is
 *                    page &81, &C000-&FFFF &80), in hex
 *   flash PAGE OFF LEN  a flash page's bytes (PAGE, OFF hex), in hex
 *   send FILE        a variable (.8xv, .8xp: TI-83 Plus family files) sent
 *                    to TI-OS by the link port, as TiLP sends one: the
 *                    "silent" protocol (RTS, ACK, CTS, ACK, DATA, ACK, EOT,
 *                    ACK); TI-OS must be at its home screen
 *
 *   ti84run --lisp BUILD [-t SECS] [-S SHOT.pgm] [-v] [-f VAR.8xv]... FILE.lsp
 *
 * types FILE.lsp at CPC Lisp, as tools/pcw/pcw.py does on the PCW, and
 * prints the transcript: BUILD's cpclisp.app installed (its resident
 * part's RS_HARN set: the harness's mark), TI-OS booted, the app started
 * from APPS; each line pasted into machine page A's paste buffer (PA_BUF)
 * when the REPL calls EDHOOK (a breakpoint), with a space in front, which
 * the transcript leaves out; everything printed taken at t_out (page A,
 * a breakpoint: C is the character). Lines starting with ! are the CPC
 * harness's actions, N frames (1/50 s, Lisp's clock: RS_FRAMES / 6) after
 * the line before them was typed: !type N text, !esc N, !press K N,
 * !shot N file (a .pgm); and !key N 2ND+MODE, the calculator's own keys
 * (the keys[] names), pressed in turn through Lisp's keyboard scan. After the last line the next prompt ends it;
 * (quit) ends it too (RS_QUITF) -- unless "!tios CMD" lines follow it:
 * script commands (above), run in TI-OS once (quit) has put its RAM back
 * (a failed check, ld_bad, is said), and "!lisp", which starts the app
 * again and types the lines after it. -t: the limit in calculator seconds.
 * -f: a variable sent to TI-OS before the app starts (send, below).
 *
 * Build: tools/ti84/build-harness.sh (links ~/claude/ti84/build/libtilemcore.a).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "tilem.h"
#include "scancodes.h"

static TilemCalc *calc;
extern int tilem_ram48;         /* build-harness.sh's patch: 48 KB */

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
static unsigned trace_pc[64], trace_pg[64], ntrace;   /* TI84_TRACE */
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
		fprintf(stderr, "  at PC=%04X SP=%04X, pages %02X %02X %02X\n",
			(unsigned) c->z80.r.pc.w.l, (unsigned) c->z80.r.sp.w.l,
			c->mempagemap[1], c->mempagemap[2], c->mempagemap[3]);
	if (ntrace) {
		fprintf(stderr, "  the last fetches (PC/page at &C000/at &4000):\n");
		for (unsigned k = ntrace - (ntrace < 64 ? ntrace : 64); k < ntrace; k++)
			fprintf(stderr, "   %04X/%02X/%02X%s", trace_pc[k % 64],
				trace_pg[k % 64] & 0xFF, trace_pg[k % 64] >> 8,
				k % 6 == 5 ? "\n" : "");
		fprintf(stderr, "\n");
	}
	if (!quiet)
		for (int i = 0; i < c->hw.nhwregs; i++)
			fprintf(stderr, "%s=%X%s", c->hw.hwregnames[i],
				(unsigned) c->hwregs[i], i % 8 == 7 ? "\n" : " ");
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

/* ---------------------------------------------------------------- link */

/* TilEm's gray link emulation: a byte given to the calculator's link
   port, or taken from it, the CPU run meanwhile (TilEm GUI's emucore.c) */
static int lk_ready(int us)
{
	calc->linkport.linkemu = TILEM_LINK_EMULATOR_GRAY;
	for (; us > 0; us -= 100) {
		if (tilem_linkport_graylink_ready(calc))
			return 0;
		tilem_z80_run_time(calc, 100, NULL);
	}
	return -1;
}

static int lk_put(int b)
{
	if (lk_ready(3000000) || tilem_linkport_graylink_send_byte(calc, b))
		return -1;
	return lk_ready(3000000);
}

static int lk_get(void)
{
	calc->linkport.linkemu = TILEM_LINK_EMULATOR_GRAY;
	for (int us = 5000000; us > 0; us -= 100) {
		int v = tilem_linkport_graylink_get_byte(calc);
		if (v >= 0)
			return v;
		tilem_z80_run_time(calc, 100, NULL);
	}
	return -1;
}

/* a packet: machine 23 (a PC to a TI-83 Plus), a command, its data */
static int lk_send_packet(int cmd, const byte *data, int n)
{
	int sum = 0;
	if (lk_put(0x23) || lk_put(cmd) || lk_put(n & 0xFF) || lk_put(n >> 8))
		return -1;
	if (!data)
		return 0;
	for (int i = 0; i < n; i++) {
		sum += data[i];
		if (lk_put(data[i]))
			return -1;
	}
	return lk_put(sum & 0xFF) || lk_put((sum >> 8) & 0xFF);
}

/* the calculator's answer: its command (ACK 56, CTS 09, SKIP 36...) */
static int lk_get_packet(void)
{
	int m = lk_get(), cmd = lk_get(), lo = lk_get(), hi = lk_get();
	if (m < 0 || cmd < 0 || lo < 0 || hi < 0)
		return -1;
	int n = lo | hi << 8;
	if (cmd == 0x36 || cmd == 0x06 || cmd == 0x15 || cmd == 0xC9)
		for (int i = 0; i < n + 2; i++)
			if (lk_get() < 0)
				return -1;
	return cmd;
}

/* send FILE: its first variable, by the silent protocol */
static void send_var(const char *file)
{
	static byte buf[70000];
	FILE *f = fopen(file, "rb");
	if (!f) { perror(file); exit(2); }
	size_t n = fread(buf, 1, sizeof buf, f);
	fclose(f);
	if (n < 74 || memcmp(buf, "**TI83F*", 8)) {
		fprintf(stderr, "ti84run: %s: not a TI-83 Plus file\n", file);
		exit(2);
	}
	byte *e = buf + 55;                 /* the data section's entry */
	int hl = e[0] | e[1] << 8;          /* 0D (or 0B: no version, flag) */
	int vl = e[2] | e[3] << 8;
	byte rts[13];
	rts[0] = vl & 0xFF;
	rts[1] = vl >> 8;
	memcpy(rts + 2, e + 4, 9);          /* type, name */
	rts[11] = hl >= 13 ? e[13] : 0;     /* version */
	rts[12] = hl >= 13 ? e[14] : 0;     /* flag: &80 archived */
	byte *data = e + 2 + hl + 2;
	int r1, r2, r3, r4;
	if (lk_send_packet(0xC9, rts, 13) < 0
	    || (r1 = lk_get_packet()) != 0x56
	    || (r2 = lk_get_packet()) != 0x09) {
		fprintf(stderr, "ti84run: %s: the calculator did not take it"
			" (full?)\n", file);
		calc->linkport.linkemu = TILEM_LINK_EMULATOR_NONE;
		run_ms(500);
		return;
	}
	r3 = r4 = -2;
	if (lk_send_packet(0x56, NULL, 0) || lk_send_packet(0x15, data, vl)
	    || (r3 = lk_get_packet()) != 0x56
	    || lk_send_packet(0x92, NULL, 0)) {
		fprintf(stderr, "ti84run: %s: the transfer failed (%X %X %X %X)\n",
			file, r1, r2, r3, r4);
		exit(2);
	}
	r4 = lk_get_packet();               /* (TI-OS answers EOT, or not) */
	calc->linkport.linkemu = TILEM_LINK_EMULATOR_NONE;
	run_ms(500);
	fprintf(stderr, "ti84run: %s sent (%d bytes)\n", file, vl);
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

static void text_screen_err(void)
{
	byte px[96 * 64];
	lcd(px);
	for (int y = 0; y < 64; y += 2) {
		for (int x = 0; x < 96; x++)
			fputc(px[y * 96 + x] || px[(y + 1) * 96 + x] ? '#' : '.', stderr);
		fputc('\n', stderr);
	}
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

/* ---------------------------------------------------------------- Lisp */

#define AP_PA 7                 /* mach/ti84/firmware.asm: page A's place */

struct sym { char name[64]; unsigned val; };
static struct sym *syms;
static int nsyms;

static void load_syms(const char *path)
{
	FILE *f = fopen(path, "r");
	char line[256];
	if (!f) { perror(path); exit(2); }
	while (fgets(line, sizeof line, f)) {
		char n[64];
		unsigned v;
		if (sscanf(line, "%63s #%x", n, &v) != 2)
			continue;
		syms = realloc(syms, (nsyms + 1) * sizeof *syms);
		for (char *c = n; *c; c++)
			if (*c >= 'a' && *c <= 'z')
				*c -= 32;
		strcpy(syms[nsyms].name, n);
		syms[nsyms++].val = v;
	}
	fclose(f);
}

static unsigned sym(const char *name)
{
	for (int i = nsyms - 1; i >= 0; i--)
		if (!strcmp(syms[i].name, name))
			return syms[i].val;
	fprintf(stderr, "ti84run: no symbol %s\n", name);
	exit(2);
}

/* Lisp's RAM: &4000-&7FFF is page &80, &8000-&BFFF &81 (TI-OS's own,
   put aside in &82 and &84 while Lisp runs) */
static byte *ram(unsigned addr)
{
	unsigned page = addr < 0x8000 ? 0 : 1;
	return calc->mem + calc->hw.romsize + page * 0x4000 + (addr & 0x3FFF);
}

static char *tbuf;
static size_t ntext, ctext;
static int hooked;

static int bp_out(TilemCalc *c, dword a, void *d)
{
	if (ntext + 1 >= ctext) {
		ctext = ctext ? 2 * ctext : 65536;
		tbuf = realloc(tbuf, ctext);
	}
	tbuf[ntext++] = c->z80.r.bc.b.l;
	return 0;
}

static int bp_trace(TilemCalc *c, dword a, void *d)
{
	trace_pc[ntrace % 64] = a;
	trace_pg[ntrace % 64] = c->mempagemap[3] | c->mempagemap[1] << 8;
	ntrace++;
	return 0;
}

static FILE *linklog;            /* TI84_LINKLOG: port 0's writes, timed */
static unsigned long long linkt;
static dword linklast;
static int bp_link(TilemCalc *c, dword a, void *d)
{
	dword now = c->z80.clock;
	linkt += (dword)(now - linklast);
	linklast = now;
	fprintf(linklog, "%llu %d %d\n", linkt, c->z80.clockspeed,
		c->z80.r.af.b.h);
	return 0;
}

static int bp_hook(TilemCalc *c, dword a, void *d)
{
	hooked = 1;
	return 0;
}

static unsigned PA_BUF, PA_LEN, PA_POS, PA_REC, RS_FRAMES, RS_QUITF;

static unsigned frames(void)
{
	byte *p = ram(RS_FRAMES);
	return (p[0] | p[1] << 8 | p[2] << 16 | (unsigned) p[3] << 24) / 6;
}

static int pasted(void) { return *ram(PA_LEN) == 0; }

static void paste(const char *t, int len, int record)
{
	if (len > 255)
		len = 255;
	memcpy(ram(PA_BUF), t, len);
	*ram(PA_POS) = 0;
	*ram(PA_REC) = record;
	*ram(PA_LEN) = len;
}

struct action { unsigned at; int kind; char data[256]; };   /* 0 type, 1 shot,
							       2 keypad keys */

/* press_keys: "2ND+MODE" -> each keypad key pressed 80 ms, let go 80 ms,
 * in turn: the calculator's own keys, through Lisp's keyboard scan (not
 * the paste buffer) */
static void press_keys(const char *names)
{
	char buf[256], *tok, *save;
	strncpy(buf, names, sizeof buf - 1);
	buf[sizeof buf - 1] = 0;
	for (tok = strtok_r(buf, "+", &save); tok; tok = strtok_r(NULL, "+", &save)) {
		int k;
		for (k = 0; keys[k].name && strcmp(keys[k].name, tok); k++)
			;
		if (!keys[k].name) {
			fprintf(stderr, "ti84run: !key: no key %s\n", tok);
			continue;
		}
		tilem_keypad_press_key(calc, keys[k].code); run_ms(80);
		tilem_keypad_release_key(calc, keys[k].code); run_ms(80);
	}
}

/* the CPC's key numbers (emu/repl.lua's !press) as the codes the keys give
   (tools/pcw/pcw.py's) */
static int cpckey(int k)
{
	switch (k) {
	case 0: return 0xF0; case 1: return 0xF3; case 2: return 0xF1;
	case 8: return 0xF2; case 9: return 0xE0; case 16: return 0x10;
	case 18: case 6: return 13; case 66: return 0xFC; case 68: return 9;
	case 79: return 0x7F;
	}
	return -1;
}

/* script_cmd: one command of a script (above): 0, or 2 if it is none */
static int script_cmd(const char *line)
{
	char cmd[32] = "", arg[480] = "";
	int ms = 60;
	if (sscanf(line, "%31s %479s %d", cmd, arg, &ms) < 1
	    || cmd[0] == '#')
		return 0;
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
	else if (!strcmp(cmd, "send"))
		send_var(arg);
	else if (!strcmp(cmd, "peek") || !strcmp(cmd, "flash")) {
		unsigned a, b, n = 0, base;
		if (!strcmp(cmd, "peek")) {
			sscanf(line, "%*s %x %x", &a, &n);
			printf("%04X:", a);
			for (unsigned i = 0; i < n; i++) {
				unsigned x = (a + i) & 0xFFFF;
				base = calc->hw.romsize + (x < 0xC000 ? 0x4000 : 0)
					+ (x & 0x3FFF);
				printf(" %02X", calc->mem[base]);
			}
		}
		else {
			sscanf(line, "%*s %x %x %x", &a, &b, &n);
			printf("%02X:%04X:", a, b);
			for (unsigned i = 0; i < n; i++)
				printf(" %02X", calc->mem[a * 0x4000 + ((b + i) & 0x3FFF)]);
		}
		printf("\n");
	}
	else if (!strcmp(cmd, "ram")) {
		unsigned pg, off, n = 0;
		sscanf(line, "%*s %x %x %x", &pg, &off, &n);
		printf("R%X:%04X:", pg, off);
		for (unsigned i = 0; i < n; i++)
			printf(" %02X", calc->mem[calc->hw.romsize + (pg & 7) * 0x4000
						  + ((off + i) & 0x3FFF)]);
		printf("\n");
	}
	else if (!strcmp(cmd, "poke")) {
		unsigned pg, off, v;
		if (sscanf(line, "%*s %x %x %x", &pg, &off, &v) == 3)
			calc->mem[calc->hw.romsize + (pg & 7) * 0x4000
				  + (off & 0x3FFF)] = v;
	}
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
	return 0;
}

/* print_text: the transcript so far, CR LF as LF; then it is empty */
static void print_text(void)
{
	for (size_t k = 0; k < ntext; k++) {
		if (tbuf[k] == '\r') {
			if (k + 1 < ntext && tbuf[k + 1] == '\n')
				continue;
			putchar('\n');
		}
		else
			putchar(tbuf[k]);
	}
	ntext = 0;
	fflush(stdout);
}

/* after (quit): TI-OS's RAM put back (or ld_bad: the check failed), then
 * the lines from *i: "!tios CMD" a script command (above) each, in TI-OS;
 * "!lisp" starts the app again (CLEAR, APPS, 2) -> 1, the lines after it
 * typed at that Lisp; else -> 0, the end */
static int bad;
static int bp_bad(TilemCalc *c, dword a, void *d)
{
	(void) c; (void) a; (void) d;
	bad = 1;
	return 0;
}

static int tios(char lines[][256], int nl, int *i)
{
	run_ms(1500);
	if (bad) {
		fprintf(stderr, "ti84run: (quit): TI-OS's RAM did not come back as"
			" it was (ld_bad: its black bar)\n");
		return 0;
	}
	print_text();
	fprintf(stderr, "ti84run: (quit): back in TI-OS\n");
	while (*i < nl && !strncmp(lines[*i], "!tios ", 6)) {
		fflush(stdout);
		script_cmd(lines[*i] + 6);
		fflush(stdout);
		(*i)++;
	}
	if (*i < nl && !strcmp(lines[*i], "!lisp")) {
		(*i)++;
		tilem_keypad_press_key(calc, TILEM_KEY_CLEAR); run_ms(60);
		tilem_keypad_release_key(calc, TILEM_KEY_CLEAR); run_ms(300);
		tilem_keypad_press_key(calc, TILEM_KEY_MATRIX); run_ms(60);
		tilem_keypad_release_key(calc, TILEM_KEY_MATRIX); run_ms(500);
		tilem_keypad_press_key(calc, TILEM_KEY_2); run_ms(60);
		tilem_keypad_release_key(calc, TILEM_KEY_2);
		run_ms(2000);           /* the loader's copy clears RS_QUITF */
		fprintf(stderr, "ti84run: Lisp again\n");
		return 1;
	}
	return 0;
}

static const char *sendfiles[64];
static int nsend;

static int lisp(const char *build, const char *file, double secs,
		const char *shotfile)
{
	char path[1024];
	snprintf(path, sizeof path, "%s/lisp.sym", build);
	load_syms(path);
	unsigned edhook = sym("EDHOOK");
	snprintf(path, sizeof path, "%s/lispm.sym", build);
	load_syms(path);
	unsigned t_out = sym("T_OUT");
	PA_BUF = sym("PA_BUF"); PA_LEN = sym("PA_LEN");
	PA_POS = sym("PA_POS"); PA_REC = sym("PA_REC");
	snprintf(path, sizeof path, "%s/resident.sym", build);
	load_syms(path);
	RS_FRAMES = sym("RS_FRAMES");
	RS_QUITF = sym("RS_QUITF");
	unsigned rs_harn = sym("RS_HARN");
	unsigned resident = sym("RESIDENT");
	snprintf(path, sizeof path, "%s/loader.sym", build);
	load_syms(path);
	unsigned res_img = sym("RES_IMG");
	unsigned ld_bad = sym("LD_BAD");

	snprintf(path, sizeof path, "%s/cpclisp.app", build);
	install_app(path);
	calc->mem[APP_TOP * 0x4000 + (res_img - 0x4000) + (rs_harn - resident)] = 1;

	FILE *f = fopen(file, "r");
	if (!f) { perror(file); return 2; }
	static char lines[4096][256];
	int nl = 0;
	while (nl < 4096 && fgets(lines[nl], 256, f)) {
		lines[nl][strcspn(lines[nl], "\r\n")] = 0;
		nl++;
	}
	fclose(f);

	/* TI-OS up, the app started: APPS, then 2 (Finance is 1) */
	run_ms(3000);
	tilem_keypad_press_key(calc, TILEM_KEY_ON); run_ms(60);
	tilem_keypad_release_key(calc, TILEM_KEY_ON); run_ms(1500);
	tilem_keypad_press_key(calc, TILEM_KEY_CLEAR); run_ms(60);
	tilem_keypad_release_key(calc, TILEM_KEY_CLEAR); run_ms(300);
	for (int k = 0; k < nsend; k++)
		send_var(sendfiles[k]);
	tilem_keypad_press_key(calc, TILEM_KEY_CLEAR); run_ms(60);
	tilem_keypad_release_key(calc, TILEM_KEY_CLEAR); run_ms(300);
	tilem_keypad_press_key(calc, TILEM_KEY_MATRIX); run_ms(60);
	tilem_keypad_release_key(calc, TILEM_KEY_MATRIX); run_ms(500);
	tilem_z80_add_breakpoint(calc, TILEM_BREAK_MEM_EXEC | TILEM_BREAK_PHYSICAL,
		(APP_TOP - AP_PA) * 0x4000 + (t_out - 0xC000),
		(APP_TOP - AP_PA) * 0x4000 + (t_out - 0xC000), 0xFFFFFFFF, bp_out, NULL);
	tilem_z80_add_breakpoint(calc, TILEM_BREAK_MEM_EXEC, edhook, edhook,
		0xFFFF, bp_hook, NULL);
	tilem_z80_add_breakpoint(calc, TILEM_BREAK_MEM_EXEC | TILEM_BREAK_PHYSICAL,
		APP_TOP * 0x4000 + (ld_bad - 0x4000),
		APP_TOP * 0x4000 + (ld_bad - 0x4000), 0xFFFFFFFF, bp_bad, NULL);
	if (getenv("TI84_LINKLOG")) {
		linklog = fopen(getenv("TI84_LINKLOG"), "w");
		linklast = calc->z80.clock;
		tilem_z80_add_breakpoint(calc, TILEM_BREAK_PORT_WRITE, 0, 0,
			0xFF, bp_link, NULL);
	}
	if (getenv("TI84_TRACE"))
		tilem_z80_add_breakpoint(calc, TILEM_BREAK_MEM_EXEC, 0, 0xFFFF,
			0xFFFF, bp_trace, NULL);
	tilem_keypad_press_key(calc, TILEM_KEY_2); run_ms(60);
	tilem_keypad_release_key(calc, TILEM_KEY_2);

	struct action todo[64];
	int ntodo = 0, i = 0, done = 0, after_keys = 0;
	double t = 0, limit = secs * 1000, hook_by = -1;
	const char *why = "done";
	while (1) {
		run_ms(2);
		t += 2;
		if (t > limit) { why = "TIMEOUT"; break; }
		if (*ram(RS_QUITF)) {
			why = "quit";
			if (!tios(lines, nl, &i))
				break;
			ntodo = 0; done = 0; after_keys = 0; hook_by = -1;
			why = "done";       /* (hooked: the new prompt's) */
			continue;
		}
		if (ntodo && todo[0].at <= frames() && pasted()) {
			if (todo[0].kind == 1)
				shot(todo[0].data);
			else if (todo[0].kind == 2)
				press_keys(todo[0].data);
			else
				paste(todo[0].data, strlen(todo[0].data), 0);
			memmove(todo, todo + 1, --ntodo * sizeof *todo);
		}
		if (done) {
			if (ntodo)
				after_keys = 1;
			else if (after_keys) {
				if (hook_by < 0)
					hook_by = t + 3000;
				if (hooked || t > hook_by)
					break;
			}
			else
				break;
			hooked = 0;
			continue;
		}
		if (!hooked)
			continue;
		hooked = 0;
		while (i < nl && lines[i][0] == '!')
			i++;
		if (i >= nl) {
			done = 1;
			after_keys = ntodo > 0;
			continue;
		}
		while (!pasted() && t < limit) {
			run_ms(1);
			t += 1;
		}
		char buf[260];
		int n = snprintf(buf, sizeof buf, " %s\r", lines[i]);
		paste(buf, n, 2);
		unsigned at = frames();
		for (int j = i + 1; j < nl && lines[j][0] == '!' && ntodo < 64; j++) {
			struct action *a = &todo[ntodo];
			int k, k2, nn, off = 0;
			char rest[256];
			if (sscanf(lines[j], "!type %d %n", &nn, &off) == 1 && off) {
				a->kind = 0;
				snprintf(a->data, sizeof a->data, "%s", lines[j] + off);
				char *e;
				while ((e = strstr(a->data, "{ENTER}"))) {
					*e = '\r';
					memmove(e + 1, e + 7, strlen(e + 7) + 1);
				}
			}
			else if (sscanf(lines[j], "!esc %d", &nn) == 1) {
				a->kind = 0;
				strcpy(a->data, "\xfc");
			}
			else if (sscanf(lines[j], "!shot %d %255s", &nn, rest) == 2) {
				a->kind = 1;
				strcpy(a->data, rest);
			}
			else if (sscanf(lines[j], "!key %d %255s", &nn, rest) == 2) {
				a->kind = 2;
				strcpy(a->data, rest);
			}
			else if (sscanf(lines[j], "!press %255s %d", rest, &nn) == 2) {
				char *last = strrchr(rest, '+');
				k = atoi(last ? last + 1 : rest);
				k2 = cpckey(k);
				if (k2 < 0)
					continue;
				if (k == 0 || k == 1 || k == 2 || k == 8)
					k2 += 4 * (strstr(rest, "21+") != NULL)
						+ 8 * (strstr(rest, "23+") != NULL);
				a->kind = 0;
				a->data[0] = k2;
				a->data[1] = 0;
			}
			else
				continue;
			at += nn;
			a->at = at;
			ntodo++;
		}
		i++;
	}
	if (linklog)
		fclose(linklog);
	if (shotfile)
		shot(shotfile);
	if (strcmp(why, "done"))
		fprintf(stderr, "ti84run: the run %s\n", why);
	if (!strcmp(why, "TIMEOUT")) {
		fprintf(stderr, "ti84run: PC=%04X SP=%04X ports 6/7 %02X %02X\n",
			(unsigned) calc->z80.r.pc.w.l, (unsigned) calc->z80.r.sp.w.l,
			calc->mempagemap[1], calc->mempagemap[3]);
		text_screen_err();
	}
	print_text();
	return 0;
}

int main(int argc, char **argv)
{
	if (argc >= 2 && !strcmp(argv[1], "--lisp")) {
		const char *build = NULL, *file = NULL, *shotfile = NULL;
		double secs = 120;
		for (int k = 2; k < argc; k++) {
			if (!strcmp(argv[k], "-t") && k + 1 < argc)
				secs = atof(argv[++k]);
			else if (!strcmp(argv[k], "-S") && k + 1 < argc)
				shotfile = argv[++k];
			else if (!strcmp(argv[k], "-v"))
				quiet = 0;
			else if (!strcmp(argv[k], "-f") && k + 1 < argc && nsend < 64)
				sendfiles[nsend++] = argv[++k];
			else if (!build)
				build = argv[k];
			else
				file = argv[k];
		}
		if (getenv("TI84_RAM48"))
			tilem_ram48 = 1;
		const char *rom = getenv("TI84_ROM");
		char rp[1024];
		if (!rom) {
			snprintf(rp, sizeof rp, "%s/claude/ti84/ti84p.rom", getenv("HOME"));
			rom = rp;
		}
		calc = tilem_calc_new(TILEM_CALC_TI84P);
		FILE *r = fopen(rom, "rb");
		if (!r || tilem_calc_load_state(calc, r, NULL)) {
			fprintf(stderr, "ti84run: cannot load %s\n", rom);
			return 2;
		}
		fclose(r);
		return lisp(build, file, secs, shotfile);
	}
	if (argc != 3) {
		fprintf(stderr, "usage: ti84run ROM SCRIPT\n");
		return 2;
	}
	if (getenv("TI84_VERBOSE"))
		quiet = 0;
	if (getenv("TI84_RAM48"))
		tilem_ram48 = 1;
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
		line[strcspn(line, "\r\n")] = 0;
		if (script_cmd(line))
			return 2;
	}
	return 0;
}
