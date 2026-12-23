-- GE extension. Only a local client with this installation's key may issue commands.
local actions = require("codexdrive/actions")
local M = {}
local port = 29841
local server, key

local function start()
  if server then return end
  key = readFile("/scripts/codexdrive/access.txt")
  if not key or #key ~= 64 then
    log("E", "codexdrive", "Missing installation key. Run deploy.py install.")
    return
  end
  server = BNGWebWSServer.getOrCreate("127.0.0.1", port, "", "", "", false, false)
  if not server then
    log("E", "codexdrive", "Failed to start local gateway")
    return
  end
  server:enableHttpHandler("/codexdrive")
  log("I", "codexdrive", "Starting local gateway on port " .. port)
end

local function respond(req)
  if req.method ~= "POST" or type(req.body) ~= "string" or #req.body > 4096 then
    return 400, {error = "Expected a small JSON POST"}
  end
  local valid, data = pcall(jsonDecode, req.body)
  if not valid or type(data) ~= "table" or data.key ~= key then
    return 403, {error = "Access denied. Restart BeamNG after installing."}
  end
  if type(data.sent) ~= "number" or math.abs(os.time() - data.sent) > 10 then
    return 408, {error = "Stale command discarded"}
  end
  return 200, actions.run(data)
end

function M.onUpdate()
  if not server then return end
  for _, req in ipairs(server:getHttpRequests()) do
    local ok, status, body = pcall(respond, req)
    if not ok then
      body = {error = tostring(status)}
      status = 422
    end
    server:respondHttp(req.id, status, "application/json", jsonEncode(body))
  end
end

function M.onInit() setExtensionUnloadMode(M, "manual") end
function M.onExtensionUnloaded()
  if server then BNGWebWSServer.destroy(server) end
  server, key = nil, nil
end
M.onExtensionLoaded = start
M.onClientEndMission = actions.reset
M.onVehicleDestroyed = actions.forget
M.onVehicleSpawned = actions.forget

return M
