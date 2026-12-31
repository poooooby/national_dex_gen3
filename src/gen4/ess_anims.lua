-- The Gen 9 Move Animation Project's animations on the DS games (data/ess_anims.lua, data/ess, assets/ess; credited in
-- CREDITS.md), played by src/ess_core.lua for the moves these cartridges lack. Their own moves keep their own.
--
--   HeartGold  works out a move's pictures ahead, a record for each tick: Show.new answers with a show of ours, whose
--              record is the same for all of them (everyone at rest), and Draw.frame draws the animation over it
--   Black      asks an effect for its `scene`: MoveScene.open answers with the scene of the move it borrows, with our
--              length and nothing of its own to show; MoveStage draws our three layers where its particles would go, and
--              Motion.actor moves the Pokémon
-- A move the pack has none for, and the first turn of one that takes two, keep the borrowed animation.
local DsEss = {}

-- Essentials' pixels on these screens, against the Game Boy Advance's (the two Pokémon stand further apart)
DsEss.CEL_SCALE = 1.2
-- whose picture over the whole screen comes in pieces (Core.spread)
DsEss.TILED = { NEVER_ENDING_NIGHTMARE = true, SHATTERED_PSYCHE = true, STOKED_SPARKSURFER = true }
DsEss.ALIASES = { BEHEMOTH_BLADE = "SACRED_SWORD", BEHEMOTH_BASH = "IRON_HEAD" }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- opts: Core, data, read, mod, byNumber (our moves: number -> id), zmoves (data/gimmicks.lua's), game, log
local function player(opts)
  local Core, game = opts.Core, opts.game
  local state = Core.setData({}, { data = opts.data, read = opts.read, mod = opts.mod, log = opts.log })
  local E = { state = state, Core = Core }
  -- (Terastallizing: the frame it is white in, and crystal from then on)
  local WHITE = 14
  function E.veiled(found, frame) return found.name == "C_TERASTALLIZE" and frame < WHITE end
  local names = {}
  local function name(number, id)
    if state.data.moves[id] then names[number] = id
    elseif DsEss.ALIASES[id] then names[number] = DsEss.ALIASES[id] end
  end
  for number, id in pairs(opts.byNumber) do name(number, id) end
  for _, z in ipairs(opts.zmoves or {}) do name(z.num, z.id) end
  E.names = names

  -- foe: the user faces us; charging: the first of two turns -> { anim, frames, swapped, onUser, sounds }, or nil
  function E.find(number, foe, charging)
    local id = names[number]
    local info = id and state.data.moves[id]
    if not info or charging and info.turns then return nil end
    local md = Core.moveData(state, id)
    if not md then return nil end
    local swapped = foe and md.opp ~= nil
    local anim = swapped and md.opp or md.move
    if #(anim.frames or {}) == 0 then return nil end
    return { name = id, anim = anim, frames = #anim.frames, swapped = swapped, onUser = (info.user or info.cartUser) and true or nil,
      sounds = info.se or {}, loaded = 0 }
  end
  -- a power-up's, in place of its scene: { before it changes, after it }, or the one there is
  function E.commons(row, foe)
    local first = row.kind == "z" and "Z_POWER" or row.kind == "tera" and "TERASTALLIZE" or row.kind == "ultra" and "ULTRA_BURST"
      or not row.primal and "MEGA_EVOLUTION" or row.primal == "GROUDON" and "PRIMAL_GROUDON" or "PRIMAL_KYOGRE"
    local list = {}
    for _, which in ipairs({ first, first .. "_2" }) do
      local id = state.data.commons and state.data.commons.gimmick and state.data.commons.gimmick[which]
      local md = id and Core.moveData(state, id)
      if md then
        local swapped = foe and md.opp ~= nil
        local anim, sounds, cries = swapped and md.opp or md.move, {}, false
        for _, e in ipairs(anim.timing or {}) do
          if e.se == "CRY" then cries = true elseif e.se then sounds[#sounds + 1] = e.se end
        end
        list[#list + 1] = { name = id, anim = anim, frames = #anim.frames, swapped = swapped, common = true, cries = cries, sounds = sounds, loaded = 0 }
      end
    end
    return list[1] and list or nil
  end
  -- one sound a call, before it is needed
  function E.load(found)
    while found.loaded < #found.sounds do
      found.loaded = found.loaded + 1
      local id = found.sounds[found.loaded]
      if state.sources[id] == nil then Core.soundSource(state, id) return end
    end
  end
  function E.play(found, cry)
    return function(e)
      local gain = game.audio and tonumber(game.audio.sfxGain) or 0
      if gain <= 0 or not e.se then return end
      if e.se == "CRY" then return cry() end
      Core.playSound(state, e.se, gain, 1, false)
    end
  end
  -- user, target: { x, y, side = "player" | "enemy" }
  function E.start(found, user, target, cry, copy)
    if found.swapped then user, target = target, user end
    if found.onUser then target = user end
    local st = Core.start(state, found.anim, { ux = user.x, uy = user.y, tx = target.x, ty = target.y,
      uSide = user.side, tSide = target.side, w = 256, h = 192, scale = (tonumber(state.data.scale) or 0.375) * DsEss.CEL_SCALE,
      celScale = DsEss.CEL_SCALE, play = E.play(found, cry), drawCopy = copy, onUser = found.onUser,
      setMon = function(st, which, c)
        local who = which == "user" and st.user or st.target
        -- (without a cel of its own it isn't there)
        if not c then
          if not (found.common and which == "target") then st.pose[who.key] = false end
          return
        end
        local p = st.poses[who.key] or {}
        st.poses[who.key], st.pose[who.key] = p, p
        p.dx, p.dy, p.sx, p.sy, p.rot, p.a = Core.monPose(st, which, c)
        p.cel = c
      end })
    -- (what lies on the line between them keeps its shape)
    st.lineX = math.max(st.lineX, st.lineY)
    st.lineY = st.lineX
    -- (a backdrop is 240 x 160 and covers this one)
    st.planeScale = 1.2
    st.tiled = DsEss.TILED[found.name]
    for _, e in ipairs(st.anim.timing or {}) do
      if e.t > 0 and ((e.x or 0) ~= 0 or (e.y or 0) ~= 0) then
        if e.t <= 2 then st.bgSlides = true else st.fgSlides = true end
      end
    end
    st.user, st.target, st.pose, st.poses = user, target, {}, {}
    return st
  end
  function E.step(st, frame)
    frame = math.min(frame, st.last - 1)
    while st.frame < frame do
      st.frame = st.frame + 1
      Core.step(state, st, st.frame)
    end
  end
  -- a layer, inside the 256 x 192 of the screen it is on, or all of a battle painted wider than that
  local okField, Field = pcall(opts.require, "src.core.ds.FieldLayer")
  local bounds = okField and type(Field) == "table" and Field.bounds
  function E.layer(st, k)
    local g = love.graphics
    local x, y, w, h = 0, 0, 256, 192
    if bounds then x, y, w, h = bounds(2) end
    if x < 0 or y < 0 or w > 256 or h > 192 then st.wx, st.wy, st.ww, st.wh = x, y, w, h else st.wx = nil end
    g.push("all")
    local x1, y1 = g.transformPoint(x, y)
    local x2, y2 = g.transformPoint(x + w, y + h)
    g.intersectScissor(x1, y1, math.max(0, x2 - x1), math.max(0, y2 - y1))
    -- (copies side by side meet between pixels, not on the middle of one, which neither would paint)
    if st.wx then g.translate(0.0731, 0.0731) end
    local ok, err = pcall(Core.drawLayer, state, st, k)
    g.pop()
    if not ok and not E.warned then
      E.warned = true
      opts.log:warn("a move's animation failed to draw: %s", tostring(err))
    end
  end
  -- what a Pokémon's own cel colours it with: colour { r, g, b, a } and tone { r, g, b, gray }, or nil
  local C, colour, tone = Core.CEL, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
  function E.tint(pose)
    local c = pose.cel
    if (c[C.CA] or 0) <= 0 and (c[C.TR] or 0) == 0 and (c[C.TG] or 0) == 0 and (c[C.TB] or 0) == 0 and (c[C.TGRAY] or 0) <= 0 then return nil end
    colour[1], colour[2], colour[3], colour[4] = (c[C.CR] or 0) / 255, (c[C.CG] or 0) / 255, (c[C.CB] or 0) / 255, (c[C.CA] or 0) / 255
    tone[1], tone[2], tone[3], tone[4] = (c[C.TR] or 0) / 255, (c[C.TG] or 0) / 255, (c[C.TB] or 0) / 255, (c[C.TGRAY] or 0) / 255
    return colour, tone
  end
  function E.drop() Core.dropSounds(state) end
  opts.mod.events:on("battle.ended", E.drop)
  return E
end

-- opts: player's, and require. Returns the player and a function that ends it.
function DsEss.heartgold(opts)
  local require = opts.require
  local Show, Draw = require("src.core.game4.battle.anim.Show"), require("src.core.game4.battle.anim.Draw")
  local Pictures, Portrait = require("src.core.game4.battle.anim.Pictures"), require("src.core.game4.battle.Portrait")
  local Forms, Animation = require("src.core.game4.Forms"), require("src.core.game4.battle.Animation")
  local E = player(opts)
  local hub = Show.__ndxEss
  if not hub then
    hub = {}
    wrap(Show, "new", function(original)
      return function(b, user, target, move, dealt, effect, dolls)
        local show = original(b, user, target, move, dealt, effect, dolls)
        if show and hub.on and not effect and move then hub.on.take(show, b, user, target or user, move, dealt or 0) end
        return show
      end
    end)
    wrap(Show, "frame", function(original)
      return function(show, frame)
        local own = show.ndx
        if own then own.at(frame - show.at) end
        return original(show, frame)
      end
    end)
    wrap(Draw, "frame", function(original)
      return function(g, show, frame, field, held)
        if show.ndx and show.ndx.draw(g, frame, field, held) then return end
        return original(g, show, frame, field, held)
      end
    end)
    wrap(Animation, "ahead", function(original)
      return function(b, mon, ...)
        return hub.on and hub.on.ahead(b, mon) or original(b, mon, ...)
      end
    end)
    Show.__ndxEss = hub
  end

  function E.take(show, b, user, target, move, dealt)
    local found = E.next or E.find(move.id, not b:isAlly(user), dealt == 0 and target ~= user and move.category ~= 2)
    if found then return E.dress(show, b, user, target, found) end
  end
  -- A power-up on the battlefield: Animation.ahead, asked for this Pokémon next, plays it. turn() changes it.
  function E.inPlace(b, mon, row, turn)
    if not (b.animated and Animation.enabled(b) and b:position(mon)) then return false end
    local list, shows, length = E.commons(row, not b:isAlly(mon)), {}, 0
    if not list then return false end
    for i, found in ipairs(list) do
      -- (each show keeps the picture it was made with)
      if i == #list and turn then turn() end
      E.next = found
      local ok, show = pcall(Show.new, b, mon, mon, { id = 1, power = 0, category = 2 }, 0)
      E.next = nil
      if ok and show and show.ndx then
        while found.loaded < #found.sounds do E.load(found) end
        show.at, length = length, length + show.length
        shows[#shows + 1] = show
      end
    end
    -- (nothing to see: the change alone, as with animations off)
    if #shows > 0 then E.pending = { b = b, mon = mon, shows = shows, length = length, cry = row.kind ~= "z" and not list[#list].cries and shows[#shows].at or nil } end
    return true
  end
  function E.ahead(b, mon)
    local p = E.pending
    if not (p and p.b == b and p.mon == mon) then return nil end
    E.pending = nil
    Animation.pause(b, "move", p.length)
    local a = b.anim
    a.mon, a.bars, a.dolls, a.shows = mon, {}, {}, p.shows
    if p.cry then a.sounds[#a.sounds + 1] = { at = p.cry, kind = "cry", mon = mon, id = "plain" } end
    return true
  end

  function E.dress(show, b, user, target, found)
    local rest = show.record and show.record[1]
    if not rest then return end
    local attacker, defender
    for number, at in pairs(show.battlers) do
      if at.mon == user then attacker = number end
      if at.mon == target then defender = number end
    end
    if not (rest.pics[attacker] and rest.pics[defender]) then return end
    local function place(number)
      local pic = rest.pics[number]
      return { key = number, side = show.battlers[number].back and "player" or "enemy", x = pic.x + pic.xo, y = pic.y + pic.yo - pic.shadowH }
    end
    local st = E.start(found, place(attacker), place(defender),
      function() if b.audio then b.audio:cry(Forms.voice(user), "plain", 127, 0) end end,
      function(st, which, x, y, sx, sy, rot, a)
        local who = which == "user" and st.user or st.target
        local g = love.graphics
        g.setColor(1, 1, 1, a)
        g.draw(Show.picture(show, rest.pics[who.key].image, 1), x, y, rot, sx, sy, 40, 40)
        g.setColor(1, 1, 1, 1)
      end)
    local order = {}
    for number in pairs(rest.pics) do order[#order + 1] = number end
    -- (theirs behind ours; of two the further one first)
    table.sort(order, function(m, n)
      local x, y = show.battlers[m], show.battlers[n]
      if x.back ~= y.back then return not x.back end
      return x.base < y.base
    end)
    local own = {}
    function own.veiled() return E.veiled(found, own.frame or 0) end
    function own.at(ticks)
      if ticks < 0 then return E.load(found) end
      own.frame = math.floor(ticks * 2 / 3 + 1e-6)
    end
    local quad
    local function one(g, number)
      local pic, at, pose = rest.pics[number], show.battlers[number], st.pose[number]
      if pic.vanished or pose == false or pose and pose.a <= 0.01 then return end
      local x, y = pic.x + pic.xo, pic.y + pic.yo - pic.shadowH
      local dx, dy, sx, sy, rot, a = 0, 0, 1, 1, 0, 1
      if pose then dx, dy, sx, sy, rot, a = pose.dx, pose.dy, pose.sx, pose.sy, pose.rot, pose.a end
      if not at.back and type(pic.image) ~= "table" then
        local shadow = Portrait.shadow(show.cart, at.info.shadowSize)
        g.setColor(1, 1, 1, a)
        if shadow then g.draw(shadow, x + dx + at.info.shadowXOffset, 86, 0, sx, 1, 32, 8) end
      end
      local image = Show.picture(show, pic.image, 1)
      local shader = pose and E.Core.shader(E.state)
      local colour, tone
      if shader then colour, tone = E.tint(pose) end
      if colour then
        g.setShader(shader)
        shader:send("ecol", colour)
        shader:send("etone", tone)
      end
      g.setColor(1, 1, 1, a)
      g.draw(image, x + dx, y + dy, rot, sx, sy, 40, 40)
      if colour then g.setShader() end
      g.setColor(1, 1, 1, 1)
    end
    local function all(g, frame, field, held)
      g.setColor(field.fill[1], field.fill[2], field.fill[3], 1)
      g.rectangle("fill", 0, 0, 256, 192)
      g.setColor(1, 1, 1, 1)
      local bg = frame.bg3.image == "battle" and frame.bg3 or frame.bg2
      local picture = Pictures.scenery(g, show.cart, held, field)
      quad = quad or g.newQuad(0, 0, 1, 1, 1, 1)
      quad:setViewport((bg.x or 0) % picture.w, (bg.y or 0) % picture.h, 256, 192, picture.w, picture.h)
      g.draw(picture.image, quad)
      E.layer(st, 1)
      local between = false
      for _, number in ipairs(order) do
        if show.battlers[number].back and not between then
          between = true
          E.layer(st, 2)
        end
        one(g, number)
      end
      if not between then E.layer(st, 2) end
      E.layer(st, 3)
    end
    function own.draw(g, frame, field, held)
      if own.failed then return false end
      E.step(st, own.frame or 0)
      g.push("all")
      local ok, err = pcall(all, g, frame, field, held)
      g.pop()
      if not ok then
        own.failed = true
        opts.log:warn("a move's animation failed: %s", tostring(err))
      end
      return ok
    end
    show.ndx, show.found, show.st = own, found, st
    show.record = setmetatable({}, { __index = function(_, tick)
      return type(tick) == "number" and tick >= 1 and tick <= show.length and rest or nil
    end })
    show.length, show.sounds, show.hideBoxes = math.ceil(found.frames * 1.5), {}, true
    show.hit = show.length
  end
  hub.on = E
  return E, function() if hub.on == E then hub.on = nil end E.drop() end
end

function DsEss.black(opts)
  local require = opts.require
  local Scene, Stage = require("src.core.game5.battle.MoveScene"), require("src.core.game5.battle.MoveStage")
  local Motion, Camera = require("src.core.game5.battle.Motion"), require("src.core.game5.battle.Camera")
  local View = require("src.core.game5.battle.View")
  local E = player(opts)
  local hub = Scene.__ndxEss
  if not hub then
    hub = {}
    wrap(Scene, "open", function(original)
      return function(b, e)
        local scene = original(b, e)
        if scene and hub.on then hub.on.take(scene, b, e) end
        return scene
      end
    end)
    wrap(Stage, "backdrop", function(original)
      return function(self, script)
        if not script.ndx then return original(self, script) end
      end
    end)
    wrap(Stage, "particles", function(original)
      return function(self, script, camera, b)
        if not script.ndx then return original(self, script, camera, b) end
        script.ndx(camera)
        return script
      end
    end)
    wrap(Stage, "show", function(original)
      return function(self, parts, layer)
        if not parts.ndx then return original(self, parts, layer) end
        if parts.st and hub.on then hub.on.layer(parts.st, layer) end
      end
    end)
    wrap(Motion, "actor", function(original)
      return function(b, mon, ...)
        local p = original(b, mon, ...)
        local e = b.effect
        local live = e and e.scene and e.scene.ndx
        if live and live.st and b.elapsed * 60 < e.scene.length then hub.on.pose(live.st, mon, p) end
        return p
      end
    end)
    wrap(View, "draw", function(original)
      return function(self, ...)
        hub.art = self.art
        return original(self, ...)
      end
    end)
    Scene.__ndxEss = hub
  end

  -- how high the middle of its picture is over where it stands
  local function high(back, unit) return unit * (back and 55 / 28 or 42 / 21.86) end
  function E.pose(st, mon, p)
    local pose = st.pose[mon]
    if pose == nil then return end
    if pose == false or pose.a <= 0.01 then p.alpha, p.noShadow = 0, true return end
    local h = high(st.back[mon], p.unit)
    p.x = p.x + pose.dx - h * pose.sy * math.sin(pose.rot)
    p.y = p.y + pose.dy - h + h * pose.sy * math.cos(pose.rot)
    p.sx, p.sy, p.turn, p.alpha = p.sx * pose.sx, p.sy * pose.sy, (p.turn or 0) + pose.rot, p.alpha * pose.a
    local colour, tone = E.tint(pose)
    if colour then
      -- (one colour is all this game's own shader takes: a tone is about as much white or black)
      if colour[4] > 0 then p.color = { colour[1], colour[2], colour[3], colour[4] }
      else
        local v = (tone[1] + tone[2] + tone[3]) / 3
        local most = math.max(math.abs(tone[1]), math.abs(tone[2]), math.abs(tone[3]))
        if v < 0 then p.color = { 0, 0, 0, math.min(1, -v) }
        elseif most > 0 then p.color = { math.max(0, tone[1] / most), math.max(0, tone[2] / most), math.max(0, tone[3] / most), math.min(1, most * 0.7) } end
      end
    end
  end

  -- A power-up on the battlefield. turn() changes the Pokémon, before the last of its animations.
  function E.inPlace(b, mon, row, turn)
    local back = Motion.slotOf(b, mon)
    local list = back ~= nil and not b.p.noScene and E.commons(row, not back)
    if not list then return false end
    for i, found in ipairs(list) do
      if i == #list and turn then
        turn()
        if b.audio and not found.cries then b.audio:cry(mon.id) end
      end
      b:say("", { kind = "move", source = mon, target = mon, old = mon.hp, move = b:move(1), ndxFound = found })
    end
    return true
  end

  function E.hides(b, mon)
    local e = b.effect
    return e and e.ndxFound and e.source == mon and E.veiled(e.ndxFound, b.elapsed * 20) or false
  end

  function E.take(scene, b, e)
    local back = Motion.slotOf(b, e.source)
    local found = back ~= nil and (e.ndxFound or E.find(e.move.id, not back, e.charge))
    if not found then return end
    local target = e.target and Motion.slotOf(b, e.target) ~= nil and e.target or e.source
    local live = { actors = {}, hidden = {}, layers = nil, tick = 0 }
    local function place(mon, camera)
      local own = Motion.slotOf(b, mon)
      local x, y, unit
      if Motion.isMulti(b) then
        local slot = Motion.slotCamera(b, mon, camera)
        x, y, unit = slot.x, slot.y, slot.w
      else
        x, y, unit = own and camera.heroX or camera.foeX, own and camera.heroY or camera.foeY, own and camera.heroW or camera.foeW
        -- (Motion.actor stands them a little higher in the close-up)
        y = y - (own and 10 * Motion.ramp((camera.heroX - 62) / 57) or 3 * Motion.ramp((unit - 14.6) / 7.25))
      end
      return { key = mon, side = own and "player" or "enemy", x = x, y = y - high(own, unit) }, own
    end
    -- drawn: where everyone stands is known once there is a camera
    function live.ndx(camera)
      if not live.st then
        local from, mine = place(e.source, camera)
        local to, theirs = place(target, camera)
        live.st = E.start(found, from, to,
          function() if b.audio then b.audio:cry(e.source.id) end end,
          function(st, which, x, y, sx, sy, rot, a)
            local who = (which == "user" and st.user or st.target)
            local p = hub.art and Motion.actor(b, who.key, st.back[who.key], camera, false)
            if not p then return end
            local g = love.graphics
            g.push()
            g.translate(x, y)
            g.rotate(rot)
            g.scale(sx, sy)
            g.setColor(1, 1, 1, a)
            hub.art:sprite(who.key, 0, high(st.back[who.key], p.unit), p.scale, p.clock, st.back[who.key], true, nil, nil, nil, "battle")
            g.pop()
            g.setColor(1, 1, 1, 1)
          end)
        live.st.back = { [e.source] = mine or false, [target] = theirs or false }
        live.st.back[e.source] = mine or false
      end
      E.step(live.st, math.floor(live.tick / 3))
    end
    function live:pose() return Camera.action end
    scene.ndx, scene.found, scene.length, scene.cues, scene.final = live, found, found.frames * 3, {}, Camera.action
    function scene:at(time)
      local tick = math.floor(time * 60 + 1e-6)
      if tick < 0 or tick >= self.length then return end
      live.tick = tick
      return live
    end
    function scene:sounds() end
    function scene:load() E.load(found) end
  end
  hub.on = E
  return E, function() if hub.on == E then hub.on, hub.art = nil, nil end E.drop() end
end

return DsEss
