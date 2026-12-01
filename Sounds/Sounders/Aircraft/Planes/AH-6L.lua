dofile("Aircraft/Planes/AH6LPlane.lua")

AH6L = plane:new()

dofile("Aircraft/Engines/AH6L_Engine.lua")

function AH6L:createEngines()
    self.engines[1] = engine:new()
    self.engines[1]:init(1, host)
    self.engines[1]:initCptNames()
end

AH6L:createEngines()

function onUpdate(params)
    AH6L:onUpdate(params)
end
