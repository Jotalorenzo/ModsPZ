-- Our items in vanilla loot: syringes (vanilla has none and the cure needs one) and field notes.
if isClient() then return end

require "Items/ProceduralDistributions"

local SYRINGE = {
    MedicalClinicTools = 8, MedicalStorageTools = 10, MedicalOfficeCounter = 4, MedicalCabinet = 3,
    HospitalRoomCounter = 4, HospitalRoomShelves = 4, ArmyStorageMedical = 8, ScienceMisc = 3,
}

local NOTE = {
    OfficeDesk = 0.5, OfficeDrawers = 0.3, FilingCabinetGeneric = 0.3, PoliceDesk = 1, PoliceFileBox = 1, PoliceFilingCabinet = 1, PoliceEvidence = 1,
    ArmyStorageElectronics = 1, ArmyBunkerStorage = 1, ArmyBunkerLockers = 1, MedicalOfficeDesk = 1, HospitalLockers = 0.5, LaboratoryBooks = 2, ScienceMisc = 1,
}

local function add(item, lists)
    for name, weight in pairs(lists) do
        local list = ProceduralDistributions.list[name]
        if list and list.items then
            table.insert(list.items, item)
            table.insert(list.items, weight)
        end
    end
end

add("PlagueHearts.Syringe", SYRINGE)
add("PlagueHearts.FieldNote", NOTE)
