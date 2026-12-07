--------------------------------------------------------------------------------
-- /downrank: a box holding the export, selected and ready to copy.
--------------------------------------------------------------------------------
local _, ns = ...

ns.SITE = "downrank.parses-web.workers.dev"
local SITE = ns.SITE

local frame

local function Build()
	frame = CreateFrame("Frame", "DownrankFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(520, 260)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	tinsert(UISpecialFrames, "DownrankFrame") -- Escape closes it

	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	frame.title:SetPoint("TOP", 0, -5)
	frame.title:SetText("Downrank")

	frame.help = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	frame.help:SetPoint("TOPLEFT", 14, -32)
	frame.help:SetPoint("TOPRIGHT", -14, -32)
	frame.help:SetJustifyH("LEFT")

	local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 14, -72)
	scroll:SetPoint("BOTTOMRIGHT", -32, 14)

	local box = CreateFrame("EditBox", nil, scroll)
	box:SetMultiLine(true)
	box:SetAutoFocus(true)
	box:SetFontObject(ChatFontNormal)
	box:SetWidth(460)
	box:SetScript("OnEscapePressed", function() frame:Hide() end)
	-- Read only: any edit puts the export back.
	box:SetScript("OnTextChanged", function(self, user)
		if user then
			self:SetText(frame.text or "")
			self:HighlightText()
		end
	end)
	box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
	scroll:SetScrollChild(box)
	frame.box = box
end

local function Show(text, count)
	if not frame then Build() end
	frame.text = text
	frame.help:SetText(("%d healing ranks. Press Ctrl+C, then paste at |cffe8c472%s|r"):format(count, SITE))
	frame.box:SetText(text)
	frame:Show()
	frame.box:SetFocus()
	frame.box:HighlightText()
end

-- Tooltips of ranks the client hasn't loaded yet read as blank, so load them first.
local function Open()
	local _, class = UnitClass("player")
	local ids = ns.Spells[class] and ns.KnownSpells(class) or {}
	local pending, done = 0, false
	local function Finish()
		if done then return end
		done = true
		local text, countOrReason = ns.BuildExport()
		if text then
			Show(text, countOrReason)
		else
			print("|cffe8c472Downrank:|r " .. countOrReason)
		end
	end
	for _, id in ipairs(ids) do
		local spell = Spell:CreateFromSpellID(id)
		if not spell:IsSpellDataCached() then
			pending = pending + 1
			spell:ContinueOnSpellLoad(function()
				pending = pending - 1
				if pending == 0 then Finish() end
			end)
		end
	end
	if pending == 0 then Finish() else C_Timer.After(2, Finish) end
end

SLASH_DOWNRANK1 = "/downrank"
SlashCmdList.DOWNRANK = Open
