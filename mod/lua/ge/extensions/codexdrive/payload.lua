-- Stock XL cargo carriers. Each row specifies a whole carrier and its required boxes.
local M = {}
local layouts = {
  van = {
    {"van_cargobox_load_F", "van_cargobox_load_F_cargo_load_box_4XL", "A B C D"},
    {"van_cargobox_load_R", "van_cargobox_load_R_cargo_load_box_2XL", "E F"}
  },
  us_semi = {
    {"us_semi_cargobox_load", "us_semi_cargobox_cargo_load_box_10XL", "FA FB FC FD A B RA RB RC RD"}
  },
  dryvan_28ft = {
    {"dryvan_load_R_large", "dryvan_load_R_cargo_load_box_6XL", "RA RB RC RD RE RF"}
  },
  -- Leave the middle bay clear. Its slot differs between the long chassis.
  long = {
    {"dryvan_load_F", "dryvan_load_F_cargo_load_box_4XL", "FA FB FC FD"},
    {"dryvan_load_R", "dryvan_load_R_cargo_load_box_4XL", "RA RB RC RD"}
  }
}

function M.load(cfg, model, kg, overrides)
  local profile = model
  if model == "dryvan" then
    profile = cfg.parts.dryvan
    if profile == "dryvan_48ft" or profile == "dryvan_53ft" then profile = "long" end
  end
  local layout = layouts[profile]
  if not layout then error("No XL carrier layout for this vehicle", 0) end
  for slot, value in pairs(cfg.parts) do
    if slot:match("_load_[FMR]") or slot == "us_semi_cargobox_load" or slot:match("^cargo_load_box_") then
      if value ~= "" and value ~= "none" then error("Start with an empty cargo configuration", 0) end
    end
  end
  local boxes = {}
  for _, carrier in ipairs(layout) do
    if overrides and overrides.parts[carrier[1]] then error("Conflicting cargo slot", 0) end
    cfg.parts[carrier[1]] = carrier[2]
    for id in carrier[3]:gmatch("%S+") do table.insert(boxes, id) end
  end
  if type(kg) ~= "number" or kg % 1 ~= 0 or kg < 1 or kg > #boxes * 800 then
    error("Expected 1.." .. (#boxes * 800) .. " kg across " .. #boxes .. " boxes", 0)
  end
  cfg.vars = cfg.vars or {}
  for i, id in ipairs(boxes) do
    local slot, var = "cargo_load_box_XL_" .. id .. "_90deg", "$box_" .. id .. "_weight"
    if overrides and (overrides.vars[var] or overrides.parts[slot]) then error("Conflicting box override", 0) end
    cfg.parts[slot] = slot
    cfg.vars[var] = math.floor(kg / #boxes) + (i <= kg % #boxes and 1 or 0)
  end
  return {boxes = #boxes, kg = kg}
end

function M.inspect(veh)
  local bundle = core_vehicle_manager.getVehicleData(veh:getID())
  local cargo, count, mass = 0, 0, 0
  for _, n in pairs(bundle.vdata.nodes) do
    mass = mass + (n.nodeWeight or 0)
    -- Other box sizes share node names but have different tare weights.
    if type(n.name) == "string" and n.name:match("^box_[FR]?[A-H]_6$")
        and (not n.partOrigin or n.partOrigin:match("^cargo_load_box_XL_")) then
      cargo = cargo + n.nodeWeight - 1.7
      count = count + 1
    end
  end
  return {id = veh:getID(), model = veh:getJBeamFilename(), boxes = count,
    body = bundle.config.parts and bundle.config.parts.van_upfit_heavy,
    kg = math.floor(cargo + 0.5), totalKg = math.floor(mass + 0.5)}
end

return M
