-- Core/Constants.lua
-- Handles all cache functions
local ADDON_NAME, ns = ...

-- Grab the addon name and the shared addon namespace table
local addonName, addonTable = ... 

-- Create our helper function to generate the key
function addonTable:GetPlayerKey()
    local playerName = UnitName("player")
    local realmName = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName()
    realmName = realmName and realmName:gsub("%s+", "") or ""
    return realmName .. "-" .. playerName
end

-- Create a function to initialize and return the current player's data
function addonTable:InitPlayerCache()
    -- Ensure the global save exists
    ThornCraftCache = ThornCraftCache or {}
    
    local playerKey = self:GetPlayerKey()
    local playerName = UnitName("player")
    local realmName = GetRealmName()
    local legacyPlayerKey = playerName .. "-" .. realmName

    if legacyPlayerKey ~= playerKey and not ThornCraftCache[playerKey] and ThornCraftCache[legacyPlayerKey] then
        ThornCraftCache[playerKey] = ThornCraftCache[legacyPlayerKey]
        ThornCraftCache[legacyPlayerKey] = nil
    end
    
    -- Ensure this specific character's folder exists
    ThornCraftCache[playerKey] = ThornCraftCache[playerKey] or {}
    
    -- Set up their internal tables
    ThornCraftCache[playerKey]["KnownProfessions"] = ThornCraftCache[playerKey]["KnownProfessions"] or {}
    ThornCraftCache[playerKey]["Professions"] = ThornCraftCache[playerKey]["Professions"] or {}
    ThornCraftCache[playerKey]["LearnedRecipes"] = ThornCraftCache[playerKey]["LearnedRecipes"] or {}
    ThornCraftCache[playerKey]["LearnedRecipes"].Names = ThornCraftCache[playerKey]["LearnedRecipes"].Names or {}
    ThornCraftCache[playerKey]["LearnedRecipes"].IDs = ThornCraftCache[playerKey]["LearnedRecipes"].IDs or {}
    ThornCraftCache[playerKey]["LearnedRecipes"].ByProfession = ThornCraftCache[playerKey]["LearnedRecipes"].ByProfession or {}
    ThornCraftCache[playerKey]["Initialized"] = true
    
    -- Return a direct reference to this character's data for easy access
    return ThornCraftCache[playerKey]
end