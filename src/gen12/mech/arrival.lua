-- When an entry ability acts: once the Pokemon it will face is there.
--
-- A Pokemon that comes in while the other side is about to change too (both went down, or the
-- player takes the offer to switch as a trainer sends out the next one) keeps its entry ability
-- back: A:vol(b).entryHeld. With both out, both act, the faster first (Core:entryOrder). What
-- concerns only its own side (hazards, a held item, its form, a Healing Wish) does not wait.
--
-- The adapter says when the one it faces is on its way out: A:foeComing(b, ev), ev the
-- "switchedIn" event. Where no Pokemon follows after all (the offer turned down), the adapter
-- calls core.settleEntries itself, and the next turn's start does so at the latest.

return function(core)
  local function first(name, fn)
    core.hooks[name] = core.hooks[name] or {}
    table.insert(core.hooks[name], 1, fn)
  end

  -- the Pokemon that wait act now, the faster first. Not while the one it faces is down with
  -- another to follow (force: all the same). Returns whether any did
  function core.settleEntries(A, force)
    local ready = {}
    for _, b in ipairs(core:entryOrder(A)) do
      if A:vol(b).entryHeld then
        local o = A:foe(b)
        if A:hp(b) > 0 and not force and o and A:hp(o) <= 0 and A:replacement(o) then return false end
        ready[#ready + 1] = b
      end
    end
    for _, b in ipairs(ready) do A:vol(b).entryHeld = nil end
    for _, b in ipairs(ready) do
      if A:hp(b) > 0 then
        core.abilityEntered(A, b)
        core.entryActs(A, b)
      end
    end
    return #ready > 0
  end

  first("switchedIn", function(A, ev)
    local b = ev.battler
    if not b or A:hp(b) <= 0 then return end
    local o = A:foe(b)
    A:vol(b).entryHeld = (A:foeComing(b, ev) or (o and A:hp(o) > 0 and A:vol(o).entryHeld)) and true or nil
  end)
  core:on("switchedIn", function(A, ev)
    if ev.battler and not A:foeComing(ev.battler, ev) then core.settleEntries(A) end
  end)
  first("turnStarted", function(A) core.settleEntries(A, true) end)
end
