--------------------------------------------------------------------------------
-- The export, built against a stand-in client.
--
--   Run: lua tests/test_addon.lua [out]   (from the addon root)
--
-- With [out], also writes the export to that file, so the website's parser
-- can be checked against exactly what the addon makes.
---@diagnostic disable: undefined-global, lowercase-global, missing-fields
--------------------------------------------------------------------------------

local SECRET = setmetatable({}, { __tostring = function() error("read a secret") end })
local world = {
	class = "PRIEST", level = 60, healing = 512, crit = 7.456, haste = 0,
	known = { [2050] = true, [2053] = true, [2060] = true, [139] = true },
	descriptions = {
		[2050] = "Heal your target for |cffffffff46|r to |cffffffff56|r.",
		[2053] = "Heal your target for 135 to 158.",
		[2060] = "A slow casting spell that heals a single target for 1,180\nto 1,320.",
		[139] = "Heals the target of 45 damage over 15 sec.",
	},
	costs = { [2050] = 30, [2053] = 75, [2060] = 370, [139] = 30 },
	casts = { [2050] = 1500, [2053] = 2500, [2060] = 2500, [139] = 0 },
}

Enum = { PowerType = { Mana = 0 } }
issecretvalue = function(v) return v == SECRET end
UnitClass = function() return "Priest", world.class end
UnitLevel = function() return world.level end
GetSpellBonusHealing = function() return world.healing end
GetSpellCritChance = function(school) world.critSchool = school; return world.crit end
UnitSpellHaste = function() return world.haste end
GetBuildInfo = function() return "1.60.1", "71309" end
C_AddOns = { GetAddOnMetadata = function() return "0.1.0" end }
C_SpellBook = { IsSpellKnown = function(id) return world.known[id] == true end }
C_Spell = {
	GetSpellPowerCost = function(id) return { { type = 0, cost = world.costs[id] } } end,
	GetSpellInfo = function(id) return { castTime = world.casts[id] } end,
	GetSpellDescription = function(id) return world.descriptions[id] end,
}

local ns = {}
for _, f in ipairs({ "src/Spells.lua", "src/Export.lua" }) do assert(loadfile(f))("Downrank", ns) end

local failures = 0
local function check(label, got, want)
	if got ~= want then
		failures = failures + 1
		io.write(("FAIL %s: got %s, want %s\n"):format(label, tostring(got), tostring(want)))
	end
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function decode(s)
	s = s:gsub("[^%w%+/=]", "")
	local out = {}
	for i = 1, #s, 4 do
		local n, pad = 0, 0
		for j = 0, 3 do
			local ch = s:sub(i + j, i + j)
			local v = ch == "=" and 0 or (B64:find(ch, 1, true) - 1)
			if ch == "=" then pad = pad + 1 end
			n = n * 64 + v
		end
		local bytes = string.char(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
		out[#out + 1] = bytes:sub(1, 3 - pad)
	end
	return table.concat(out)
end

-- Base64 at every padding length.
for _, s in ipairs({ "", "a", "ab", "abc", "abcd", "héllo\twörld\n" }) do
	check("base64 round trip " .. s, decode(ns.Base64(s)), s)
end
check("base64 known value", ns.Base64("Man"), "TWFu")

-- The export.
local text, count = ns.BuildExport()
check("prefix", text:sub(1, 4), "DR1:")
check("count", count, 4)
check("holy crit for priests", world.critSchool, 2)
local body = decode(text:sub(5))
local lines = {}
for line in (body .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
check("version", lines[1], "v\t0.1.0")
check("build", lines[2], "b\t1.60.1.71309")
check("class", lines[3], "c\tPRIEST")
check("level", lines[4], "l\t60")
check("healing", lines[5], "h\t512")
check("crit", lines[6], "cr\t7.46")
check("haste", lines[7], "hs\t0.00")
check("colour codes stripped", lines[8], "s\t2050\t30\t1500\tHeal your target for 46 to 56.")
check("line breaks flattened", lines[10], "s\t2060\t370\t2500\tA slow casting spell that heals a single target for 1,180 to 1,320.")
check("hot", lines[11], "s\t139\t30\t0\tHeals the target of 45 damage over 15 sec.")
check("nothing else", lines[12], nil)
if arg[1] then
	local f = assert(io.open(arg[1], "w"))
	f:write(text)
	f:close()
end

-- Unknown ranks are left out; other classes get a reason, not an export.
world.known = {}
check("no ranks", select(2, ns.BuildExport()), 0)
world.class = "MAGE"
local none, reason = ns.BuildExport()
check("mage gets nothing", none, nil)
check("mage told why", reason ~= nil, true)

-- Hidden stats: a reason, never an error.
world.class, world.healing = "DRUID", SECRET
none, reason = ns.BuildExport()
check("hidden +healing", none, nil)
check("hidden told why", reason:find("combat") ~= nil, true)
world.healing = 300
world.crit = SECRET
world.known = { [5185] = true }
world.costs[5185], world.casts[5185] = SECRET, 1500
world.descriptions[5185] = SECRET
text = ns.BuildExport()
body = decode(text:sub(5))
check("nature crit for druids", world.critSchool, 4)
check("hidden crit is blank", body:match("cr\t([^\n]*)"), "")
check("hidden values are blank", body:match("s\t5185[^\n]*"), "s\t5185\t\t1500\t")

-- Every generated rank is a number, once.
local seen = {}
for class, ids in pairs(ns.Spells) do
	for _, id in ipairs(ids) do
		check(class .. " id is a number", type(id), "number")
		check(class .. " id once " .. id, seen[id], nil)
		seen[id] = true
	end
end

if failures > 0 then
	io.write(failures .. " failed\n")
	os.exit(1)
end
io.write("all passed\n")
