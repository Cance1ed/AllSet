local addonName, M = ...
local G = AllSetCore
local Workshop = G.Workshop

function Workshop:CanDisenchant()
    local id = self.SPELL_DISENCHANT
    if self:IsSpellKnown(id) or (IsPlayerSpell and IsPlayerSpell(id)) then return true end
    return C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook
        and C_SpellBook.IsSpellKnownOrInSpellBook(id) or false
end

function Workshop:InspectDisenchant(bag, slot, info, result, notDisenchantable)
    if self.db and self.db.bagDisenchant and self:CanDisenchant()
        and C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, loc, _, classID, subID = C_Item.GetItemInfoInstant(info.itemID)
        local isWeapon = Enum and Enum.ItemClass and classID == Enum.ItemClass.Weapon
        local isArmor  = Enum and Enum.ItemClass and classID == Enum.ItemClass.Armor
        local isCosmetic = Enum and Enum.ItemArmorSubclass and subID == Enum.ItemArmorSubclass.Cosmetic
        local q = info.quality or 0
        if (isWeapon or isArmor) and loc and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
            and q >= 2 and q <= 4 and not (isArmor and isCosmetic) and not info.isLocked
            and not notDisenchantable
            and not (C_Container.GetContainerItemEquipmentSetInfo and C_Container.GetContainerItemEquipmentSetInfo(bag, slot))
        then
            if type(EUI_Bags) == "table" and type(EUI_Bags.IsItemProtected) == "function" then
                local ok, protected = pcall(EUI_Bags.IsItemProtected, info.itemID)
                if not ok or self.IsSecret(protected) or protected then return nil, result end
            end
            return self.SPELL_DISENCHANT, result
        end
    end

    return nil, result
end
