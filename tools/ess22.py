#!/usr/bin/env python3
"""Pokémon Essentials v22 battle animations (PBS/Animations/**.txt: particles, keyframes, emitters),
played offline the way v22's AnimationPlayer plays them and baked into the cel frames
tools/build_ess_anims.py writes (data/ess/<NAME>.lua), so one player (src/ess_core.lua) plays both
packs and nothing new runs each frame.

The player followed is Maruno17/pokemon-essentials (master 44bb2d25, 2026-11-21):
Data/Scripts/011_Battle/007_Battle_Animation/007_BattleAnimationPlayer.rb and
022_Animation.rb (the properties and their defaults). An animation is played twice: once with its
user on the player's side (the Move version) and once with its user on the foe's side (the pack's
OppMove version when it has one, else the Move version with its FoeInvert / FoeFlip flags), at 20
frames a second (an animation at another FPS is sampled at 20).

Every sprite of a frame becomes a cel, placed in a fixed battle layout: the user's (or the bottom
battler's) centre at (128, 224), the other's at (384, 96), Essentials' 512 x 384 screen, as the
v21 cels are; the cel's focus says what it follows at play time (1 the top battler, 2 the bottom
one, 3 the line between them, 4 the screen). The bottom battler is always the cels' "user" (-1 / -3):
src/ess_anims.lua swaps the roles for the foe's version, as it does for a v21 OppMove.

Not baked (reported): a particle's mask (MaskGraphic) and the "darkpulse" / "earthquake" /
"bulldoze" scripts (they tone or shake the battle's background, which the player doesn't draw).
"""
from __future__ import annotations

import math
import random
import re
from pathlib import Path

# ---------- the format ------------------------------------------------------------------------

FOCUS_TYPES = {
    "Foreground": "foreground", "Midground": "midground", "Background": "background",
    "User": "user", "UserPosition": "user_position", "Target": "target",
    "TargetPosition": "target_position", "UserAndTarget": "user_and_target",
    "UserPositionAndTarget": "user_position_and_target",
    "UserAndTargetPosition": "user_and_target_position",
    "UserPositionAndTargetPosition": "user_position_and_target_position",
    "UserSideForeground": "user_side_foreground", "UserSideBackground": "user_side_background",
    "NonUserSideForeground": "non_user_side_foreground",
    "NonUserSideBackground": "non_user_side_background",
    "TargetSideForeground": "target_side_foreground", "TargetSideBackground": "target_side_background",
    "UserAndOtherSide": "user_and_other_side",
}
SCREEN = {"foreground", "midground", "background"}
WITH_USER = {"user", "user_position", "user_and_target", "user_position_and_target",
             "user_and_target_position", "user_position_and_target_position", "user_side_foreground",
             "user_side_background", "non_user_side_foreground", "non_user_side_background",
             "user_and_other_side"}
WITH_TARGET = {"target", "target_position", "user_and_target", "user_position_and_target",
               "user_and_target_position", "user_position_and_target_position",
               "target_side_foreground", "target_side_background"}
WITH_BOTH = {"user_and_target", "user_position_and_target", "user_and_target_position",
             "user_position_and_target_position"}
SEPARATION = (200, -200, -100)   # USER_AND_TARGET_SEPARATION: x, y, z from user to target
INTERP = {"None": "none", "Linear": "linear", "EaseIn": "ease_in", "EaseOut": "ease_out", "EaseBoth": "ease_both"}
EMITTERS = {"None": "none", "NoMovement": "no_movement", "Straight": "straight", "Projectile": "projectile",
            "Dampened": "dampened", "Helix": "helix", "Polar": "polar"}
INITIAL_ANGLES = {"None": "none", "ParticleToFocus": "particle_to_focus",
                  "AlwaysParticleToFocus": "always_particle_to_focus", "EmitterToFocus": "emitter_to_focus",
                  "EmittedDirection": "emitted_direction"}
BATTLER_GRAPHICS = {"USER", "USER_OPP", "USER_FRONT", "USER_BACK", "TARGET", "TARGET_OPP", "TARGET_FRONT", "TARGET_BACK"}
BOOL_PROPS = {"flip", "flip2", "visible", "invert_color", "invert_color2", "emitting", "emit_clockwise"}
STR_PROPS = {"color", "color2", "tone", "tone2"}

KEYFRAME_DEFAULTS = {
    "x": 0, "y": 0, "r": 0, "theta": 0, "z": 0, "zoom_x": 100, "zoom_y": 100, "angle": 0, "flip": False,
    "visible": False, "opacity": 255, "color": "00000000", "tone": "+00+00+00+00", "invert_color": False,
    "frame": 0, "blending": 0,
    "mask_opacity": 0, "mask_x": 0, "mask_y": 0, "mask_zoom_x": 100, "mask_zoom_y": 100, "mask_blending": 0,
    "x2": 0, "y2": 0, "z2": 0, "zoom_x2": 100, "zoom_y2": 100, "angle2": 0, "flip2": False, "opacity2": 0,
    "color2": "00000000", "tone2": "+00+00+00+00", "invert_color2": False, "frame2": 0, "blending2": 0,
    "emitter_x": 0, "emitter_y": 0, "emitter_r": 0, "emitter_theta": 0, "emitting": False,
    "spawn_x": 0, "spawn_x_range": 0, "spawn_y": 0, "spawn_y_range": 0, "spawn_r": 0, "spawn_r_range": 0,
    "spawn_theta": 0, "spawn_theta_range": 0,
    "emit_speed": 0, "emit_speed_range": 0, "emit_direction": 0, "emit_direction_range": 0, "emit_gravity": 0,
    "emit_gravity_range": 0, "emit_deceleration": 0, "emit_deceleration_range": 0, "emit_radius_x_range": 0,
    "emit_radius_y_range": 0, "emit_radius_z_range": 0, "emit_period_x": 100, "emit_period_x_range": 0,
    "emit_period_y": 100, "emit_period_y_range": 0, "emit_period_z": 100, "emit_period_z_range": 0,
    "emit_clockwise": False,
    "emit_x_multiplier": 100, "emit_y_multiplier": 100, "emit_z_offset": 0, "emit_zoom_range": 0,
    "emit_zoom_multiplier": 100, "emit_zoom_x_range": 0, "emit_zoom_y_range": 0, "emit_angle_offset": 0,
    "emit_opacity_multiplier": 100,
    "spawn_x_offset": 0, "spawn_x_multiplier": 100, "spawn_y_offset": 0, "spawn_y_multiplier": 100,
    "spawn_r_offset": 0, "spawn_r_multiplier": 100, "spawn_theta_offset": 0, "radius_x": 0, "radius_y": 0,
    "radius_z": 0,
    "se": None, "user_cry": None, "target_cry": None,
}
# the properties an emitter hands to each particle it emits (Emitter::PARTICLE_PROPERTIES)
PARTICLE_PROPERTIES = {
    "frame", "frame2", "blending", "blending2", "flip", "flip2", "x", "x2", "y", "y2", "r", "theta", "z", "z2",
    "spawn_x_offset", "spawn_x_multiplier", "spawn_y_offset", "spawn_y_multiplier", "spawn_r_offset",
    "spawn_r_multiplier", "spawn_theta_offset", "radius_x", "radius_y", "radius_z", "zoom_x", "zoom_x2",
    "zoom_y", "zoom_y2", "angle", "angle2", "visible", "opacity", "opacity2", "color", "color2", "tone", "tone2",
    "invert_color", "invert_color2", "mask_blending", "mask_opacity", "mask_x", "mask_y", "mask_zoom_x",
    "mask_zoom_y",
}

# the battle's layout (Essentials' 512 x 384): the bottom battler's centre and the top one's, as the
# v21 cels place them (Core.SRC_UX.. in src/ess_core.lua), and their feet (pbBattlerPosition)
CENTRES = {0: (128, 224), 1: (384, 96)}
BATTLER_H = 192   # a battler's picture: 96 px drawn at twice
FEET = {i: (x, y + BATTLER_H // 2) for i, (x, y) in CENTRES.items()}
BATTLER_Z = {0: 1100, 1: 900}
SCREEN_W, SCREEN_H, MESSAGE_BAR = 512, 384, 96
FPS_OUT = 20


def rround(v):
    """Ruby's round: halves away from zero."""
    return int(math.floor(v + 0.5)) if v >= 0 else -int(math.floor(-v + 0.5))


def snake(name: str) -> str:
    return re.sub(r"(?<!^)([A-Z])", r"_\1", name).lower()


def number(s: str):
    s = s.strip()
    try:
        return int(s)
    except ValueError:
        return float(s)


# ---------- reading the PBS -------------------------------------------------------------------

def parse_file(path: Path):
    """-> [animation]: {kind ("Move" / "OppMove" / "Common" / "OppCommon"), move, version, name,
    credit, no_user, no_target, fps, scripts, particles: [particle], file}"""
    anims, cur, part = [], None, None
    text = path.read_text(encoding="utf-8-sig")
    for raw in text.splitlines():
        line = raw.split("#", 1)[0] if raw.lstrip().startswith("#") else raw
        line = line.rstrip()
        if not line.strip():
            continue
        m = re.match(r"^\s*\[\s*(.+?)\s*\]\s*$", line)
        if m:
            bits = [b.strip() for b in m.group(1).split(",")]
            cur = {"kind": bits[0], "move": bits[1], "version": int(bits[2]) if len(bits) > 2 else 0,
                   "name": "", "credit": "Anon", "no_user": False, "no_target": False, "fps": 20,
                   "scripts": [], "particles": [], "file": path}
            anims.append(cur)
            part = None
            continue
        m = re.match(r"^\s*<\s*(.+?)\s*>\s*$", line)
        if m and cur is not None:
            part = {"name": m.group(1), "cmds": {}}
            cur["particles"].append(part)
            continue
        m = re.match(r"^\s*(\w+)\s*=\s*(.*)$", line)
        if not (m and cur is not None):
            continue
        key, val = m.group(1), m.group(2).strip()
        if part is None:
            if key == "Name":
                cur["name"] = val
            elif key == "Credit":
                cur["credit"] = val
            elif key in ("NoUser", "NoTarget", "Ignore", "HidesDataBoxes"):
                cur[snake(key)] = val.lower() == "true"
            elif key == "FPS":
                cur["fps"] = int(val)
            elif key == "Scripts":
                cur["scripts"] = [s.strip() for s in val.split(",") if s.strip()]
            continue
        put_property(part, key, val)
    for an in anims:
        finish(an)
    return anims


def put_property(part, key, val):
    if key == "Focus":
        part["focus"] = FOCUS_TYPES[val]
    elif key == "Graphic":
        part["graphic"] = val
    elif key == "MaskGraphic":
        part["mask_graphic"] = val
    elif key in ("PolarCoordinates", "TiledGraphic", "SecondLayer", "FoeInvertX", "FoeInvertY", "FoeInvertZ",
                 "FoeFlip", "RandomInvertAngle", "RandomInvertFlip", "EmitterPositionPolarCoordinates",
                 "EmitterSpawnPolarCoordinates"):
        part[snake(key)] = val.lower() == "true"
    elif key == "InitialAngle":
        part["initial_angle"] = INITIAL_ANGLES[val]
    elif key in ("RandomAngleRange", "RandomFrameMax", "EmitterRate", "EmitterIntensity"):
        part[snake(key)] = number(val)
    elif key == "Emitter":
        part["emitter_type"] = EMITTERS[val]
    elif key in ("Play", "PlayUserCry", "PlayTargetCry"):
        bits = [b.strip() for b in val.split(",")]
        prop = {"Play": "se", "PlayUserCry": "user_cry", "PlayTargetCry": "target_cry"}[key]
        if prop == "se":
            cmd = [int(bits[0]), 0, bits[1], int(bits[2]) if len(bits) > 2 and bits[2] else 100,
                   int(bits[3]) if len(bits) > 3 and bits[3] else 100]
        else:
            cmd = [int(bits[0]), 0, int(bits[1]) if len(bits) > 1 and bits[1] else 100,
                   int(bits[2]) if len(bits) > 2 and bits[2] else 100]
        part["cmds"].setdefault(prop, []).append(cmd)
    else:
        m = re.match(r"^(Set|Move)(\w+)$", key)
        if not m:
            return
        prop = snake(m.group(2))
        if prop not in KEYFRAME_DEFAULTS:
            return
        bits = [b.strip() for b in val.split(",")]
        if m.group(1) == "Set":
            frame, v, dur, interp = int(bits[0]), bits[1], 0, "none"
        else:
            frame, dur, v = int(bits[0]), int(bits[1]), bits[2]
            interp = INTERP.get(bits[3], "linear") if len(bits) > 3 else "linear"
        if prop in BOOL_PROPS:
            v = v.lower() == "true"
        elif prop not in STR_PROPS:
            v = number(v)
        if dur == 0:
            interp = "none"
        part["cmds"].setdefault(prop, []).append([frame, dur, v, interp])


def finish(an):
    """The compiler's fill-ins: a User / Target / SE particle, foci and graphics, sorted commands."""
    names = [p["name"] for p in an["particles"]]
    if "User" not in names and not an["no_user"]:
        an["particles"].append({"name": "User", "cmds": {}})
    if "Target" not in names and not an["no_target"]:
        an["particles"].append({"name": "Target", "cmds": {}})
    for p in an["particles"]:
        if p["name"] != "SE" and "focus" not in p:
            p["focus"] = {"User": "user", "Target": "target"}.get(p["name"], "foreground")
        if p["name"] != "SE" and "graphic" not in p:
            p["graphic"] = {"User": "USER", "Target": "TARGET"}.get(p["name"], "")
        p.setdefault("emitter_type", "none")
        for cmds in p["cmds"].values():
            cmds.sort(key=lambda c: (c[0], c[1]))


def load_pack(pack: Path):
    out = []
    for path in sorted((pack / "PBS" / "Animations").rglob("*.txt")):
        out.extend(parse_file(path))
    return out


# ---------- timing ----------------------------------------------------------------------------

def first_frame(part, only=None):
    ret = -1
    for prop, cmds in part["cmds"].items():
        if only is not None and prop not in only:
            continue
        for c in cmds:
            if ret < 0 or ret > c[0]:
                ret = c[0]
    return ret if ret >= 0 else 0


def last_frame(part, only=None):
    ret = -1
    for prop, cmds in part["cmds"].items():
        if only is not None and prop not in only:
            continue
        for c in cmds:
            ret = max(ret, c[0] + c[1])
    return ret


def duration(an):
    """In the animation's frames (AnimationPlayer::Helper.get_duration)."""
    ret = 0
    for p in an["particles"]:
        if p["emitter_type"] == "none":
            if p["cmds"]:
                ret = max(ret, last_frame(p))
        elif "emitting" in p["cmds"]:
            start = first_frame(p, PARTICLE_PROPERTIES)
            end = last_frame(p, PARTICLE_PROPERTIES)
            mx = max((c[0] + c[1] for c in p["cmds"]["emitting"]), default=0)
            ret = max(ret, mx + (end - start))
    return ret


def lerp(a, b, dur, start, now):
    if dur <= 0:
        return b
    d = now - start
    if d <= 0:
        return a
    if d >= dur:
        return b
    return a + (b - a) * d / float(dur)


def interpolate(kind, a, b, dur, start, now):
    if now <= start:
        return a
    if now >= start + dur:
        return b
    x = (now - start) / float(dur)
    if kind == "linear":
        return int(lerp(a, b, dur, start, now))
    if kind == "ease_in":
        return rround(a + (b - a) * x * x)
    if kind == "ease_out":
        return rround(a + (b - a) * (1 - (1 - x) * (1 - x)))
    if kind == "ease_both":
        if x < 0.5:
            return rround(a + (b - a) * x * x * 2)
        return rround(a + (b - a) * (1 - ((-2 * x + 2) * (-2 * x + 2) / 2)))
    return a   # "none" over a duration: unchanged until it ends


def ruby_rand(rng, a, b):
    """Essentials' rand(a, b): an integer from a to b."""
    a, b = int(a), int(b)
    if b < a:
        a, b = b, a
    return rng.randint(a, b)


# ---------- a sprite --------------------------------------------------------------------------

class Sprite:
    __slots__ = ("x", "y", "z", "ox", "oy", "zoom_x", "zoom_y", "angle", "mirror", "visible", "opacity",
                 "color", "tone", "invert", "src_x", "src_w", "src_h", "blend", "bitmap", "bw", "bh",
                 "battler", "order")
    count = 0

    def __init__(self):
        self.x = self.y = self.z = 0
        self.ox = self.oy = 0
        self.zoom_x = self.zoom_y = 1.0
        self.angle = 0.0
        self.mirror = False
        self.visible = True
        self.opacity = 255
        self.color = (0, 0, 0, 0)
        self.tone = (0, 0, 0, 0)
        self.invert = False
        self.src_x, self.src_w, self.src_h = 0, 0, 0
        self.blend = 0
        self.bitmap = None    # ("graphic", name) / ("battler", slot index)
        self.bw = self.bh = 0
        self.battler = None   # the battler index a battler sprite is
        Sprite.count += 1
        self.order = Sprite.count


def color_of(s):
    return tuple(int(s[2 * i:2 * i + 2], 16) for i in range(4))


def tone_of(s):
    return tuple(int(s[3 * i:3 * i + 3], 16) for i in range(4))


class Scene:
    """What a particle needs to know about the battle: the battlers' sprites and places, the
    graphics' sizes."""

    def __init__(self, user, target, sizes, rng):
        self.user, self.target = user, target   # battler indices (None: none)
        self.sizes = sizes                       # graphic -> (w, h) or None
        self.rng = rng
        self.battlers = {}
        for i in (0, 1):
            s = Sprite()
            s.battler = i
            s.bitmap = ("battler", i)
            s.bw = s.bh = BATTLER_H
            s.ox, s.oy = BATTLER_H // 2, BATTLER_H
            s.x, s.y = FEET[i]
            s.z = BATTLER_Z[i]
            self.battlers[i] = s
        self.user_coords = CENTRES[user] if user is not None else None
        self.target_coords = {target: CENTRES[target]} if target is not None else {}


def xy_focus(part, scene, target_idx):
    f = part.get("focus", "foreground")
    u, t = scene.user, target_idx
    uc = scene.user_coords
    tc = scene.target_coords.get(t) if t is not None else None
    if f in SCREEN:
        return None
    if f == "user":
        return [uc]
    if f == "user_position":
        return [(uc[0], FEET[u][1])]
    if f == "target":
        return [tc]
    if f == "target_position":
        return [(tc[0], FEET[t][1])]
    if f == "user_and_target":
        return [uc, tc]
    if f == "user_position_and_target":
        return [(uc[0], FEET[u][1]), tc]
    if f == "user_and_target_position":
        return [uc, (tc[0], FEET[t][1])]
    if f == "user_position_and_target_position":
        return [(uc[0], FEET[u][1]), (tc[0], FEET[t][1])]
    if f in ("user_side_foreground", "user_side_background"):
        return [FEET[u]]
    if f in ("non_user_side_foreground", "non_user_side_background"):
        return [FEET[1 - u]]
    if f in ("target_side_foreground", "target_side_background"):
        return [FEET[t]]
    if f == "user_and_other_side":
        return [uc, FEET[1 - u]]
    return None


def z_focus(part, scene, target_idx):
    f = part.get("focus", "foreground")
    u, t = scene.user, target_idx

    def pos(i):
        return 1000 + (100 * ((i // 2) + 1)) * (1 if i % 2 == 0 else -1)

    if f == "foreground":
        return 2000
    if f == "midground":
        return 1000
    if f == "background":
        return 0
    if f in ("user", "user_position"):
        return pos(u)
    if f in ("target", "target_position"):
        return pos(t)
    if f in WITH_BOTH:
        return [pos(u), pos(t)]
    if f in ("user_side_foreground", "target_side_foreground"):
        i = u if f == "user_side_foreground" else t
        return 2000 if i % 2 == 0 else 1000
    if f in ("user_side_background", "target_side_background"):
        i = u if f == "user_side_background" else t
        return 1000 if i % 2 == 0 else 0
    if f == "non_user_side_foreground":
        return 2000 if u % 2 == 1 else 1000
    if f == "non_user_side_background":
        return 1000 if u % 2 == 1 else 0
    if f == "user_and_other_side":
        return [pos(u), 1000 + (1000 if u % 2 == 1 else 0)]
    return 0


def apply_xy(prop, value, focus):
    i = 0 if prop == "x" else 1
    if focus:
        if len(focus) == 2:
            return focus[0][i] + int((value / float(SEPARATION[i])) * (focus[1][i] - focus[0][i]))
        return value + focus[0][i]
    return value


def apply_z(z, focus):
    if isinstance(focus, list):
        d = SEPARATION[2]
        if z >= 0:
            return focus[0] + z if focus[0] > focus[1] else focus[0] - z
        if z <= d:
            return focus[1] + z + d if focus[0] > focus[1] else focus[1] - z + d
        return focus[0] + int((z / float(d)) * (focus[1] - focus[0]))
    if focus is not None:
        return z + focus
    return z


def angle_between(fx, fy, tx, ty):
    ret = -math.atan2(float(ty - fy), float(tx - fx)) * 180 / math.pi
    return ret + 360 if ret < 0 else ret


def initial_angle_between(particle_xy, focus, offset):
    fx = fy = 0
    if focus:
        fx = focus[1][0] if len(focus) == 2 else focus[0][0]
        fy = focus[1][1] if len(focus) == 2 else focus[0][1]
    px, py = particle_xy
    if focus:
        if len(focus) == 2:
            px = focus[0][0] + int((px / float(SEPARATION[0])) * (focus[1][0] - focus[0][0]))
            py = focus[0][1] + int((py / float(SEPARATION[1])) * (focus[1][1] - focus[0][1]))
        else:
            px += focus[0][0]
            py += focus[0][1]
    px += offset[0]
    py += offset[1]
    return angle_between(px, py, fx, fy)


def first_set_xy(part):
    """The particle's first X / Y (or emitter X / Y) Set (initial_angle_between with a particle)."""
    out = [0, 0]
    keys = ("x", "y") if part["emitter_type"] == "none" else ("emitter_x", "emitter_y")
    for i, k in enumerate(keys):
        for c in part["cmds"].get(k, []):
            if c[1] > 0:
                break
            out[i] = c[2]
            break
    return out


def set_bitmap(part, sprite, scene, target_idx):
    """Helper.set_bitmap_and_origin."""
    g = part.get("graphic") or ""
    if g in BATTLER_GRAPHICS:
        idx = scene.user if g.startswith("USER") else target_idx
        sprite.bitmap = ("battler", idx)
        sprite.bw = sprite.bh = BATTLER_H
        sprite.src_w = sprite.src_h = BATTLER_H
        sprite.ox, sprite.oy = BATTLER_H // 2, BATTLER_H
        return
    size = scene.sizes(g)
    if not size:
        sprite.bitmap = None
        return
    w, h = size
    sprite.bitmap = ("graphic", g)
    sprite.bw, sprite.bh = w, h
    sprite.src_x, sprite.src_w, sprite.src_h = 0, w, h
    if part.get("focus") in SCREEN and w >= SCREEN_W and h >= SCREEN_H - MESSAGE_BAR:
        sprite.ox = sprite.oy = 0
    elif w > h * 2:
        sprite.src_w = h
        sprite.ox, sprite.oy = h // 2, h // 2
    else:
        sprite.ox, sprite.oy = w // 2, h // 2
    if re.search(r"\[\s*bottom\s*\]\s*$", g, re.I):
        sprite.oy = h


class Particle:
    """AnimationPlayer::ParticleSprite."""

    def __init__(self, name):
        self.name = name
        self.offsets = {}
        self.procs = []
        self.sprite = None      # [main, second layer?]
        self.tiled = None
        self.is_battler = False
        self.emitter = {"type": "none", "start_time": 0}
        self.values = dict(KEYFRAME_DEFAULTS)
        self.focus_xy = None
        self.offset_xy = [0, 0]
        self.focus_z = 0
        self.initial_angle = "none"
        self.rand_inv_angle = self.rand_inv_flip = False
        self.foe_inv_x = self.foe_inv_y = self.foe_inv_z = self.foe_flip = False
        self.sounds = []        # (time, property, value) the SE particle plays
        self.part = None

    def add(self, prop, start, dur, value, interp="none"):
        self.procs.append([prop, start, dur, value, interp, None, None])

    def reset(self):
        self.values = dict(KEYFRAME_DEFAULTS)
        if self.is_battler:
            self.values["visible"] = True
        for prop, v in list(self.values.items()):
            self.apply(prop, v)
        for p in self.procs:
            p[5] = None

    def update_value(self, p, t):
        prop = p[0]
        if p[2] == 0:
            self.values[prop] = p[3]
            p[5] = False
            return
        if prop in ("color", "color2"):
            a, b = color_of(p[6]), color_of(p[3])
            self.values[prop] = "".join("%02X" % max(0, min(255, interpolate(p[4], a[i], b[i], p[2], p[1], t))) for i in range(4))
        elif prop in ("tone", "tone2"):
            a, b = tone_of(p[6]), tone_of(p[3])
            out = ""
            for i in range(4):
                v = interpolate(p[4], a[i], b[i], p[2], p[1], t)
                out += ("+" if v >= 0 else "-") + "%02X" % abs(v)
            self.values[prop] = out
        else:
            self.values[prop] = interpolate(p[4], p[6], p[3], p[2], p[1], t)
        if t >= p[1] + p[2]:
            p[5] = False

    def emitter_motion(self, t, changed):
        e = self.emitter
        if e["type"] == "none":
            return
        dt = t - e["start_time"]
        kind = e["type"]
        if kind in ("straight", "projectile"):
            if e["speed_x"] != 0:
                self.values["auto_movement_x"] = rround(e["speed_x"] * dt)
                changed.append("x")
            g = e["gravity"] if kind == "projectile" else 0
            if e["speed_y"] != 0 or g != 0:
                self.values["auto_movement_y"] = rround(e["speed_y"] * dt + g * dt * dt / 2)
                changed.append("y")
        elif kind == "dampened":
            use = dt
            if e["deceleration"] > 0:
                bal = abs(e["speed"] / float(e["deceleration"]))
                use = min(use, bal)
            if e["speed_x"] != 0:
                self.values["auto_movement_x"] = rround(e["speed_x"] * use + e["deceleration_x"] * use * use / 2)
                changed.append("x")
            if e["speed_y"] != 0:
                self.values["auto_movement_y"] = rround(e["speed_y"] * use + e["deceleration_y"] * use * use / 2)
                changed.append("y")
        elif kind == "helix":
            sign = -1 if e["clockwise"] else 1
            if e["period_x"] != 0:
                a = (e["direction"] or 0) + (360 * dt / e["period_x"]) * sign
                self.values["auto_movement_x"] = self.values["radius_x"] * e["radius_x_mult"] * math.sin(math.radians(a))
                changed.append("x")
            if e["speed"] != 0:
                self.values["auto_movement_y"] = rround(e["speed"] * dt)
                changed.append("y")
            if e["period_z"] != 0:
                a = (e["direction"] or 0) + (360 * dt / e["period_z"]) * sign
                self.values["auto_movement_z"] = self.values["radius_z"] * e["radius_z_mult"] * math.cos(math.radians(a))
                changed.append("z")
        elif kind == "polar":
            if e["period_x"] != 0:
                a = (e["direction"] or 0) + (360 * dt / e["period_x"]) * (-1 if e["clockwise"] else 1)
                self.values["auto_movement_x"] = self.values["radius_x"] * e["radius_x_mult"] * math.cos(math.radians(a))
                changed.append("x")
            if e["period_y"] != 0:
                a = (e["direction"] or 0) + (360 * dt / e["period_y"])
                self.values["auto_movement_y"] = -self.values["radius_y"] * e["radius_y_mult"] * math.sin(math.radians(a))
                changed.append("y")

    def update(self, t):
        changed = []
        for p in self.procs:
            if p[1] > t or p[5] is False:
                continue
            if p[5] is None:
                p[6] = self.values.get(p[0])
                p[5] = True
            self.update_value(p, t)
            changed.append(p[0])
            if self.sprite is None and p[0] in ("se", "user_cry", "target_cry") and p[2] == 0:
                self.sounds.append((p[1], p[0], p[3]))
        self.emitter_motion(t, changed)
        seen = set()
        for prop in changed:
            if prop not in seen:
                seen.add(prop)
                self.apply(prop, self.values.get(prop))

    # ApplySpriteProperty
    def apply(self, prop, value):
        if not self.sprite:
            return
        s0 = self.sprite[0]
        s1 = self.sprite[1] if len(self.sprite) > 1 else None
        v = self.values
        em = self.emitter
        off = self.offsets
        if prop in ("x", "spawn_x_offset", "spawn_x_multiplier"):
            val = rround(v["x"]) + (v.get("auto_movement_x") or 0)
            spawn = (off.get("spawn_x") or 0) + (v["spawn_x_offset"] or 0)
            spawn *= v["spawn_x_multiplier"] / 100.0
            val += spawn
            val += off.get("emitter_x") or 0
            val *= em.get("x_multiplier", 1)
            if self.foe_inv_x:
                val = -val
            s0.x = apply_xy("x", val, self.focus_xy) + self.offset_xy[0]
            self.apply("x2", v["x2"])
            if self.tiled:
                w = s0.src_w or 1
                s0.x = s0.x % w
                for i, spr in enumerate(self.tiled):
                    spr.x = s0.x - (w if i % 2 == 0 else 0)
            self.override_angle()
        elif prop == "x2":
            if s1:
                s1.x = s0.x + value
        elif prop in ("y", "spawn_y_offset", "spawn_y_multiplier"):
            val = rround(v["y"]) + (v.get("auto_movement_y") or 0)
            spawn = (off.get("spawn_y") or 0) + (v["spawn_y_offset"] or 0)
            spawn *= v["spawn_y_multiplier"] / 100.0
            val += spawn
            val += off.get("emitter_y") or 0
            val *= em.get("y_multiplier", 1)
            if self.foe_inv_y:
                val = -val
            s0.y = apply_xy("y", val, self.focus_xy) + self.offset_xy[1]
            self.apply("y2", v["y2"])
            if self.tiled:
                h = s0.src_h or 1
                s0.y = s0.y % h
                for i, spr in enumerate(self.tiled):
                    spr.y = s0.y - (h if i > 0 else 0)
            self.override_angle()
        elif prop == "y2":
            if s1:
                s1.y = s0.y + value
        elif prop in ("r", "theta"):
            d, a = v["r"], v["theta"]
            v["x"] = rround(d * math.cos(math.radians(a)))
            v["y"] = rround(-d * math.sin(math.radians(a)))
            self.apply("x", v["x"])
            self.apply("y", v["y"])
        elif prop in ("spawn_r_offset", "spawn_theta_offset", "spawn_r_multiplier"):
            d = (off.get("spawn_r") or 0) + (v["spawn_r_offset"] or 0)
            d *= v["spawn_r_multiplier"] / 100.0
            a = (off.get("spawn_theta") or 0) + (v["spawn_theta_offset"] or 0)
            v["spawn_x_offset"] = d * math.cos(math.radians(a)) - (off.get("spawn_x") or 0)
            v["spawn_y_offset"] = -d * math.sin(math.radians(a)) - (off.get("spawn_y") or 0)
            self.apply("x", v["x"])
            self.apply("y", v["y"])
        elif prop == "z":
            val = value + (v.get("auto_movement_z") or 0) + (off.get("z") or 0) + (em.get("z") or 0)
            if self.foe_inv_z:
                val = (SEPARATION[2] - val) if isinstance(self.focus_z, list) else -val
            s0.z = apply_z(val, self.focus_z)
            self.apply("z2", v["z2"])
            for spr in self.tiled or ():
                spr.z = s0.z
        elif prop == "z2":
            if s1:
                s1.z = s0.z + value
        elif prop == "zoom_x":
            val = value + (off.get("zoom_x") or 0)
            val *= em.get("zoom_multiplier", 1) * em.get("zoom_mult", 1) * em.get("zoom_x_mult", 1)
            s0.zoom_x = val / 100.0
            self.apply("zoom_x2", v["zoom_x2"])
        elif prop == "zoom_x2":
            if s1:
                s1.zoom_x = s0.zoom_x * value / 100.0
        elif prop == "zoom_y":
            val = value + (off.get("zoom_y") or 0)
            val *= em.get("zoom_multiplier", 1) * em.get("zoom_mult", 1) * em.get("zoom_y_mult", 1)
            s0.zoom_y = val / 100.0
            self.apply("zoom_y2", v["zoom_y2"])
        elif prop == "zoom_y2":
            if s1:
                s1.zoom_y = s0.zoom_y * value / 100.0
        elif prop == "angle":
            if self.initial_angle == "always_particle_to_focus":
                self.override_angle()
            else:
                s0.angle = value + (off.get("angle") or 0) + (em.get("angle") or 0)
            if self.rand_inv_angle:
                s0.angle *= -1
            self.apply("angle2", v["angle2"])
        elif prop == "angle2":
            if s1:
                nv = -value if self.rand_inv_angle else value
                s1.angle = s0.angle + nv
        elif prop == "flip":
            m = bool(value)
            if self.foe_flip:
                m = not m
            if self.rand_inv_flip:
                m = not m
            s0.mirror = m
            self.apply("flip2", v["flip2"])
            for spr in self.tiled or ():
                spr.mirror = m
        elif prop == "flip2":
            if s1:
                s1.mirror = (not s0.mirror) if value else s0.mirror
        elif prop == "visible":
            for spr in self.sprite:
                spr.visible = bool(value)
            for spr in self.tiled or ():
                spr.visible = bool(value)
        elif prop == "opacity":
            val = value + (off.get("opacity") or 0)
            val *= em.get("opacity_multiplier", 1)
            s0.opacity = max(0, min(255, int(val)))
            if s1:
                self.apply("opacity2", v["opacity2"])
            for spr in self.tiled or ():
                spr.opacity = s0.opacity
        elif prop == "opacity2":
            if s1:
                s1.opacity = max(0, min(255, int(s0.opacity + value * em.get("opacity_multiplier", 1))))
        elif prop == "color":
            if not self.color_locked():
                s0.color = color_of(value)
                for spr in self.tiled or ():
                    spr.color = s0.color
        elif prop == "color2":
            if s1:
                s1.color = color_of(value)
        elif prop == "tone":
            s0.tone = tone_of(value)
            for spr in self.tiled or ():
                spr.tone = s0.tone
        elif prop == "tone2":
            if s1:
                s1.tone = tone_of(value)
        elif prop == "invert_color":
            s0.invert = bool(value)
            self.apply("invert_color2", v["invert_color2"])
            for spr in self.tiled or ():
                spr.invert = s0.invert
        elif prop == "invert_color2":
            if s1:
                s1.invert = (not s0.invert) if value else s0.invert
        elif prop == "frame":
            val = value + (off.get("frame") or 0)
            if not self.is_battler:
                s0.src_x = int(math.floor(val)) * s0.src_w
        elif prop == "frame2":
            if s1:
                s1.src_x = int(math.floor(value)) * s1.src_w
        elif prop == "blending":
            s0.blend = int(value)
            for spr in self.tiled or ():
                spr.blend = s0.blend
        elif prop == "blending2":
            if s1:
                s1.blend = int(value)

    def color_locked(self):
        return self.emitter.get("color_set") is not None

    def override_angle(self):
        if self.initial_angle != "always_particle_to_focus":
            return
        s0 = self.sprite[0]
        f = self.focus_xy
        tx = (f[1][0] if len(f) == 2 else f[0][0]) if f else 0
        ty = (f[1][1] if len(f) == 2 else f[0][1]) if f else 0
        s0.angle = angle_between(s0.x, s0.y, tx + self.offset_xy[0], ty + self.offset_xy[1])
        s0.angle += self.offsets.get("angle") or 0
        s0.angle += self.values["angle"]
        self.apply("angle2", self.values["angle2"])


def invert_flags(target, part, scene, target_idx, no_user):
    rel = -1
    f = part.get("focus")
    if f in WITH_USER:
        rel = scene.user
    elif f in WITH_TARGET:
        rel = target_idx
    if (rel >= 0 and rel % 2 == 1) or (rel < 0 and not no_user and scene.user is not None and scene.user % 2 == 1):
        target.foe_inv_z = bool(part.get("foe_invert_z"))
        if f not in WITH_BOTH:
            target.foe_inv_x = bool(part.get("foe_invert_x"))
            target.foe_inv_y = bool(part.get("foe_invert_y"))
            target.foe_flip = bool(part.get("foe_flip"))


def battler_offset(part, scene, target_idx, sprite):
    """Helper.get_xy_offset and the battler sprites' own origin."""
    off = [0, 0]
    if part.get("graphic") in BATTLER_GRAPHICS and sprite is not None:
        off[1] += BATTLER_H // 2
    return off


class Player:
    def __init__(self, an, user, target, sizes, seed):
        self.an = an
        self.rng = random.Random(seed)
        self.scene = Scene(user, target, sizes, self.rng)
        self.fps = an["fps"] or 20
        self.particles = []
        self.emitters = []
        self.notes = set()
        for part in an["particles"]:
            if part.get("mask_graphic"):
                self.notes.add("mask")
            if part["emitter_type"] != "none":
                self.emitters.append(Emitter(self, part))
                continue
            if part.get("focus") in WITH_TARGET and target is not None:
                self.particles.append(self.make(part, target))
            else:
                self.particles.append(self.make(part, target))
        for p in self.particles:
            p.reset()
        for s in an["scripts"]:
            if s in ("darkpulse", "earthquake", "bulldoze"):
                self.notes.add(s)

    def secs(self, frame):
        return frame / float(self.fps)

    def make(self, part, target_idx):
        sc = self.scene
        p = Particle(part["name"])
        p.part = part
        name = part["name"]
        if name == "User":
            if sc.user is None:
                return p
            p.sprite = [sc.battlers[sc.user]]
            p.is_battler = True
        elif name == "Target":
            if target_idx is None:
                return p
            p.sprite = [sc.battlers[target_idx]]
            p.is_battler = True
        elif name != "SE":
            p.sprite = [Sprite()]
            if part.get("second_layer"):
                p.sprite.append(Sprite())
            for spr in p.sprite:
                set_bitmap(part, spr, sc, target_idx)
            if part.get("tiled_graphic"):
                p.tiled = []
                for _ in range(3):
                    spr = Sprite()
                    set_bitmap(part, spr, sc, target_idx)
                    p.tiled.append(spr)
        # coordinates
        p.focus_xy = xy_focus(part, sc, target_idx)
        p.offset_xy = battler_offset(part, sc, target_idx, p.sprite[0] if p.sprite else None)
        p.focus_z = z_focus(part, sc, target_idx)
        invert_flags(p, part, sc, target_idx, self.an["no_user"])
        # base offsets
        p.initial_angle = part.get("initial_angle", "none")
        rel = sc.user if part.get("focus") in WITH_USER else (target_idx if part.get("focus") in WITH_TARGET else -1)
        if rel is not None and rel >= 0 and p.initial_angle == "particle_to_focus":
            p.offsets["angle"] = initial_angle_between(first_set_xy(part), p.focus_xy, p.offset_xy)
        if part.get("random_angle_range"):
            p.offsets["angle"] = ruby_rand(self.rng, -part["random_angle_range"], part["random_angle_range"])
        p.rand_inv_angle = bool(part.get("random_invert_angle"))
        p.rand_inv_flip = bool(part.get("random_invert_flip"))
        # commands
        if p.sprite and not p.is_battler:
            first = first_frame(part) if part["cmds"] else -1
            if first >= 0:
                p.add("visible", self.secs(first), 0, True)
                if part.get("random_frame_max"):
                    p.add("frame", self.secs(first), 0, ruby_rand(self.rng, 0, part["random_frame_max"]))
        for prop, cmds in part["cmds"].items():
            if prop in ("x", "y") and part.get("polar_coordinates"):
                continue
            if prop in ("r", "theta") and not part.get("polar_coordinates"):
                continue
            for c in cmds:
                if c[1] > 0:
                    p.add(prop, self.secs(c[0]), self.secs(c[1]), c[2], c[3] or "linear")
                elif p.sprite:
                    p.add(prop, self.secs(c[0]), 0, c[2])
                elif prop in ("se", "user_cry", "target_cry"):
                    p.add(prop, self.secs(c[0]), 0, list(c[2:]) if prop == "se" else list(c[2:]))
        return p

    def update(self, t):
        for p in self.particles:
            p.update(t)
        for e in self.emitters:
            e.update(t)
        self.scripts(t)

    # the pack's scripts that change particles (008_BattleAnimationPlayer_scripts.rb)
    def scripts(self, t):
        names = self.an["scripts"]
        if "protect" in names:
            colors = [(0, 0, 0, 0), (32, 168, 248, 160), (32, 248, 168, 160)]
            for e in self.emitters:
                for ep in e.made:
                    if ep.emitter.get("color_set") is None:
                        ep.sprite[0].color = self.rng.choice(colors)
                        ep.emitter["color_set"] = True
        if "roost" in names:
            for e in self.emitters:
                for ep in e.made:
                    if ep.emitter.get("angle_set"):
                        continue
                    m = re.search(r"Feather echo emitter (\d)", ep.name)
                    if not m:
                        continue
                    for p in self.particles:
                        if p.name == "Feather " + m.group(1) and p.sprite:
                            ep.sprite[0].angle = p.sprite[0].angle
                            ep.emitter["angle_set"] = True
        if "swift" in names:
            for e in self.emitters:
                for ep in e.made:
                    if ep.emitter.get("color_set") is not None:
                        continue
                    m1 = re.search(r"Star trail emitter (\d)", ep.name)
                    m2 = re.search(r"Hit sparks emitter (\d)", ep.name)
                    src = ("Launched star " + m1.group(1)) if m1 else (("Hit circle " + m2.group(1)) if m2 else None)
                    if not src:
                        continue
                    for p in self.particles:
                        if p.name == src and p.sprite:
                            ep.sprite[0].color = p.sprite[0].color
                            ep.emitter["color_set"] = True
        if "toxicspikes" in names and self.scene.user is not None:
            start, fade, linger = 34 / 20.0, 7 / 20.0, 1 / 20.0
            side = self.scene.user % 2
            for s in self.scene.battlers.values():
                if s.battler % 2 == side:
                    continue
                if t < start:
                    continue
                m = t - start
                if m < fade + linger:
                    a = lerp(0, 160, fade, 0, m)
                else:
                    a = lerp(160, 0, fade, 0, m - fade - linger)
                s.color = (168, 0, 248, int(a))

    def sprites(self):
        """Every sprite there is now, in the order they were made."""
        out = []
        for p in self.particles:
            out.extend(self.sprites_of(p))
        for e in self.emitters:
            for p in e.made:
                out.extend(self.sprites_of(p))
        return out

    @staticmethod
    def sprites_of(p):
        if not p.sprite:
            return []
        out = []
        for i, s in enumerate(p.sprite):
            if p.is_battler:
                continue
            out.append((p, s, i))
        for s in p.tiled or ():
            out.append((p, s, 0))
        return out

    def sounds(self):
        out = []
        for p in self.particles:
            out.extend(p.sounds)
        return out


class Emitter:
    def __init__(self, player, part):
        self.player = player
        self.part = part
        self.values = dict(KEYFRAME_DEFAULTS)
        self.procs = []         # the particles' commands, from the emitter's first one
        self.eprocs = []        # the emitter's own
        self.made = []
        self.next = -1.0
        rate = part.get("emitter_rate") or 1
        self.gap = 1.0 / rate
        offset = first_frame(part, PARTICLE_PROPERTIES)
        for prop, cmds in part["cmds"].items():
            if prop in ("x", "y") and part.get("polar_coordinates"):
                continue
            if prop in ("r", "theta") and not part.get("polar_coordinates"):
                continue
            for c in cmds:
                if prop in PARTICLE_PROPERTIES:
                    if c[1] > 0:
                        self.procs.append([prop, player.secs(c[0] - offset), player.secs(c[1]), c[2], c[3] or "linear"])
                    else:
                        self.procs.append([prop, player.secs(c[0] - offset), 0, c[2], "none"])
                else:
                    if c[1] > 0:
                        self.eprocs.append([prop, player.secs(c[0]), player.secs(c[1]), c[2], c[3] or "linear", None, None])
                    else:
                        self.eprocs.append([prop, player.secs(c[0]), 0, c[2], "none", None, None])

    def update(self, t):
        for p in self.eprocs:
            if p[1] > t or p[5] is False:
                continue
            if p[5] is None:
                p[6] = self.values.get(p[0])
                p[5] = True
            if p[2] == 0:
                self.values[p[0]] = p[3]
                p[5] = False
                if p[0] == "emitting" and p[3]:
                    self.next = p[1]
            else:
                self.values[p[0]] = interpolate(p[4], p[6], p[3], p[2], p[1], t)
                if t >= p[1] + p[2]:
                    p[5] = False
        self.emit(t)
        for p in self.made:
            p.update(t)

    def emit(self, t):
        if self.next < 0:
            return
        sc = self.player.scene
        while self.next <= t + 1e-9:
            if self.values["emitting"]:
                n = int(self.part.get("emitter_intensity") or 1)
                tgt = sc.target if self.part.get("focus") in WITH_TARGET else None
                for _ in range(n):
                    self.spawn(tgt if tgt is not None else sc.target)
            self.next += self.gap
        if not self.values["emitting"]:
            self.next = -1.0

    def spawn(self, target_idx):
        pl = self.player
        sc = pl.scene
        rng = pl.rng
        part = self.part
        v = self.values
        p = Particle(part["name"])
        p.part = part
        p.emitter["type"] = part["emitter_type"]
        p.emitter["start_time"] = self.next
        self.made.append(p)
        name = part["name"]
        if name in ("User", "Target"):
            return
        p.sprite = [Sprite()]
        if part.get("second_layer"):
            p.sprite.append(Sprite())
        for spr in p.sprite:
            set_bitmap(part, spr, sc, target_idx)
        p.focus_xy = xy_focus(part, sc, target_idx)
        p.offset_xy = battler_offset(part, sc, target_idx, p.sprite[0])
        p.focus_z = z_focus(part, sc, target_idx)
        if part.get("emitter_position_polar_coordinates"):
            p.offsets["emitter_x"] = rround(v["emitter_r"] * math.cos(math.radians(v["emitter_theta"])))
            p.offsets["emitter_y"] = rround(-v["emitter_r"] * math.sin(math.radians(v["emitter_theta"])))
        else:
            p.offsets["emitter_x"] = v["emitter_x"]
            p.offsets["emitter_y"] = v["emitter_y"]
        # flips
        if part.get("random_invert_angle") and rng.randint(0, 1) == 0:
            p.rand_inv_angle = True
        if part.get("random_invert_flip") and rng.randint(0, 1) == 0:
            p.rand_inv_flip = True
        invert_flags(p, part, sc, target_idx, pl.an["no_user"])
        # movement
        e = p.emitter
        for src, dst in (("emit_speed", "speed"), ("emit_direction", "direction"), ("emit_gravity", "gravity"),
                         ("emit_deceleration", "deceleration"), ("emit_period_x", "period_x"),
                         ("emit_period_y", "period_y"), ("emit_period_z", "period_z")):
            val = v[src]
            rngv = v[src + "_range"]
            if rngv > 0:
                val += ruby_rand(rng, -rngv, rngv)
            e[dst] = val
        for k in ("period_x", "period_y", "period_z"):
            e[k] = e[k] / 100.0
        for src, dst in (("emit_radius_x_range", "radius_x_mult"), ("emit_radius_y_range", "radius_y_mult"),
                         ("emit_radius_z_range", "radius_z_mult"), ("emit_zoom_range", "zoom_mult"),
                         ("emit_zoom_x_range", "zoom_x_mult"), ("emit_zoom_y_range", "zoom_y_mult")):
            val = v[src]
            if val > 0:
                val = ruby_rand(rng, -val, val)
            e[dst] = (val + 100) / 100.0
        e["clockwise"] = v["emit_clockwise"]
        e["z"] = v["emit_z_offset"] or 0
        e["angle"] = v["emit_angle_offset"] or 0
        e["x_multiplier"] = v["emit_x_multiplier"] / 100.0
        e["y_multiplier"] = v["emit_y_multiplier"] / 100.0
        e["zoom_multiplier"] = v["emit_zoom_multiplier"] / 100.0
        e["opacity_multiplier"] = v["emit_opacity_multiplier"] / 100.0
        speed, ang = e["speed"], e["direction"]
        e["speed_x"] = speed * math.cos(math.radians(ang))
        e["speed_y"] = -speed * math.sin(math.radians(ang))
        dec = e["deceleration"]
        dx = dec * abs(math.cos(math.radians(ang)))
        dy = dec * abs(math.sin(math.radians(ang)))
        if e["speed_x"] > 0:
            dx = -dx
        if e["speed_y"] > 0:
            dy = -dy
        e["deceleration_x"], e["deceleration_y"] = dx, dy
        # base offsets: where it spawns, its angle
        if part.get("emitter_spawn_polar_coordinates"):
            r = v["spawn_r"]
            if v["spawn_r_range"] > 0:
                r += ruby_rand(rng, -v["spawn_r_range"], v["spawn_r_range"])
            th = v["spawn_theta"]
            if v["spawn_theta_range"] > 0:
                th += ruby_rand(rng, -v["spawn_theta_range"], v["spawn_theta_range"])
            sx = rround(r * math.cos(math.radians(th)))
            sy = rround(-r * math.sin(math.radians(th)))
            p.offsets["spawn_r"] = r
            p.offsets["spawn_theta"] = th
        else:
            sx = v["spawn_x"]
            if v["spawn_x_range"] > 0:
                sx += ruby_rand(rng, -v["spawn_x_range"], v["spawn_x_range"])
            sy = v["spawn_y"]
            if v["spawn_y_range"] > 0:
                sy += ruby_rand(rng, -v["spawn_y_range"], v["spawn_y_range"])
        p.offsets["spawn_x"] = sx
        p.offsets["spawn_y"] = sy
        p.initial_angle = part.get("initial_angle", "none")
        f = part.get("focus")
        rel = sc.user if f in WITH_USER else (target_idx if f in WITH_TARGET else -1)
        if rel is not None and rel >= 0:
            if p.initial_angle == "particle_to_focus":
                p.offsets["angle"] = initial_angle_between([(e.get("emitter_x") or 0) + sx, (e.get("emitter_y") or 0) + sy],
                                                           p.focus_xy, p.offset_xy)
            elif p.initial_angle == "emitter_to_focus":
                p.offsets["angle"] = initial_angle_between(first_set_xy(part), p.focus_xy, p.offset_xy)
        if p.initial_angle == "emitted_direction":
            if "emit_direction" not in part["cmds"] and "emit_direction_range" not in part["cmds"]:
                a = rround(math.atan2(-sy, float(sx)) * 180 / math.pi)
            else:
                a = e["direction"]
            if p.rand_inv_angle:
                a = -a
            if v["emit_x_multiplier"] != 100 or v["emit_y_multiplier"] != 100:
                x = math.cos(math.radians(a)) * v["emit_x_multiplier"] / 100.0
                y = math.sin(math.radians(a)) * v["emit_y_multiplier"] / 100.0
                if x == 0:
                    a = 270 if y > 0 else 90
                else:
                    a = math.atan(y / x) * 180 / math.pi
                if x < 0:
                    a += 180
            p.offsets["angle"] = a
        if part.get("random_angle_range"):
            a = ruby_rand(rng, -part["random_angle_range"], part["random_angle_range"])
            p.offsets["angle"] = (p.offsets.get("angle") or 0) + a
        # commands
        if first_frame(part, PARTICLE_PROPERTIES) >= 0:
            for prop in ("x", "y", "r", "theta", "z", "zoom_x", "zoom_y", "angle", "flip", "opacity"):
                if prop in ("x", "y") and part.get("polar_coordinates"):
                    continue
                if prop in ("r", "theta") and not part.get("polar_coordinates"):
                    continue
                p.add(prop, self.next, 0, KEYFRAME_DEFAULTS[prop])
            p.add("visible", self.next, 0, True)
        if part.get("random_frame_max"):
            p.add("frame", self.next, 0, ruby_rand(rng, 0, part["random_frame_max"]))
        for c in self.procs:
            if c[2] > 0:
                p.add(c[0], self.next + c[1], c[2], c[3], c[4] or "linear")
            else:
                p.add(c[0], self.next + c[1], 0, c[3])


# ---------- baking ----------------------------------------------------------------------------

def visual_centre(s):
    """Where a battler picture's centre is (its origin is its feet: it zooms and turns about them)."""
    a = math.radians(s.angle)
    h = (s.bh / 2.0) * s.zoom_y
    # the vector feet -> centre is (0, -h) turned anticlockwise by the angle (y down)
    return s.x - h * math.sin(a), s.y - h * math.cos(a)


def bake(an, user, target, sizes, seed=1):
    """Plays the animation with its user at battler index `user` (0 bottom, 1 top) ->
    {frames: [[sprite record]], sounds: [(frame, kind, value)], notes, length}. A sprite record:
    {kind: "graphic" / "copy" / "battler", ...} in the fixed layout (Essentials' screen)."""
    Sprite.count = 0
    pl = Player(an, user, target, sizes, seed)
    n = duration(an)
    secs = n / float(pl.fps)
    count = max(1, int(math.ceil(secs * FPS_OUT - 1e-9)))
    frames = []
    for k in range(count):
        t = k / float(FPS_OUT)
        pl.update(t)
        recs = []
        for p, s, layer in pl.sprites():
            if not s.visible or s.opacity <= 0 or not s.bitmap:
                continue
            rec = record(p, s)
            if rec:
                recs.append(rec)
        # the battlers themselves
        for i, s in pl.scene.battlers.items():
            cx, cy = visual_centre(s)
            recs.append({"kind": "battler", "who": i, "x": cx, "y": cy, "zx": s.zoom_x, "zy": s.zoom_y,
                         "angle": s.angle, "opacity": s.opacity if s.visible else 0, "color": s.color,
                         "tone": s.tone, "z": s.z, "order": s.order, "focus": "battler"})
        frames.append(recs)
    sounds = []
    for t, kind, value in pl.sounds():
        f = int(math.ceil(t * FPS_OUT - 1e-9))
        if f < count:
            sounds.append((f, kind, value))
    return {"frames": frames, "sounds": sounds, "notes": pl.notes, "length": count}


def record(p, s):
    kind, what = s.bitmap
    base = {"z": s.z, "order": s.order, "focus": p.part.get("focus", "foreground"), "zx": s.zoom_x,
            "zy": s.zoom_y, "angle": s.angle, "opacity": s.opacity, "blend": s.blend, "mirror": s.mirror,
            "color": s.color, "tone": s.tone, "invert": s.invert}
    if kind == "battler":
        cx, cy = visual_centre(s)
        base.update(kind="copy", who=what, x=cx, y=cy)
        return base
    w, h = s.bw, s.bh
    fw, fh = s.src_w, s.src_h
    if s.src_x >= w or s.src_x < 0:
        return None   # a frame past the sheet's end: nothing
    base.update(kind="graphic", graphic=what, sx=s.src_x, sw=fw, sh=fh, ox=s.ox, oy=s.oy, x=s.x, y=s.y)
    return base


# ---------- into cels -------------------------------------------------------------------------

# a cel (src/ess_core.lua): pattern, x, y, focus, zoom x, zoom y, angle, opacity, blend, mirror,
# priority, colour r g b a, tone r g b gray, invert; trailing defaults left off
CEL_DEFAULTS = [None, None, None, None, 100, 100, 0, 255, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
# the bands the player draws in: 0 behind the top battler, 4 between the two, 1 in front of the bottom one
PRIO_BEHIND, PRIO_FRONT, PRIO_BETWEEN = 0, 1, 4


def follows(focus, user, target):
    """The cel's focus: 2 the bottom battler, 1 the top one, 3 the line between them, 4 the screen."""
    def slot(i):
        return 2 if i == 0 else 1
    if focus in SCREEN:
        return 4
    if focus in WITH_BOTH or focus == "user_and_other_side":
        return 3
    if focus in ("user", "user_position", "user_side_foreground", "user_side_background"):
        return slot(user)
    if focus in ("non_user_side_foreground", "non_user_side_background"):
        return slot(1 - user)
    if focus in ("target", "target_position", "target_side_foreground", "target_side_background"):
        return slot(target if target is not None else 1 - user)
    return 4


def focus_of(r, user, target):
    """follows(), but a screen-sized picture on a side (Surf's water, on the user's side) goes by the
    screen: a side keeps its place on Essentials' screen, while a battler-focused cel follows where
    Gen 3 draws that battler, a few pixels off Essentials' place scaled down, so the picture would
    miss the battle's edge (and so not cover the battle, for WoobleView to spread over the screen)."""
    if (r["kind"] == "graphic" and "_side_" in r["focus"] and r["sw"] >= SCREEN_W
            and r["sh"] >= SCREEN_H - MESSAGE_BAR):
        return 4
    return follows(r["focus"], user, target)


def prio_of(z):
    if z >= BATTLER_Z[0]:
        return PRIO_FRONT
    if z >= BATTLER_Z[1]:
        return PRIO_BETWEEN
    return PRIO_BEHIND


def trim(v):
    while len(v) > 4 and v[-1] == CEL_DEFAULTS[len(v) - 1]:
        v.pop()
    return v


def beside(r):
    """A picture as wide as Essentials' screen, upright, that doesn't cover all of the battle above
    the text box (Surf's water rising from below): mirrored copies of it either side, so a screen
    wider than the battle's 240 x 160 (WoobleView's Fill Screen) shows it all the way across. Past
    the battle's sides they draw nothing on a plain screen; WoobleView draws a move animation's
    pieces beside the battle uncut. Mirrored, so each copy meets the picture without a seam. One
    that covers the battle needs none: WoobleView spreads a whole-battle draw over the screen."""
    if r["kind"] != "graphic" or abs(r["angle"]) > 0.01:
        return ()
    w, h = r["sw"] * abs(r["zx"]), r["sh"] * abs(r["zy"])
    ox = (r["sw"] - r["ox"]) if r["mirror"] else r["ox"]
    left, top = r["x"] - ox * abs(r["zx"]), r["y"] - r["oy"] * abs(r["zy"])
    if w < SCREEN_W - 12 or left > 8 or left + w < SCREEN_W - 8:
        return ()
    if top <= 0.5 and top + h >= SCREEN_H - MESSAGE_BAR - 0.5:
        return ()
    out = []
    for side in (-1, 1):
        c = dict(r)
        c["x"], c["mirror"] = r["x"] + side * w, not r["mirror"]
        out.append(c)
    return out


def encode(baked, user, target, cel_of, sound_of):
    """baked (bake()) -> {frames, timing} for data/ess. cel_of(graphic, sx, sw, sh, ox, oy) -> the
    shared sheet's index (or None: nothing to draw); sound_of(file, volume, pitch) -> a sound id."""
    frames = []
    for recs in baked["frames"]:
        cels = []
        mons = []
        ordered = []
        for r in sorted(recs, key=lambda r: (r["z"], r["order"])):
            ordered.extend(beside(r))
            ordered.append(r)
        for r in ordered:
            tone = r["tone"]
            col = r["color"]
            if r["kind"] == "battler":
                p = -1 if r["who"] == 0 else -2
                v = [p, rround(r["x"]), rround(r["y"]), 2 if r["who"] == 0 else 1,
                     rround(r["zx"] * 100), rround(r["zy"] * 100), rround(r["angle"]), int(r["opacity"]),
                     0, 0, 1, col[0], col[1], col[2], col[3], tone[0], tone[1], tone[2], tone[3], 0]
                mons.append(trim(v))
                continue
            x, y = r["x"], r["y"]
            if r["kind"] == "copy":
                p = -3 if r["who"] == 0 else -4
            else:
                p = cel_of(r["graphic"], r["sx"], r["sw"], r["sh"], r["ox"], r["oy"])
                if p is None:
                    continue
                if r["mirror"] and r["ox"] * 2 != r["sw"]:
                    # Essentials mirrors a picture in place; the player mirrors it about its origin
                    d = (r["sw"] - 2 * r["ox"]) * r["zx"]
                    a = math.radians(r["angle"])
                    x, y = x + d * math.cos(a), y - d * math.sin(a)
            v = [p, rround(x), rround(y), focus_of(r, user, target),
                 rround(r["zx"] * 100), rround(r["zy"] * 100), rround(r["angle"]), int(r["opacity"]),
                 int(r["blend"]), 1 if r["mirror"] else 0, prio_of(r["z"]),
                 col[0], col[1], col[2], col[3], tone[0], tone[1], tone[2], tone[3], 1 if r["invert"] else 0]
            cels.append(trim(v))
        frames.append(mons + cels)
    timing = []
    for f, kind, value in sorted(baked["sounds"], key=lambda s: s[0]):
        if kind == "se":
            sid = sound_of(value[0], value[1], value[2])
            if sid:
                timing.append({"f": f, "t": 0, "se": sid})
        elif kind == "user_cry":
            timing.append({"f": f, "t": 0, "se": "CRY"})
    return {"frames": frames, "timing": timing}
