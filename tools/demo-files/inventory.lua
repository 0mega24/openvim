-- Moves items from the chest to the machine, one stack at a time.
local component = require("component")
local sides = require("sides")

local chest = component.transposer
local INPUT, OUTPUT = sides.north, sides.south

local function firstStack(side)
    for slot = 1, chest.getInventorySize(side) do
        local stack = chest.getStackInSlot(side, slot)
        if stack then return slot, stack end
    end
end

local function move(count)
    local slot, stack = firstStack(INPUT)
    if not slot then return 0 end
    return chest.transferItem(INPUT, OUTPUT, math.min(count, stack.size), slot)
end

local moved = move(64)
print("moved " .. moved .. " items")
