--------------------------------------------------------------------------------
-- Builds the export string the Downrank website reads: "DR1:" then base64 of
-- UTF-8 text, one record per line, fields separated by tabs.
--
--   v  addon version     b  game build      c  class      l  level
--   h  +healing          cr spell crit %    hs spell haste %
--   s  spell id, mana cost, cast time in ms, tooltip text (one line per known rank)
--
-- The website parses the tooltips; this file only reads what the game says.
-- Keep in step with src/exportString.ts in peavers-code/downrank.
--------------------------------------------------------------------------------
local addonName, ns = ...

ns.PREFIX = "DR1:"

-- Spell crit is per school: Priests and Paladins heal with Holy, Druids and Shamans with Nature.
local CRIT_SCHOOL = { PRIEST = 2, PALADIN = 2, DRUID = 4, SHAMAN = 4 }

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function ns.Base64(data)
	local out = {}
	for i = 1, #data, 3 do
		local a, b, c = data:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local c1 = math.floor(n / 262144) % 64
		local c2 = math.floor(n / 4096) % 64
		local c3 = math.floor(n / 64) % 64
		local c4 = n % 64
		out[#out + 1] = B64:sub(c1 + 1, c1 + 1)
			.. B64:sub(c2 + 1, c2 + 1)
			.. (b and B64:sub(c3 + 1, c3 + 1) or "=")
			.. (c and B64:sub(c4 + 1, c4 + 1) or "=")
	end
	return table.concat(out)
end

-- A value the client hides from addons (in combat, in some instances) reads as nothing.
local function Readable(v)
	if v == nil then return nil end
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end

local function Known(id)
	if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
	if IsSpellKnown then return IsSpellKnown(id) end
	return false
end

local function ManaCost(id)
	local costs = C_Spell.GetSpellPowerCost(id)
	if type(costs) ~= "table" then return nil end
	for _, c in ipairs(costs) do
		if c.type == Enum.PowerType.Mana then return Readable(c.cost) end
	end
	return nil
end

local function CastTime(id)
	local info = C_Spell.GetSpellInfo(id)
	return info and Readable(info.castTime) or nil
end

-- Tooltip text on one line: colour codes and escapes out, tabs and line breaks to spaces.
function ns.CleanText(text)
	if not Readable(text) then return "" end
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " "):gsub("|", "")
	return (text:gsub("[\t\r\n]+", " "))
end

local function Number(v, places)
	v = Readable(v)
	if type(v) ~= "number" then return "" end
	if places then return ("%." .. places .. "f"):format(v) end
	return tostring(math.floor(v + 0.5))
end

--- The ranks the character knows, out of every rank the site compares for their class.
function ns.KnownSpells(class)
	local known = {}
	for _, id in ipairs(ns.Spells[class] or {}) do
		if Known(id) then known[#known + 1] = id end
	end
	return known
end

--- The export, or nil and a reason it can't be made.
function ns.BuildExport()
	local _, class = UnitClass("player")
	if not ns.Spells[class] then
		return nil, "Downrank works out heals for Priests, Druids, Shamans and Paladins."
	end
	local healing = Readable(GetSpellBonusHealing())
	if healing == nil then
		return nil, "The game is hiding your stats right now. Try again out of combat."
	end

	local version, build = GetBuildInfo()
	local lines = {
		"v\t" .. (C_AddOns and C_AddOns.GetAddOnMetadata(addonName, "Version") or ""),
		"b\t" .. tostring(version) .. "." .. tostring(build),
		"c\t" .. class,
		"l\t" .. Number(UnitLevel("player")),
		"h\t" .. Number(healing),
		"cr\t" .. Number(GetSpellCritChance(CRIT_SCHOOL[class]), 2),
		"hs\t" .. Number(UnitSpellHaste("player"), 2),
	}
	local known = ns.KnownSpells(class)
	for _, id in ipairs(known) do
		lines[#lines + 1] = ("s\t%d\t%s\t%s\t%s"):format(
			id,
			Number(ManaCost(id)),
			Number(CastTime(id)),
			ns.CleanText(C_Spell.GetSpellDescription(id))
		)
	end
	return ns.PREFIX .. ns.Base64(table.concat(lines, "\n")), #known
end
