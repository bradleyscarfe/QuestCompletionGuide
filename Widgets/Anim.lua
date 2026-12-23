-- A copy of Quartermaster's Anim/Anim.lua, made by tools/sync_widgets.py: change it there.
--[[
Anim: every animation in Quartermaster (CORE-04). Windows fade in and out, slide into place, sections open and close, cards
collapse. Every animation eases out. One small driver frame runs them, and only while one is playing.

	QM.Anim.Fade(frame, 1, 0.15)                        -- from the frame's alpha now to 1
	QM.Anim.Fade(frame, 0, 0.15, function() ... end)    -- onDone runs when it ends (not when it is stopped)
	QM.Anim.Move(frame, x, y, 0.2)        -- slides the frame's one anchor point's offsets from where they are now
	QM.Anim.Tween(frame, "paint", 0.12, onStep)          -- onStep(frame, t) with t from 0 to 1 (colour fades)
	QM.Anim.Tween(frame, "appear", 0.15, onStep, 0.2)    -- the same, starting after 0.2 s (t stays 0 until then)
	QM.Anim.Tween(frame, "dock", 0.2, onStep, nil, onDone)  -- onDone runs when it ends (not when it is stopped)
	QM.Anim.Stop(frame, "fade")                         -- "fade", "move" or a Tween's kind

Starting an animation of a kind stops the one of that kind already running on the frame.
]]

local QM = select(2, ...).UI
local pairs, next, min, max = pairs, next, math.min, math.max
local Anim = {}
QM.Anim = Anim

Anim.FADE = 0.15 -- seconds: windows, tabs and cards fading
Anim.MOVE = 0.2 -- seconds: windows sliding, sections opening

local playing = {} -- frame -> { fade = anim, move = anim }
local finished = {} -- the ended animations of this frame, whose onDone runs after the loop (it may start others)
local driver = CreateFrame("Frame")
driver:Hide()

local function EaseOut(t)
	return 1 - (1 - t) * (1 - t)
end

local function Apply(frame, kind, anim, value)
	if anim.tween then
		anim.onStep(frame, value)
	elseif kind == "fade" then
		frame:SetAlpha(value)
	else
		local point, relative, relativePoint = frame:GetPoint(1)
		frame:SetPoint(point, relative, relativePoint, value, anim.fromY + (anim.toY - anim.fromY) * anim.t)
	end
end

local running = {} -- this frame's animations, listed before any runs: a step may start or stop others
driver:SetScript("OnUpdate", function(_, elapsed)
	local count = 0
	for frame, kinds in pairs(playing) do
		for kind, anim in pairs(kinds) do
			count = count + 3
			running[count - 2], running[count - 1], running[count] = frame, kind, anim
		end
	end
	for i = 1, count, 3 do
		local frame, kind, anim = running[i], running[i + 1], running[i + 2]
		running[i], running[i + 1], running[i + 2] = nil, nil, nil
		local kinds = playing[frame]
		-- skipped when an earlier step stopped it or started another of its kind
		if kinds and kinds[kind] == anim then
			anim.elapsed = anim.elapsed + elapsed
			-- elapsed starts below 0 for an animation with a delay: it holds at its start until then
			local t = max(0, min(anim.elapsed / anim.duration, 1))
			anim.t = EaseOut(t)
			Apply(frame, kind, anim, anim.from + (anim.to - anim.from) * anim.t)
			if t >= 1 and kinds[kind] == anim then
				kinds[kind] = nil
				if anim.onDone then
					finished[#finished + 1] = anim
					anim.frame = frame
				end
			end
		end
	end
	for frame, kinds in pairs(playing) do
		if not next(kinds) then
			playing[frame] = nil -- clearing a key while traversing is allowed in Lua
		end
	end
	for i = 1, #finished do
		finished[i].onDone(finished[i].frame)
		finished[i] = nil
	end
	if not next(playing) then
		driver:Hide()
	end
end)

local function Start(frame, kind, anim, delay)
	playing[frame] = playing[frame] or {}
	playing[frame][kind] = anim
	anim.elapsed, anim.t = -(delay or 0), 0
	driver:Show()
end

function Anim.Stop(frame, kind)
	if playing[frame] then
		playing[frame][kind] = nil
	end
end

function Anim.Fade(frame, to, duration, onDone)
	Start(frame, "fade", { from = frame:GetAlpha(), to = to, duration = duration or Anim.FADE, onDone = onDone })
end

-- A frame with no anchor yet, or one anchored elsewhere, is put straight in place: there is nothing to slide from.
function Anim.Move(frame, x, y, duration)
	local _, _, _, fromX, fromY = frame:GetPoint(1)
	if not fromX then
		return
	end
	Start(frame, "move", { from = fromX, to = x, fromY = fromY, toY = y, duration = duration or Anim.MOVE })
end

-- Any other change over time: onStep(frame, t) runs every frame with t easing from 0 to 1. With a delay (seconds)
-- it waits that long first, with t at 0 (so one animation can follow another, such as a fade after a slide).
function Anim.Tween(frame, kind, duration, onStep, delay, onDone)
	Start(frame, kind, { from = 0, to = 1, duration = duration, onStep = onStep, tween = true, onDone = onDone }, delay)
end
