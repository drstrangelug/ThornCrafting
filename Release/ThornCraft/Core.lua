-- Core.lua
local ADDON_NAME, ns = ... -- Changed 'addon' to 'ns' to match your code

-- ==========================================
-- Slash Commands
-- ==========================================
SLASH_THORNCRAFT1 = "/tc"
SLASH_THORNCRAFT2 = "/thorncraft" -- Fallback alias

SlashCmdList["THORNCRAFT"] = function(msg)
    -- WoW sometimes passes nil or a string with trailing spaces.
    -- strtrim() removes spaces, string.lower() makes it all lowercase.
    local command = msg and strtrim(string.lower(msg)) or ""
    
    if command == "debug" then
        ThornCraftOptions.showDebug = not ThornCraftOptions.showDebug
        print("|cFF00FFFF[ThornCraft]|r Debug mode is now " .. (ThornCraftOptions.showDebug and "ON" or "OFF"))
    -- Add this to your SlashCmdList block!
    elseif command == "mine" then
        print("|cFF00FFFF[ThornCraft]|r Mining Profession IDs from game database...")

        if not C_TradeSkillUI then
            print("|cFF00FFFF[ThornCraft]|r Profession data mining is unavailable on this WoW client.")
            return
        end

        -- We need a global table to save this so it writes to your SavedVariables file on logout!
        ThornCraft_DataDump = {} 
        
        local allIDs = C_TradeSkillUI.GetAllProfessionTradeSkillLines()
        for _, skillID in ipairs(allIDs) do
            local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(skillID)
            
            -- If it has a parent ID, it's an expansion tier!
            if info and info.parentProfessionID then
                local pID = info.parentProfessionID
                ThornCraft_DataDump[pID] = ThornCraft_DataDump[pID] or {}
                
                -- Save it clearly with its name so you know what expansion it is
                ThornCraft_DataDump[pID][skillID] = info.professionName
            end
        end
        print("|cFF00FFFF[ThornCraft]|r Mining complete! Type /reload to save to disk.")
    else
        print("|cFF00FFFF[ThornCraft]|r Version 1.0 Loaded")
        print("|cFF00FFFF[ThornCraft]|r Commands: /tc debug")
    end
end

-- Fallback Icon FileIDs (In case the WoW API fails or the profession is retired)
local FallbackIcons = {
    [164] = 136241, -- Blacksmithing
    [202] = 136243, -- Engineering
    [171] = 136240, -- Alchemy
    [165] = 136247, -- Leatherworking
    [197] = 136249, -- Tailoring
    [755] = 134071, -- Jewelcrafting
    [333] = 136244, -- Enchanting
    [185] = 136246, -- Cooking
    [186] = 136248, -- Mining
    [182] = 136245, -- Herbalism
    [773] = 237171, -- Inscription
    [129] = 135966, -- First Aid (Spell_Holy_SealOfSacrifice)
}

-- IDs (Added missing ones for your source list)
local BLACKSMITHING, ENGINEERING, ALCHEMY = 164, 202, 171
local LEATHERWORKING, TAILORING, JEWELCRAFTING = 165, 197, 755
local INSCRIPTION, ENCHANTING, COOKING, MINING = 773, 333, 185, 186
local HERBALISM, FIRST_AID = 182, 129 -- Standard IDs   



-- ==========================================
-- Tooltip Color Logic
-- ==========================================
local function GetRecipeColor(isKnownProf, isLearned)
    local c = ThornCraftOptions.colors
    if isKnownProf and isLearned then
        return c.learned.r, c.learned.g, c.learned.b
    elseif isKnownProf then
        return c.unlearned.r, c.unlearned.g, c.unlearned.b
    else
        return c.untrained.r, c.untrained.g, c.untrained.b
    end
end

-- ==========================================
-- Tooltip Logic
-- ==========================================
local function IsSecretValue(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

local function NormalizeItemID(value)
    if IsSecretValue(value) then return nil end

    if type(value) == "number" and value > 0 then
        return value
    elseif type(value) == "string" then
        return tonumber(value:match("item:(%d+)"))
    end
end

local function GetTooltipItemID(tooltip, data)
    local itemID = data and NormalizeItemID(data.id)
    if itemID then return itemID end

    if TooltipUtil and TooltipUtil.GetDisplayedItem then
        local displayedItem, itemLink = TooltipUtil.GetDisplayedItem(tooltip)
        itemID = NormalizeItemID(displayedItem) or NormalizeItemID(itemLink)
        if itemID then return itemID end
    end

    if tooltip and tooltip.GetItem then
        local _, itemLink = tooltip:GetItem()
        return NormalizeItemID(itemLink)
    end
end

local function OnTooltipSetItem(tooltip, data)
    local itemID = GetTooltipItemID(tooltip, data)
    if not itemID then
        ns.DebugPrint("Item tooltip did not provide a safe item ID.")
        return
    end

    if type(ns.ReagentToRecipeMap) ~= "table" then
        ns.DebugPrint("Reagent index is unavailable; cannot look up item " .. itemID .. ".")
        return
    end

    local recipes = ns.ReagentToRecipeMap[itemID]
    if not recipes then
        ns.DebugPrint("No recipe index entries for item " .. itemID .. ".")
        return
    end

    ns.DebugPrint("Item " .. itemID .. " matched " .. #recipes .. " indexed recipes.")
    local validRecipesToPrint = ns.GetCurrentPlayerRecipes(recipes)
    if #validRecipesToPrint == 0 then
        ns.DebugPrint("Item " .. itemID .. " has no displayable recipes after profession and learned filters.")
        return
    end

    local recipesToPrint = {}
    for _, item in ipairs(validRecipesToPrint) do
        if not (ThornCraftOptions.hideUnlearnedRecipes and not item.isLearned) then
            recipesToPrint[#recipesToPrint + 1] = item
        end
    end
    if #recipesToPrint == 0 then return end

    tooltip:AddLine(" ")
    tooltip:AddLine("Used In:", 1, 1, 1)

    local allTrivial = true

    for _, item in ipairs(recipesToPrint) do
        local r, g, b = GetRecipeColor(item.isKnownProf, item.isLearned)

        if item.isTrivial then
            r, g, b = 0.5, 0.5, 0.5
        else
            allTrivial = false
        end

        local status = ""
        if not item.isLearned and ThornCraftOptions.showUnlearnedText then
            status = " (unlearned)"
        end

        local getTradeSkillTexture = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillTexture
        local profIcon = getTradeSkillTexture and getTradeSkillTexture(item.data.baseProf)
        if not profIcon or IsSecretValue(profIcon) then
            profIcon = FallbackIcons[item.data.baseProf]
        end

        local prefix = profIcon and ("  |T" .. profIcon .. ":14:14:0:0:64:64:4:60:4:60|t ") or "  • "
        tooltip:AddLine(prefix .. item.data.name .. status, r, g, b)
    end

    if allTrivial then
        local sellColor = ThornCraftOptions.colors.sell or { r = 1, g = 0.82, b = 0 }
        tooltip:AddLine("  |TInterface\\MoneyFrame\\UI-GoldIcon:14:14:0:0|t You can sell this", sellColor.r, sellColor.g, sellColor.b)
    end
end

-- Create a local variable to hold our active timer
local tooltipHookStatus
local scanTimer = nil

-- Create an invisible frame to listen for background game events
local eventFrame = CreateFrame("Frame")

-- Tell the frame which specific events to listen for
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD") 
eventFrame:RegisterEvent("SKILL_LINES_CHANGED")   
eventFrame:RegisterEvent("TRADE_SKILL_SHOW")
eventFrame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
local craftShowRegistrationError
if ns.IsForeverClient then
    local registered, err = pcall(eventFrame.RegisterEvent, eventFrame, "CRAFT_SHOW")
    if not registered then
        craftShowRegistrationError = err
    end
end

-- Define what happens when the frame "hears" an event
eventFrame:SetScript("OnEvent", function(self, event, ...)
    -- 1. Grab this specific character's data folder using the function from DataCache.lua!
    local playerData = ns:InitPlayerCache()

    if event == "PLAYER_ENTERING_WORLD" then
        local reagentCount = 0
        if type(ns.ReagentToRecipeMap) == "table" then
            for _ in pairs(ns.ReagentToRecipeMap) do
                reagentCount = reagentCount + 1
            end
        end
        ns.DebugPrint("Client interface " .. (ns.IsForeverClient and "16001/16000 (Forever)" or "non-Forever")
            .. "; reagent index has " .. reagentCount .. " item entries.")
        if craftShowRegistrationError then
            ns.DebugPrint("Could not register CRAFT_SHOW: " .. tostring(craftShowRegistrationError))
        end
        ns.DebugPrint(tooltipHookStatus)

        -- We usually want the initial login scan to happen immediately
        ns.ScanProfessions()
        
    elseif event == "SKILL_LINES_CHANGED" or event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "CRAFT_SHOW" then
        if GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo then
            ns.LegacyKnownRecipeNames = ns.LegacyKnownRecipeNames or {}
            local recipeCount = 0
            for i = 1, GetNumTradeSkills() do
                local name = GetTradeSkillInfo(i)
                if name and not IsSecretValue(name) then
                    ns.LegacyKnownRecipeNames[name] = true
                    recipeCount = recipeCount + 1
                end
            end
            ns.DebugPrint("Scanned " .. recipeCount .. " legacy trade-skill recipe names.")
        end
        -- 2. Check if THIS character's data is initialized, not the global cache
        if playerData and playerData.Initialized then
            
            -- THE DEBOUNCE:
            -- If a timer is already ticking because an event fired 0.1 seconds ago, cancel it!
            if scanTimer then
                scanTimer:Cancel()
            end
            
            -- Start a fresh 0.5 second timer. 
            -- If the game stops spamming events, this will finally reach 0 and run the scan.
            if C_Timer and C_Timer.NewTimer then
                scanTimer = C_Timer.NewTimer(0.5, function()
                    ns.ScanProfessions()
                    ns.DebugPrint("ThornCraft: Event spam settled. Recalculating skills.")
                end)
            else
                ns.ScanProfessions()
            end
            
        end
    end
end)

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
    and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    local registered, err = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, OnTooltipSetItem)
    if registered then
        tooltipHookStatus = "Registered TooltipDataProcessor item post-call hook."
    else
        tooltipHookStatus = "TooltipDataProcessor item hook registration failed: " .. tostring(err)
    end
elseif GameTooltip and GameTooltip.HookScript then
    local registered, err = pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(self)
        local _, itemLink = self:GetItem()
        OnTooltipSetItem(self, { id = itemLink })
    end)
    if registered then
        tooltipHookStatus = "Registered legacy GameTooltip item hook."
    else
        tooltipHookStatus = "Legacy GameTooltip item hook registration failed: " .. tostring(err)
    end
else
    tooltipHookStatus = "No supported item tooltip hook API is available."
end