-- Mealtime: while you drink, the player cast bar shows it as a channel: the time left on the drink,
-- and your mana under it. With no drink but food, the food (green) and your health. Both at once:
-- the one with the shortest time left in front, the other behind it, each draining on its own.
--
-- Taint-safe: Blizzard's cast bar is not written to. Our bar is laid over it (same place, same look)
-- and only shows while Blizzard's bar is idle, so a real cast always wins. No controller input.

local ADDON = ...

-- buff names that mean drinking (English client)
local function IsDrink(name)
	if type(name) ~= "string" then return false end
	return name:find("Drink") ~= nil or name == "Refreshment"
end
-- eating (shown only when there's no drink)
local function IsFood(name)
	return type(name) == "string" and name:find("Food") ~= nil
end

local function Secret(v) return issecretvalue and issecretvalue(v) end

--------------------------------------------------------------------------------
-- The bar, over Blizzard's player cast bar
--------------------------------------------------------------------------------

local function Atlas(tex, atlas, fallback)
	if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
		tex:SetAtlas(atlas)
		return true
	end
	if fallback then tex:SetTexture(fallback) end
end

local bar = CreateFrame("StatusBar", "MealtimeFrame", UIParent)
bar:SetSize(208, 11)
bar:SetPoint("CENTER", UIParent, "BOTTOM", 0, 230)
bar:SetMinMaxValues(0, 1)
bar:SetFrameStrata("HIGH")
bar:EnableMouse(false)
bar:Hide()

local fill = bar:CreateTexture(nil, "ARTWORK")
if not Atlas(fill, "ui-castingbar-filling-channel") then
	Atlas(fill, "ui-castingbar-filling-standard", "Interface\\TargetingFrame\\UI-StatusBar")
end
bar:SetStatusBarTexture(fill)
-- blue, for mana: the fill made grey, then coloured
fill:SetDesaturated(true)
fill:SetVertexColor(0.25, 0.55, 1)

-- the food's own fill, behind the drink's (drinking and eating at once: both drain on their own)
local foodFill = bar:CreateTexture(nil, "ARTWORK", nil, -1)
foodFill:SetPoint("TOPLEFT")
foodFill:SetPoint("BOTTOMLEFT")
-- the picture is cut, not squeezed, as the food runs down (like the drink's bar)
local foodCoords = { 0, 1, 0, 1 }
do
	local a = fill:GetAtlas()
	local info = a and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a)
	if info and info.file then
		foodFill:SetTexture(info.file)
		foodCoords = { info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord }
	elseif a then
		foodFill:SetAtlas(a)
		foodCoords = nil
	else
		foodFill:SetTexture(fill:GetTexture())
	end
end
foodFill:SetDesaturated(true)
foodFill:SetVertexColor(0.2, 0.8, 0.25)
foodFill:Hide()

-- where the drink and food bars overlap: teal, over the drink's fill
local bothFill = bar:CreateTexture(nil, "ARTWORK", nil, 1)
bothFill:SetPoint("TOPLEFT")
bothFill:SetPoint("BOTTOMLEFT")
if foodCoords then bothFill:SetTexture(foodFill:GetTexture()) else
	local a = fill:GetAtlas()
	if a then bothFill:SetAtlas(a) else bothFill:SetTexture(fill:GetTexture()) end
end
bothFill:SetDesaturated(true)
bothFill:SetVertexColor(0.1, 0.75, 0.7)
bothFill:Hide()

local function Cut(tex, frac)
	tex:SetWidth(math.max(0.01, bar:GetWidth() * frac))
	if foodCoords then
		local l, r, t, b = foodCoords[1], foodCoords[2], foodCoords[3], foodCoords[4]
		tex:SetTexCoord(l, l + (r - l) * math.max(0.001, frac), t, b)
	end
end

bar.bg = bar:CreateTexture(nil, "BACKGROUND")
bar.bg:SetAllPoints()
if not Atlas(bar.bg, "ui-castingbar-background") then bar.bg:SetColorTexture(0, 0, 0, 0.6) end

bar.border = bar:CreateTexture(nil, "OVERLAY")
if Atlas(bar.border, "ui-castingbar-frame") then
	bar.border:SetPoint("TOPLEFT", -2, 2)
	bar.border:SetPoint("BOTTOMRIGHT", 2, -2)
end

bar.spark = bar:CreateTexture(nil, "OVERLAY", nil, 2)
Atlas(bar.spark, "ui-castingbar-pip")
bar.spark:SetSize(6, 16)
bar.foodSpark = bar:CreateTexture(nil, "OVERLAY", nil, 1)
Atlas(bar.foodSpark, "ui-castingbar-pip")
bar.foodSpark:SetSize(6, 16)
bar.foodSpark:Hide()

bar.name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.name:SetPoint("TOP", bar, "BOTTOM", 0, -2)

bar.time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
bar.time:Hide()   -- (no timer)
bar.time:SetPoint("LEFT", bar, "RIGHT", 4, 0)

bar.mana = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
bar.mana:SetPoint("TOP", bar.name, "BOTTOM", 0, -1)

-- Blizzard's own look, read from its cast bar (read only): the text's font and place, the box behind
-- the text, the border, the background and the spark
bar.textBorder = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
bar.textBorder:Hide()

-- Each piece is put exactly where Blizzard's piece is on screen, measured from the cast bar's
-- corner (so anchor chains and Edit Mode don't matter). Retried until Blizzard's bar has a layout.
local function Offsets(region, cast)
	local l, b, w, h = region:GetRect()
	local cl, cb = cast:GetRect()
	if not (l and cl and w and (w > 0 or (h and h > 0))) then return end
	return l - cl, b - cb, w, h
end

local function CopyTexture(from, to, cast)
	if not (from and to) then return true end
	local x, y, w, h = Offsets(from, cast)
	if not x then return false end
	local atlas = from.GetAtlas and from:GetAtlas()
	if atlas then
		to:SetAtlas(atlas)
	elseif from.GetTexture and from:GetTexture() then
		to:SetTexture(from:GetTexture())
		if from.GetTexCoord then to:SetTexCoord(from:GetTexCoord()) end
	else
		to:Hide()
		return true
	end
	to:SetVertexColor(from:GetVertexColor())
	if from.GetBlendMode then to:SetBlendMode(from:GetBlendMode()) end
	to:ClearAllPoints()
	to:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, y)
	to:SetSize(w, h)
	to:Show()
	return true
end

-- Every art piece Blizzard's bar shows (the stone frame, its background, the text box ...) gets a twin
-- on our bar: same picture, same layer, same place. The fill, the spark, the flashes and glows,
-- the shield and the icon are left out. Done again at each real cast, while Blizzard's art is up.
local SKIP = { Spark = true, Flash = true, StandardGlow = true, CraftGlow = true, InterruptGlow = true,
	Shine = true, BorderShield = true, Icon = true, ChannelShadow = true, Text = true }
local twins = {}

local copied
local function CopyLook(cast)
	if not cast then return end
	local ok, done = pcall(function()
		if not cast:GetRect() then return false end
		-- only Blizzard's three named art pieces (other addons can add their own textures to the bar)
		local made = {}
		local PIECES = { "Background", "Border", "TextBorder" }
		for _, key in ipairs(PIECES) do
			local r = cast[key]
			if type(r) == "table" and r.IsObjectType and r:IsObjectType("Texture") then
				local x, y, w, h = Offsets(r, cast)
				local atlas = r:GetAtlas()
				local file = not atlas and r:GetTexture()
				if x and w > 0 and h > 0 and (atlas or file) then
					local i = #made + 1
					local t = twins[i] or bar:CreateTexture()
					twins[i] = t
					local layer, sub = r:GetDrawLayer()
					if layer == "ARTWORK" or layer == "OVERLAY" then
						if key == "Background" then layer, sub = "BACKGROUND", 0 end
					end
					t:SetDrawLayer(layer, sub)
					if atlas then t:SetAtlas(atlas) else t:SetTexture(file) t:SetTexCoord(r:GetTexCoord()) end
					t:SetVertexColor(1, 1, 1)
					t:SetBlendMode("BLEND")
					t:SetAlpha(1)
					t:ClearAllPoints()
					t:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, y)
					t:SetSize(w, h)
					t:Show()
					made[i] = t
					if key == "TextBorder" then bar.textBox = t end
				end
			end
		end
		if #made == 0 then return false end
		for i = #made + 1, #twins do twins[i]:Hide() end
		bar.bg:Hide()
		bar.border:Hide()
		bar.textBorder:Hide()
		local t = cast.Text
		if t then
			local font, size, flags = t:GetFont()
			if font then bar.name:SetFont(font, size, flags) end
			bar.name:SetTextColor(t:GetTextColor())
			bar.name:SetShadowColor(t:GetShadowColor())
			bar.name:SetShadowOffset(t:GetShadowOffset())
			bar.name:SetJustifyH("CENTER")
			-- across: the text box's middle; up and down: where Blizzard's own text line is
			local x, y, w, h = Offsets(cast.TextBorder or t, cast)
			local tx, ty, tw, th = Offsets(t, cast)
			local midY = (ty and th and th > 0) and (ty + th / 2) or (y and y + h / 2)
			if x and midY then
				bar.name:ClearAllPoints()
				bar.name:SetPoint("CENTER", bar, "BOTTOMLEFT", x + w / 2, midY)
				bar.name:SetWidth(w - 8)
			end
		end
		bar.mana:ClearAllPoints()
		bar.mana:SetPoint("TOP", bar.textBox or bar.name, "BOTTOM", 0, -1)
		return true
	end)
	if ok and done then copied = true end
end

-- same place and size as Blizzard's cast bar (read only)
local function Place()
	local cast = _G.PlayerCastingBarFrame or _G.CastingBarFrame
	bar:ClearAllPoints()
	if cast and cast:GetWidth() > 0 then
		-- (Edit Mode can scale the cast bar: same scale, same size, same centre)
		local scale = cast:GetEffectiveScale() / UIParent:GetEffectiveScale()
		bar:SetScale(scale > 0 and scale or 1)
		bar:SetSize(cast:GetSize())
		bar:SetPoint("CENTER", cast, "CENTER", 0, 0)
		if not copied then CopyLook(cast) end
	else
		bar:SetSize(208, 11)
		bar:SetPoint("CENTER", UIParent, "BOTTOM", 0, 230)
	end
end

local function Casting()
	local cast = _G.PlayerCastingBarFrame or _G.CastingBarFrame
	return cast and cast:IsVisible() and cast:GetAlpha() > 0.05
end

--------------------------------------------------------------------------------
-- The drink buff
--------------------------------------------------------------------------------

local drink      -- { name, duration, expires, food } in front: the one with the shortest time left
local food2      -- the other one, while drinking and eating at once

-- the drink and the food (with no drink, the food alone)
local function FindDrink()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
	local food, d
	for i = 1, 40 do
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or not a then break end
		local name = a.name
		if not Secret(name) and (IsDrink(name) or IsFood(name)) then
			local duration, expires = a.duration, a.expirationTime
			if Secret(duration) or Secret(expires) then duration, expires = nil, nil end
			local e = { name = name, duration = duration, expires = expires, food = not IsDrink(name) }
			if not e.food then d = d or e else food = food or e end
		end
	end
	if d then return d, food end
	return food
end

local function ManaText(food)
	local cur, max
	if food then cur, max = UnitHealth("player"), UnitHealthMax("player")
	else cur, max = UnitPower("player", 0), UnitPowerMax("player", 0) end
	if Secret(cur) or Secret(max) or not max or max == 0 then return nil end
	return cur, max
end

local function Left(e)
	if e and e.duration and e.duration > 0 and e.expires then
		return math.max(0, e.expires - GetTime()) / e.duration
	end
end

local function Pct(cur, max) return math.floor(cur / max * 100) end

local function Update()
	if not drink then return end
	if Casting() then   -- (a real cast: Blizzard's bar shows; its art is measured again, once per cast)
		if not bar.seenCast then
			bar.seenCast = true
			C_Timer.After(0.2, function() if Casting() then CopyLook(_G.PlayerCastingBarFrame or _G.CastingBarFrame) end end)
		end
		bar:SetAlpha(0)
		return
	end
	bar.seenCast = nil
	bar:SetAlpha(1)
	local left
	if drink.duration and drink.duration > 0 and drink.expires then
		left = math.max(0, drink.expires - GetTime())
		bar:SetValue(left / drink.duration)
		bar.spark:ClearAllPoints()
		bar.spark:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * left / drink.duration, 0)
	else
		bar:SetValue(1)
		bar.time:SetText("")
	end
	-- blue for drink (mana), green for food (health)
	if drink.food then fill:SetVertexColor(0.2, 0.8, 0.25) else fill:SetVertexColor(0.25, 0.55, 1) end
	local f = Left(food2)
	if f then
		-- (the one behind: green for food, blue for drink)
		if food2.food then foodFill:SetVertexColor(0.2, 0.8, 0.25) else foodFill:SetVertexColor(0.25, 0.55, 1) end
		foodFill:SetWidth(math.max(0.01, bar:GetWidth() * f))
		if foodCoords then
			local l, r, t, b = foodCoords[1], foodCoords[2], foodCoords[3], foodCoords[4]
			foodFill:SetTexCoord(l, l + (r - l) * math.max(0.001, f), t, b)
		end
		foodFill:Show()
		bar.foodSpark:ClearAllPoints()
		bar.foodSpark:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * f, 0)
		-- (with the teal overlap both edges show, so the food spark is always on top)
		local d = Left(drink) or 1
		bar.foodSpark:Show()
		Cut(bothFill, math.min(d, f))
		bothFill:Show()
	else
		foodFill:Hide()
		bar.foodSpark:Hide()
		bothFill:Hide()
	end
	if food2 then   -- both: mana and health
		local m, mm = ManaText(false)
		local h, hm = ManaText(true)
		local mt = m and (m >= mm and "|cff40ff40Full mana|r" or ("|cff80b0ffMana %d%%|r"):format(Pct(m, mm))) or ""
		local ht = h and (h >= hm and "|cff40ff40Full health|r" or ("|cff60e060Health %d%%|r"):format(Pct(h, hm))) or ""
		bar.mana:SetText(drink.food and (ht .. "   " .. mt) or (mt .. "   " .. ht))
		return
	end
	local cur, max = ManaText(drink.food)
	if cur then
		if cur >= max then
			bar.mana:SetText(drink.food and "|cff40ff40Full health|r" or "|cff40ff40Full mana|r")
		elseif drink.food then
			bar.mana:SetFormattedText("|cff60e060Health %d%%|r", math.floor(cur / max * 100))
		else
			bar.mana:SetFormattedText("|cff80b0ffMana %d%%|r", math.floor(cur / max * 100))
		end
	else
		bar.mana:SetText("")
	end
end

-- both at once: the one with the shortest time left goes in front (and first in the text)
local function TimeLeft(e)
	if e and e.expires then return e.expires - GetTime() end
	return math.huge
end
local function Order()
	if food2 and TimeLeft(food2) < TimeLeft(drink) then drink, food2 = food2, drink end
end
local function BothName()
	return drink.food and "Food & Drink" or "Drink & Food"
end

local function Scan()
	drink, food2 = FindDrink()
	Order()
	if drink then
		bar.name:SetText(food2 and BothName() or drink.name)
		Place()
		bar:Show()
		Update()
	else
		bar:Hide()
	end
end

local wait = 0
bar:SetScript("OnUpdate", function(_, elapsed)
	wait = wait - elapsed
	if wait > 0 then return end
	wait = 0.05
	Update()
end)

--------------------------------------------------------------------------------
-- Events and the slash command
--------------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterUnitEvent("UNIT_AURA", "player")
f:SetScript("OnEvent", function(_, event, arg)
	if event ~= "ADDON_LOADED" then Scan() end
end)

SLASH_MEALTIME1 = "/mealtime"
SlashCmdList.MEALTIME = function(msg)   -- a 10 second test drink; /mealtime info: what the bar follows
	if msg == "info" then
		local cast = _G.PlayerCastingBarFrame or _G.CastingBarFrame
		if not cast then print("Mealtime: no player cast bar found") return end
		local w, h = cast:GetSize()
		print(("Mealtime: %s  size %.0fx%.0f  scale %.2f  shown %s"):format(cast:GetName() or "?", w, h,
			cast:GetEffectiveScale() / UIParent:GetEffectiveScale(), tostring(cast:IsShown())))
		local l, b = cast:GetLeft(), cast:GetBottom()
		print(("Mealtime: cast bar at %s,%s   drink bar at %s,%s"):format(tostring(l and math.floor(l)), tostring(b and math.floor(b)),
			tostring(bar:GetLeft() and math.floor(bar:GetLeft())), tostring(bar:GetBottom() and math.floor(bar:GetBottom()))))
		return
	end
	drink = { name = "Drink (test)", duration = 10, expires = GetTime() + 10 }
	food2 = nil
	if msg == "both" then   -- /mealtime both: drinking and eating
		food2 = { name = "Food (test)", duration = 14, expires = GetTime() + 14, food = true }
		Order()
	end
	bar.name:SetText(food2 and BothName() or drink.name)
	Place()
	bar:Show()
	Update()
	C_Timer.After(10, Scan)
end
