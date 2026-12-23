-- Only read model-local .pc files. Never accept a path, a Lua expression or a raw config.
local M = {}
local payload = require("codexdrive/payload")

local function key(s)
  if type(s) ~= "string" or #s > 120 or not s:match("^[%w_%.%- ]+$")
      or s:find("..", 1, true) or not s:find("[%w_]") then
    error("Expected a simple model, configuration, slot or part name", 0)
  end
  return s
end

local function stock(model, name)
  local cfg = jsonReadFile("/vehicles/" .. key(model) .. "/" .. key(name) .. ".pc")
  if not cfg or type(cfg.parts) ~= "table" or cfg.partsTree or (cfg.model and cfg.model ~= model) then
    error("Expected a flat parts configuration for " .. model .. "/" .. name, 0)
  end
  cfg.vars = cfg.vars or {}
  return cfg
end

local function selected(bundle)
  local parts, paths, ambiguous = {}, {}, {}
  local function visit(node)
    for id, child in pairs(node.children or {}) do
      local slot = child.id or id
      if parts[slot] ~= nil then
        -- The game's flat format uses full paths for repeated slot IDs.
        parts[paths[slot]] = parts[slot]
        parts[slot], ambiguous[slot] = nil, true
      end
      paths[slot] = child.path
      parts[ambiguous[slot] and child.path or slot] = child.chosenPartName or ""
      visit(child)
    end
  end
  visit(bundle.config.partsTree or {})
  if not next(parts) then
    for k,v in pairs(bundle.chosenParts or bundle.config.parts or {}) do parts[k] = v end
  end
  return parts
end

local function variables(bundle)
  local vars = {}
  for k, v in pairs(bundle.vdata.variables or {}) do
    if type(v) == "table" and type(v.val) == "number" then
      vars[v.name or k] = {value = v.val, min = v.min, max = v.max}
    end
  end
  return vars
end

function M.inspect(obj, data)
  if data.model then
    if data.id or data.slot then error("Use a vehicle ID for live slot options", 0) end
    local cfg = stock(data.model, data.config)
    return {model = data.model, config = data.config, parts = cfg.parts, vars = cfg.vars}
  end
  local bundle = core_vehicle_manager.getVehicleData(obj:getID())
  local result = {model = obj:getJBeamFilename(), id = obj:getID(),
    parts = selected(bundle), vars = variables(bundle)}
  if data.slot then
    local slot = key(data.slot)
    result.options = require("jbeam/io").getAvailablePartNamesForSlot(bundle.ioCtx, slot)
    result.parts, result.vars = {[slot] = result.parts[slot]}, nil
  end
  return result
end

local function fromVehicle(obj, model)
  if obj:getJBeamFilename() ~= model then error("Source model changed or does not match", 0) end
  local bundle = core_vehicle_manager.getVehicleData(obj:getID())
  local cfg = {format = 2, model = model, mainPartName = bundle.config.mainPartName,
    parts = selected(bundle), vars = {}}
  if not next(cfg.parts) then error("Source has no resolved parts", 0) end
  for k, spec in pairs(variables(bundle)) do cfg.vars[k] = spec.value end
  return cfg
end

function M.prepare(data, source)
  if not (source or data.parts or data.vars or data.copy or data.payload) then return data.config end
  if source and data.config then error("Choose one base configuration", 0) end
  local cfg = source and fromVehicle(source, data.model) or stock(data.model, data.config)
  local expected = {parts = {}, vars = {}}
  if source then expected.source = source:getID() end
  local function assign(slot, part)
    key(slot)
    if part ~= "" then key(part) end
    if expected.parts[slot] ~= nil then error("Duplicate slot: " .. slot, 0) end
    expected.parts[slot], cfg.parts[slot] = part, part
  end
  for _, donor in ipairs(data.copy or {}) do
    local src = stock(data.model, donor.config)
    for _, slot in ipairs(donor.slots) do
      if src.parts[key(slot)] == nil then error("Donor has no slot: " .. slot, 0) end
      assign(slot, src.parts[slot])
    end
  end
  for slot, part in pairs(data.parts or {}) do assign(slot, part) end
  for name, val in pairs(data.vars or {}) do
    if type(name) ~= "string" or not name:match("^%$[%w_]+$") or type(val) ~= "number"
        or not (math.abs(val) <= 1e9) then error("Expected a numeric tuning variable", 0) end
    cfg.vars[name], expected.vars[name] = val, val
  end
  if data.payload then expected.payload = payload.load(cfg, data.model, data.payload, expected) end
  return cfg, expected
end

function M.verify(obj, expected)
  if expected.payload then
    local actual = payload.inspect(obj)
    if actual.kg ~= expected.payload.kg or actual.boxes ~= expected.payload.boxes then
      error("XL load did not fit. Use an empty box body with compatible cargo slots", 0)
    end
    expected.payload = actual
  end
  local bundle = core_vehicle_manager.getVehicleData(obj:getID())
  local parts, vars = selected(bundle), variables(bundle)
  for slot, value in pairs(expected.parts) do
    if parts[slot] ~= value then error("Part did not fit slot " .. slot .. ": " .. value, 0) end
  end
  for k, v in pairs(expected.vars) do
    if not vars[k] or math.abs(vars[k].value - v) > 1e-5 * math.max(1, math.abs(v)) then
      error("Unknown or clamped tuning value: " .. k, 0)
    end
  end
end

return M
