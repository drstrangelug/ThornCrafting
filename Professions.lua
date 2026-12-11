-- Professions.lua
local ADDON_NAME, ns = ...

function ns.ScanProfessions()
    -- 1. Grab THIS specific character's data folder!
    local playerData = ns:InitPlayerCache()
    if not playerData then return end
    
    -- DO NOT WIPE THE CACHE! Initialize it if it doesn't exist, but keep existing data.
    playerData.KnownProfessions = playerData.KnownProfessions or {}

    local remappedSkillLines = {}
    for skillLineID, expansions in pairs(playerData.KnownProfessions) do
        local baseID = ns.GetBaseProfessionID(skillLineID)
        if baseID and baseID ~= skillLineID and type(expansions) == "table" then
            local baseExpansions = playerData.KnownProfessions[baseID]
            if type(baseExpansions) ~= "table" then
                baseExpansions = {}
                playerData.KnownProfessions[baseID] = baseExpansions
            end
            for expansionID, skillData in pairs(expansions) do
                if baseExpansions[expansionID] == nil then
                    baseExpansions[expansionID] = skillData
                end
            end
            table.insert(remappedSkillLines, skillLineID)
        end
    end
    for _, skillLineID in ipairs(remappedSkillLines) do
        playerData.KnownProfessions[skillLineID] = nil
    end
    if #remappedSkillLines > 0 then
        ns.DebugPrint("Remapped " .. #remappedSkillLines .. " cached profession skill lines to base IDs.")
    end
    
    local function saveBaseProfession(baseID, level, name)
        if not baseID or not level or level <= 0 then return end
        baseID = ns.GetBaseProfessionID(baseID) or baseID
        playerData.KnownProfessions[baseID] = playerData.KnownProfessions[baseID] or {}
        playerData.KnownProfessions[baseID][ns.Constants.EXPANSION.VANILLA] = {
            skillLineId = baseID,
            level = level,
            maxLevel = level
        }
        ns.DebugPrint("Cached: " .. name .. " | Skill: " .. level)
    end

    if GetProfessions and GetProfessionInfo then
        local prof1, prof2, archaeology, fishing, cooking, firstAid = GetProfessions()
        local knownIndices = {prof1, prof2, archaeology, fishing, cooking, firstAid}

        for _, index in pairs(knownIndices) do
            if index then
                local name, _, baseSkillLevel, _, _, _, skillLine = GetProfessionInfo(index)
                if skillLine then
            local baseID = ns.GetBaseProfessionID(skillLine) or skillLine
            playerData.KnownProfessions[baseID] = playerData.KnownProfessions[baseID] or {}
            
            local expansionMap = ns.Constants and ns.Constants.SKILL_LINE_IDS and ns.Constants.SKILL_LINE_IDS[baseID]
            
            if expansionMap then
                for expKey, specificSkillID in pairs(expansionMap) do
                    local getProfessionInfo = C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID
                    local info = getProfessionInfo and getProfessionInfo(specificSkillID)
                    
                    -- ONLY overwrite the cache if the API gives us a real, loaded number
                    if info and info.skillLevel and info.skillLevel > 0 then
                        -- EXPLICIT DATA SAVE
                        playerData.KnownProfessions[baseID][expKey] = {
                            skillLineId = specificSkillID,
                            level = info.skillLevel,
                            maxLevel = info.maxSkillLevel or 0
                        }
                        ns.DebugPrint("Cached: " .. name .. " | Exp: " .. expKey .. " | Skill: " .. info.skillLevel)
                    end
                end
            else
                -- Fallback for basic Vanilla professions
                if baseSkillLevel > 0 then
                    playerData.KnownProfessions[baseID][1] = {
                        skillLineId = baseID,
                        level = baseSkillLevel,
                        maxLevel = 0 -- Base API doesn't always provide max easily here
                    }
                end
            end
            
            -- Forever exposes the Vanilla skill level separately from modern recipe APIs.
            if baseSkillLevel > 0 and (ns.IsForeverClient or next(playerData.KnownProfessions[baseID]) == nil) then
                 playerData.KnownProfessions[baseID][1] = {
                     skillLineId = baseID,
                     level = baseSkillLevel,
                     maxLevel = 0
                 }
            end
                end
            end
        end
    end

    if GetNumSkillLines and GetSkillLineInfo then
        local nameToBaseID = {
            ["Alchemy"] = 171,
            ["Blacksmithing"] = 164,
            ["Enchanting"] = 333,
            ["Engineering"] = 202,
            ["Leatherworking"] = 165,
            ["Tailoring"] = 197,
            ["Mining"] = 186,
            ["Herbalism"] = 182,
            ["Skinning"] = 393,
            ["Cooking"] = 185,
            ["First Aid"] = 129,
            ["Fishing"] = 356,
        }

        for i = 1, (GetNumSkillLines() or 0) do
            local name, header, expanded, rank, numTempPoints, modifier, maxRank = GetSkillLineInfo(i)
            if not header and nameToBaseID[name] then
                saveBaseProfession(nameToBaseID[name], rank, name)
                if maxRank then
                    local data = playerData.KnownProfessions[nameToBaseID[name]][1]
                    data.maxLevel = maxRank
                end
            end
        end
    end
    
    playerData.Initialized = true

    local knownProfessionCount = 0
    for _, expansions in pairs(playerData.KnownProfessions) do
        if type(expansions) == "table" and next(expansions) then
            knownProfessionCount = knownProfessionCount + 1
        end
    end
    ns.DebugPrint("Profession scan cached " .. knownProfessionCount .. " known professions.")
end

-- Professions.lua

-- Create a function to filter and validate recipes based on user settings and skill levels
-- ==========================================
-- Recipe Validation (Single Character)
-- ==========================================
local function IsRecipeLearnedInCache(charData, recipeData)
    local learnedRecipes = charData.LearnedRecipes
    if not learnedRecipes then return false end

    if (learnedRecipes.IDs and learnedRecipes.IDs[recipeData.id])
        or (learnedRecipes.Names and learnedRecipes.Names[recipeData.name]) then
        return true
    end

    for _, professionRecipes in pairs(learnedRecipes.ByProfession or {}) do
        if (professionRecipes.IDs and professionRecipes.IDs[recipeData.id])
            or (professionRecipes.Names and professionRecipes.Names[recipeData.name]) then
            return true
        end
    end

    return false
end

function ns.GetValidRecipesForCharacter(recipes, charKey)
    local validRecipes = {}
    
    -- Failsafe: Make sure the cache and character exist
    if not ThornCraftCache or type(ThornCraftCache[charKey]) ~= "table" then
        return validRecipes
    end
    
    local charData = ThornCraftCache[charKey]
    local isCurrentPlayer = (charKey == ns:GetPlayerKey())

    for _, recipeData in ipairs(recipes) do
        -- USE baseProf FOR LOOKUPS! 
        -- If baseProf is missing for some reason, fallback to prof just in case.
        local lookupID = recipeData.baseProf or recipeData.prof

        -- 1. UI Settings
        local profOpt = ThornCraftOptions.professions[lookupID]
        local shouldShow = profOpt and profOpt.show or false
        if profOpt == nil then shouldShow = true end 

        if shouldShow then
            local expKey = recipeData.expansion or ns.Constants.EXPANSION.VANILLA
            local skillLevel = nil
            
            -- 2. Character Skill Lookup
            if charData.KnownProfessions and charData.KnownProfessions[lookupID] then
                local skillData = charData.KnownProfessions[lookupID][expKey]
                if skillData and skillData.level then
                    skillLevel = skillData.level
                end
            end

            local requireLearned = profOpt and profOpt.onlyLearned or false

            -- 3. The Filter
            local isLearned = false

            -- Verify learned status for the active character
            if isCurrentPlayer and recipeData.id then
                if IsRecipeLearnedInCache(charData, recipeData)
                    or (ns.LearnedRecipeIDs and ns.LearnedRecipeIDs[recipeData.id])
                    or (ns.LegacyKnownRecipeNames and recipeData.name and ns.LegacyKnownRecipeNames[recipeData.name]) then
                    isLearned = true
                elseif C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
                    local info = C_TradeSkillUI.GetRecipeInfo(recipeData.id)
                    if info and info.learned == true then
                        isLearned = true
                    end
                end
            end

            if skillLevel ~= nil or not requireLearned or (isCurrentPlayer and isLearned) then
                local isTrivial = false
                if skillLevel and recipeData.gray and skillLevel >= recipeData.gray then
                    isTrivial = true
                end

                local passFilter = true
                
                if requireLearned and isCurrentPlayer and not isLearned then
                    passFilter = false
                end

                -- 4. Save to Payload
                if passFilter then
                    table.insert(validRecipes, { 
                        data = recipeData, 
                        isKnownProf = skillLevel ~= nil,
                        isLearned = isLearned,
                        isTrivial = isTrivial,
                        skillLevel = skillLevel
                    })
                end
            end
        end
    end
    
    return validRecipes
end

-- ==========================================
-- Recipe Validation (Current Player Helper)
-- ==========================================
function ns.GetCurrentPlayerRecipes(recipes)
    -- 1. Grab the current player's normalized Realm-Character key
    local currentPlayerKey = ns:GetPlayerKey()
    
    -- 2. Pass the recipes and the key into our newly refactored engine
    return ns.GetValidRecipesForCharacter(recipes, currentPlayerKey)
end

function ns.HydrateLearnedRecipes()
    local playerData = ns:InitPlayerCache()
    local learnedRecipes = playerData and playerData.LearnedRecipes
    if not learnedRecipes then return end

    learnedRecipes.Names = learnedRecipes.Names or {}
    learnedRecipes.IDs = learnedRecipes.IDs or {}
    learnedRecipes.ByProfession = learnedRecipes.ByProfession or {}
    for _, professionRecipes in pairs(learnedRecipes.ByProfession) do
        for name in pairs(professionRecipes.Names or {}) do
            learnedRecipes.Names[name] = true
        end
        for recipeID in pairs(professionRecipes.IDs or {}) do
            learnedRecipes.IDs[recipeID] = true
        end
    end

    ns.LegacyKnownRecipeNames = learnedRecipes.Names
    ns.LearnedRecipeIDs = learnedRecipes.IDs
end

local recipeIDsByName

local professionIDsByName = {
    alchemy = 171,
    blacksmithing = 164,
    enchanting = 333,
    engineering = 202,
    leatherworking = 165,
    tailoring = 197,
    mining = 186,
    herbalism = 182,
    skinning = 393,
    cooking = 185,
    ["first aid"] = 129,
    fishing = 356,
    jewelcrafting = 755,
    inscription = 773,
}

function ns.ScanLearnedRecipes()
    local playerData = ns:InitPlayerCache()
    if not playerData then return end

    local learnedRecipes = playerData.LearnedRecipes
    learnedRecipes.Names = learnedRecipes.Names or {}
    learnedRecipes.IDs = learnedRecipes.IDs or {}
    learnedRecipes.ByProfession = learnedRecipes.ByProfession or {}
    ns.LegacyKnownRecipeNames = learnedRecipes.Names
    ns.LearnedRecipeIDs = learnedRecipes.IDs

    local professionName, professionLevel, professionMaxLevel
    if GetTradeSkillLine then
        professionName, professionLevel, professionMaxLevel = GetTradeSkillLine()
    end
    local baseProfessionInfo, baseProfessionName
    if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
        baseProfessionInfo, baseProfessionName = C_TradeSkillUI.GetBaseProfessionInfo()
    end

    local baseProfID
    if type(baseProfessionInfo) == "table" then
        baseProfID = baseProfessionInfo.professionID
            or baseProfessionInfo.baseProfessionID
            or baseProfessionInfo.skillLineID
        professionName = professionName or baseProfessionInfo.name or baseProfessionInfo.professionName
        professionLevel = professionLevel or baseProfessionInfo.skillLevel
        professionMaxLevel = professionMaxLevel or baseProfessionInfo.maxSkillLevel
    else
        baseProfID = tonumber(baseProfessionInfo)
        professionName = professionName or baseProfessionName
    end

    local isSecretProfessionName = professionName and type(issecretvalue) == "function" and issecretvalue(professionName)
    if type(professionName) == "string" and not isSecretProfessionName then
        baseProfID = tonumber(baseProfID) or professionIDsByName[string.lower(professionName)]
    end
    baseProfID = tonumber(baseProfID)

    if baseProfID then
        playerData.KnownProfessions = playerData.KnownProfessions or {}
        playerData.KnownProfessions[baseProfID] = playerData.KnownProfessions[baseProfID] or {}
        if playerData.KnownProfessions[baseProfID][1] == nil then
            local skillLevel = tonumber(professionLevel)
                or (type(baseProfessionInfo) == "table" and tonumber(baseProfessionInfo.skillLevel))
                or 0
            local maxSkillLevel = tonumber(professionMaxLevel)
                or (type(baseProfessionInfo) == "table" and tonumber(baseProfessionInfo.maxSkillLevel))
                or 0
            playerData.KnownProfessions[baseProfID][1] = {
                skillLineId = baseProfID,
                level = skillLevel,
                maxLevel = maxSkillLevel
            }
        end
    end

    local professionKey = type(professionName) == "string" and not isSecretProfessionName and professionName ~= ""
        and string.lower(professionName) or nil
    if not professionKey and baseProfID then
        professionKey = tostring(baseProfID)
    end
    local professionRecipes
    if professionKey then
        professionRecipes = learnedRecipes.ByProfession[professionKey]
        if not professionRecipes then
            professionRecipes = { Names = {}, IDs = {} }
            learnedRecipes.ByProfession[professionKey] = professionRecipes
        end
        professionRecipes.Names = professionRecipes.Names or {}
        professionRecipes.IDs = professionRecipes.IDs or {}
    end

    if not recipeIDsByName then
        recipeIDsByName = {}
    end
    if not next(recipeIDsByName) and type(ns.ReagentToRecipeMap) == "table" then
        for _, recipes in pairs(ns.ReagentToRecipeMap) do
            for _, recipe in ipairs(recipes) do
                if recipe.name and recipe.id then
                    recipeIDsByName[recipe.name] = recipeIDsByName[recipe.name] or {}
                    recipeIDsByName[recipe.name][recipe.id] = true
                end
            end
        end
    end

    local recipeCount = 0
    local function saveRecipe(name, recipeID)
        local isSecretName = name and type(issecretvalue) == "function" and issecretvalue(name)
        if name and not isSecretName then
            learnedRecipes.Names[name] = true
            if professionRecipes then
                professionRecipes.Names[name] = true
            end
            recipeCount = recipeCount + 1

            for indexedRecipeID in pairs(recipeIDsByName[name] or {}) do
                learnedRecipes.IDs[indexedRecipeID] = true
                if professionRecipes then
                    professionRecipes.IDs[indexedRecipeID] = true
                end
            end
        end

        recipeID = tonumber(recipeID)
        if recipeID then
            learnedRecipes.IDs[recipeID] = true
            if professionRecipes then
                professionRecipes.IDs[recipeID] = true
            end
        end
    end

    local legacyRecipeCount = GetNumTradeSkills and (GetNumTradeSkills() or 0) or 0
    local usedLegacyScan = false
    if legacyRecipeCount > 0 and GetTradeSkillInfo then
        usedLegacyScan = true
        for i = 1, legacyRecipeCount do
            local name, _, skillType = GetTradeSkillInfo(i)
            local isSecretName = name and type(issecretvalue) == "function" and issecretvalue(name)
            if name and not isSecretName and skillType ~= "header" then
                local recipeID
                local recipeLink = GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)
                if type(recipeLink) == "string" and not (type(issecretvalue) == "function" and issecretvalue(recipeLink)) then
                    recipeID = tonumber(recipeLink:match("spell:(%d+)"))
                end
                saveRecipe(name, recipeID)
            end
        end
    end

    if not usedLegacyScan and C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo then
        for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
            local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
            if info and info.learned then
                saveRecipe(info.name, recipeID)
            end
        end
    end

    ns.DebugPrint("Scanned and saved " .. recipeCount .. " learned trade-skill recipes.")
end

-- ==========================================
-- Trivial Recipe Check
-- ==========================================
function ns.AreAllRecipesTrivial(validRecipes)
    -- Failsafe: if there are no recipes, it can't be a trivial reagent
    if not validRecipes or #validRecipes == 0 then return false end
    
    for _, item in ipairs(validRecipes) do
        -- The moment we find even ONE recipe that grants skill, return false!
        if not item.isTrivial then
            return false
        end
    end
    
    -- If the loop finishes without returning false, everything is trivial
    return true
end