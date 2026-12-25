typedef unsigned char u8;

enum {
	RIGHT = 1, LEFT = 2, UP = 4, DOWN = 8, SPACE = 32, FIRE = 128,
	FIRST_X = 1, LAST_X = 30,
	FIRST_DECK = 8, LAST_DECK = 26, DECK_GAP = 6,
	STAGES = 3, TARGET = 10, PACKETS = 2,
	WAITING = 0, PLAYING, LOST, WON,
	MOVE_FRAMES = 5, SHIELD_TICKS = 18, PULSE_TICKS = 12
};

typedef struct { u8 x, y; } Position;
typedef struct { Position pos; u8 stun; } Drone;
typedef struct { Position pos; u8 wait; } Packet;

struct {
	Position pilot;
	Drone drone[2];
	Packet packet[PACKETS];
	u8 stage, lives, caught, mode, tick, spawn, shield, pulse;
} arcade;

extern volatile u8 v6_action_code;
extern void arcade_scene(u8 scene);
extern void arcade_present(void);
extern void arcade_compose(void);

#include "layout.h"

static const u8 first_emitter[] = {0, 3, 6};
static const u8 spawn_delay[] = {12, 9, 6};
static volatile u8 reset_visuals;
static u8 visual_clock;

typedef struct { u8 x, unused, y, frame; } Pose;
extern Pose pose_data[7];
static u8 facing[3];

static const u8 font[][8] = {
	{0x38,0x44,0x4c,0x54,0x64,0x44,0x38}, {0x10,0x30,0x10,0x10,0x10,0x10,0x38},
	{0x38,0x44,0x04,0x08,0x10,0x20,0x7c}, {0x7c,0x08,0x10,0x08,0x04,0x44,0x38},
	{0x08,0x18,0x28,0x48,0x7c,0x08,0x08}, {0x7c,0x40,0x78,0x04,0x04,0x44,0x38},
	{0x18,0x20,0x40,0x78,0x44,0x44,0x38}, {0x7c,0x04,0x08,0x10,0x20,0x20,0x20},
	{0x38,0x44,0x44,0x38,0x44,0x44,0x38}, {0x38,0x44,0x44,0x3c,0x04,0x08,0x30},
	{0x38,0x44,0x44,0x7c,0x44,0x44,0x44}, {0x78,0x44,0x44,0x78,0x44,0x44,0x78},
	{0x38,0x44,0x40,0x40,0x40,0x44,0x38}, {0x78,0x44,0x44,0x44,0x44,0x44,0x78},
	{0x7c,0x40,0x40,0x78,0x40,0x40,0x7c}, {0x7c,0x40,0x40,0x78,0x40,0x40,0x40},
	{0x38,0x44,0x40,0x5c,0x44,0x44,0x38}, {0x44,0x44,0x44,0x7c,0x44,0x44,0x44},
	{0x38,0x10,0x10,0x10,0x10,0x10,0x38}, {0x1c,0x08,0x08,0x08,0x08,0x48,0x30},
	{0x44,0x48,0x50,0x60,0x50,0x48,0x44}, {0x40,0x40,0x40,0x40,0x40,0x40,0x7c},
	{0x44,0x6c,0x54,0x54,0x44,0x44,0x44}, {0x44,0x64,0x54,0x4c,0x44,0x44,0x44},
	{0x38,0x44,0x44,0x44,0x44,0x44,0x38}, {0x78,0x44,0x44,0x78,0x40,0x40,0x40},
	{0x38,0x44,0x44,0x44,0x54,0x48,0x34}, {0x78,0x44,0x44,0x78,0x50,0x48,0x44},
	{0x3c,0x40,0x40,0x38,0x04,0x04,0x78}, {0x7c,0x10,0x10,0x10,0x10,0x10,0x10},
	{0x44,0x44,0x44,0x44,0x44,0x44,0x38}, {0x44,0x44,0x44,0x44,0x44,0x28,0x10},
	{0x44,0x44,0x44,0x54,0x54,0x6c,0x44}, {0x44,0x44,0x28,0x10,0x28,0x44,0x44},
	{0x44,0x44,0x28,0x10,0x10,0x10,0x10}, {0x7c,0x04,0x08,0x10,0x20,0x40,0x7c}
};

static void glyph_plane(u8 x, u8 y, u8 plane, const u8 *pixels)
{
	/* VRAM stores columns of 256 bytes, with the top scanline at offset 255. */
	volatile u8 *pixel = (volatile u8 *)((plane + x) * 256u + 255u - y * 8u);
	for (u8 row = 0; row < 8; ++row, --pixel)
		*pixel = pixels ? pixels[row] : 0;
}

static void glyph(u8 x, u8 y, const u8 *pixels)
{
	glyph_plane(x, y, 0xa0, pixels);
	glyph_plane(x, y, 0xc0, pixels);
}

static void text(u8 x, u8 y, const char *label)
{
	while (*label) {
		char c = *label++;
		const u8 *pixels = c >= 'A' ? font[10 + c - 'A'] : c >= '0' ? font[c - '0'] : 0;
		glyph(x++, y, pixels);
	}
}

static void hud(void)
{
	glyph(6, 3, font[arcade.stage + 1]);
	glyph(16, 3, font[arcade.lives]);
	glyph(28, 3, font[arcade.caught == TARGET]);
	glyph(29, 3, font[arcade.caught == TARGET ? 0 : arcade.caught]);
}

static void stage_screen(void)
{
	arcade_scene(arcade.stage + 1);
	text(0, 3, "STAGE");
	text(10, 3, "LIVES");
	text(20, 3, "PACKETS");
	text(0, 29, "    ARROWS MOVE   SPACE PULSE   ");
}

static u8 approach(u8 value, u8 goal)
{
	if (value != goal)
		return value < goal ? value + 2 : value - 2;
	return value;
}

static u8 step_pose(Pose *pose, const Position *target)
{
	u8 x = target->x * 8 - 4;
	u8 y = 248 - target->y * 8;
	if (reset_visuals || !pose->frame) {
		pose->x = x;
		pose->y = y;
		return 0;
	}
	u8 moving = pose->x != x || pose->y != y;
	pose->x = approach(pose->x, x);
	pose->y = approach(pose->y, y);
	return moving;
}

static void packet_pose(Pose *pose, const Packet *p)
{
	if (!p->pos.y) {
		pose->frame = 0;
		return;
	}
	step_pose(pose, &p->pos);
	pose->frame = 15 + ((visual_clock >> 2) & 1);
}

static void drone_pose(Pose *pose, const Drone *d, u8 *left)
{
	u8 old_x = pose->x;
	u8 moving = step_pose(pose, &d->pos);
	if (moving && old_x != pose->x)
		*left = old_x > pose->x;
	pose->frame = (*left ? 11 : 7) + (moving && !d->stun ? (visual_clock >> 2) & 3 : 0);
}

static void pilot_pose(void)
{
	Pose *pose = &pose_data[4];
	u8 old_x = pose->x;
	u8 moving = step_pose(pose, &arcade.pilot);
	if (moving && old_x != pose->x)
		facing[2] = old_x > pose->x;
	pose->frame = moving ? (facing[2] ? 5 : 3) + ((visual_clock >> 2) & 1) : 1 + facing[2];
}

static void update_poses(void)
{
	++visual_clock;
	packet_pose(&pose_data[0], &arcade.packet[0]);
	packet_pose(&pose_data[1], &arcade.packet[1]);
	drone_pose(&pose_data[2], &arcade.drone[0], &facing[0]);
	if (arcade.stage)
		drone_pose(&pose_data[3], &arcade.drone[1], &facing[1]);
	else
		pose_data[3].frame = 0;
	pilot_pose();
	pose_data[5].x = pose_data[4].x - 4;
	pose_data[6].x = pose_data[4].x + 16;
	pose_data[5].y = pose_data[6].y = pose_data[4].y + 3;
	pose_data[5].frame = arcade.pulse >= PULSE_TICKS - 1 && pose_data[4].x >= 8 ? 17 : 0;
	pose_data[6].frame = arcade.pulse >= PULSE_TICKS - 1 && pose_data[4].x < 232 ? 17 : 0;
	reset_visuals = 0;
}

static u8 separation(u8 a, u8 b)
{
	return a > b ? a - b : b - a;
}

static u8 at_pilot(const Position *p)
{
	return p->x == arcade.pilot.x && p->y == arcade.pilot.y;
}

static u8 on_deck(u8 y)
{
	return y == 8 || y == 14 || y == 20 || y == 26;
}

static void move_pilot(u8 keys)
{
	Position *p = &arcade.pilot;
	u8 up = (keys & UP) != 0;
	if (up != ((keys & DOWN) != 0)) {
		u8 row = p->y;
		if ((up && row > FIRST_DECK) || (!up && row < LAST_DECK)) {
			/* The segment includes the upper endpoint, but not the lower one. */
			u8 segment_row = up ? row - 1 : row;
			u8 segment = segment_row < 14 ? 0 : segment_row < 20 ? 1 : 2;
			const u8 *ends = &ladders[arcade.stage][segment * 2];
			if (p->x == ends[0] || p->x == ends[1]) {
				p->y = up ? row - 1 : row + 1;
				return;
			}
		}
	}
	if (!on_deck(p->y))
		return;
	if ((keys & RIGHT) && !(keys & LEFT) && p->x < LAST_X)
		++p->x;
	if ((keys & LEFT) && !(keys & RIGHT) && p->x > FIRST_X)
		--p->x;
}

static void move_drone(Drone *d, u8 route)
{
	Position *p = &d->pos;
	Position target = arcade.pilot;
	if (p->y != target.y) {
		if (!on_deck(p->y)) {
			p->y = p->y < target.y ? p->y + 1 : p->y - 1;
			return;
		}
		u8 row = p->y < target.y ? p->y : p->y - 1;
		u8 segment = row < 14 ? 0 : row < 20 ? 1 : 2;
		target.x = ladders[arcade.stage][segment * 2 + route];
		if (p->x == target.x) {
			p->y = p->y < target.y ? p->y + 1 : p->y - 1;
			return;
		}
	}
	if (p->x != target.x && on_deck(p->y))
		p->x = p->x < target.x ? p->x + 1 : p->x - 1;
}

static void reset_deck(void)
{
	arcade.pilot.x = 16;
	arcade.pilot.y = LAST_DECK;
	arcade.drone[0].pos.x = 29;
	arcade.drone[0].pos.y = FIRST_DECK;
	arcade.drone[1].pos.x = 2;
	arcade.drone[1].pos.y = 14;
	arcade.drone[0].stun = arcade.drone[1].stun = 0;
	arcade.packet[0].pos.y = arcade.packet[1].pos.y = 0;
	arcade.packet[0].wait = 0;
	arcade.packet[1].wait = 22;
	arcade.tick = arcade.pulse = arcade.spawn = 0;
	arcade.shield = SHIELD_TICKS;
	reset_visuals = 1;
}

static void lose_life(void)
{
	if (--arcade.lives == 0) {
		arcade.mode = LOST;
		text(0, 29, "   SIGNAL LOST   SPACE RETRY    ");
	} else {
		reset_deck();
	}
	hud();
}

static void stun_drone(Drone *d)
{
	if (d->pos.y == arcade.pilot.y && separation(d->pos.x, arcade.pilot.x) <= 2)
		d->stun = 20;
}

static void fire_pulse(void)
{
	arcade.pulse = PULSE_TICKS;
	stun_drone(&arcade.drone[0]);
	if (arcade.stage)
		stun_drone(&arcade.drone[1]);
}

static u8 update_drone(Drone *d, u8 route)
{
	if (d->stun) {
		--d->stun;
		return 1;
	}
	if ((arcade.tick & 1) == 0)
		move_drone(d, route);
	if (!arcade.shield && at_pilot(&d->pos)) {
		lose_life();
		return 0;
	}
	return 1;
}

static void next_stage(void)
{
	if (arcade.stage == STAGES - 1) {
		arcade.mode = WON;
		text(0, 29, "   SIGNAL SAVED   SPACE REPLAY  ");
	} else {
		++arcade.stage;
		stage_screen();
		arcade.caught = 0;
		reset_deck();
	}
}

static void spawn_packet(Packet *p)
{
	p->pos.x = emitters[(arcade.spawn++ + first_emitter[arcade.stage]) & 7];
	p->pos.y = 6;
	p->wait = spawn_delay[arcade.stage];
}

static u8 catch_packet(void)
{
	++arcade.caught;
	if (arcade.caught == TARGET) {
		next_stage();
		hud();
		return 0;
	}
	hud();
	return 1;
}

static u8 update_packet(Packet *p)
{
	if (!p->pos.y) {
		if (p->wait)
			--p->wait;
		else
			spawn_packet(p);
	} else if (at_pilot(&p->pos)) {
		p->pos.y = 0;
		return catch_packet();
	} else if ((arcade.tick & 1) == 0) {
		if (p->pos.y == 27) {
			lose_life();
			return 0;
		}
		++p->pos.y;
	}
	return 1;
}

static void update(u8 keys, u8 fire)
{
	++arcade.tick;
	move_pilot(keys);
	if (arcade.shield)
		--arcade.shield;
	if (arcade.pulse)
		--arcade.pulse;
	if (fire && !arcade.pulse)
		fire_pulse();
	if (update_drone(&arcade.drone[0], 0) &&
	    (!arcade.stage || update_drone(&arcade.drone[1], 1)) &&
	    update_packet(&arcade.packet[0]))
		update_packet(&arcade.packet[1]);
}

static void start_game(void)
{
	arcade.stage = arcade.caught = 0;
	arcade.lives = 3;
	stage_screen();
	reset_deck();
	hud();
	arcade.mode = PLAYING;
}

static void clear_poses(void)
{
	for (u8 i = 0; i < 7; ++i)
		pose_data[i].frame = 0;
}

int main(void)
{
	static u8 old_keys, frames, fire;
	arcade_scene(0);
	arcade.lives = 3;
	while (1) {
		arcade_present();
		u8 keys = v6_action_code;
		u8 pressed = keys & ~old_keys;
		old_keys = keys;
		if (pressed & (SPACE | FIRE)) {
			if (arcade.mode != PLAYING)
				start_game();
			else
				fire |= pressed & (SPACE | FIRE);
		}
		if (arcade.mode != PLAYING)
			continue;
		if (++frames == MOVE_FRAMES) {
			frames = 0;
			update(keys, fire);
			fire = 0;
		}
		if (arcade.mode == PLAYING)
			update_poses();
		else
			clear_poses();
		arcade_compose();
	}
}
