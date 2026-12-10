-- Load required files
assert(SMODS.load_file("src/lua/settings.lua"))() -- define BB_SETTINGS

-- Configure Balatro with appropriate settings from environment variables
BB_SETTINGS.setup()

-- Guard shop-entrance callbacks. `Game:update_shop` queues callbacks that
-- index `G.shop`, while `toggle_shop` removes it after 0.5s. If one of those
-- callbacks is delayed past that (e.g. behind a blocking event) it crashes
-- with "attempt to index field 'shop' (a nil value)". Wrap events created by
-- the shop update, and events they create in turn, so they complete
-- harmlessly once the shop is already gone. Unlike the round-eval UI, these
-- callbacks only read `G.shop`; they never create it.
if Game and Game.update_shop and EventManager and not Game.__bb_shop_guard then
  local in_shop_update = false
  local original_update_shop = Game.update_shop
  Game.update_shop = function(self, dt)
    in_shop_update = true
    local ok, result = pcall(original_update_shop, self, dt)
    in_shop_update = false
    if not ok then error(result) end
    return result
  end
  Game.__bb_shop_guard = true

  local original_add_event = EventManager.add_event
  EventManager.add_event = function(self, event, queue, front)
    if in_shop_update and event and event.func then
      local func = event.func
      event.func = function(...)
        if G.shop == nil then
          return true
        end
        local previous = in_shop_update
        in_shop_update = true
        local ok, result = pcall(func, ...)
        in_shop_update = previous
        if not ok then error(result) end
        return result
      end
    end
    return original_add_event(self, event, queue, front)
  end
end

-- Endpoints for the BalatroBot API
BB_ENDPOINTS = {
  -- Health endpoint
  "src/lua/endpoints/health.lua",
  -- Gamestate endpoints
  "src/lua/endpoints/gamestate.lua",
  -- Save/load endpoints
  "src/lua/endpoints/save.lua",
  "src/lua/endpoints/load.lua",
  -- Screenshot endpoint
  "src/lua/endpoints/screenshot.lua",
  -- Game control endpoints
  "src/lua/endpoints/set.lua",
  "src/lua/endpoints/add.lua",
  "src/lua/endpoints/restore.lua",
  -- Gameplay endpoints
  "src/lua/endpoints/menu.lua",
  "src/lua/endpoints/start.lua",
  -- Blind selection endpoints
  "src/lua/endpoints/skip.lua",
  "src/lua/endpoints/select.lua",
  "src/lua/endpoints/force_blind.lua",
  -- Play/discard endpoints
  "src/lua/endpoints/play.lua",
  "src/lua/endpoints/discard.lua",
  -- Cash out endpoint
  "src/lua/endpoints/cash_out.lua",
  -- Shop endpoints
  "src/lua/endpoints/next_round.lua",
  "src/lua/endpoints/reroll.lua",
  "src/lua/endpoints/buy.lua",
  "src/lua/endpoints/buy_and_use.lua",
  "src/lua/endpoints/pack.lua",
  -- Rearrange endpoint
  "src/lua/endpoints/rearrange.lua",
  -- Sort endpoint
  "src/lua/endpoints/sort.lua",
  -- Sell endpoint
  "src/lua/endpoints/sell.lua",
  -- Use consumable endpoint
  "src/lua/endpoints/use.lua",
  -- If debug mode is enabled, debugger.lua will load test endpoints
}

-- Enable debug mode
if BB_SETTINGS.debug then
  assert(SMODS.load_file("src/lua/utils/debugger.lua"))() -- define BB_DEBUG
  BB_DEBUG.setup()
end

-- Load core modules
assert(SMODS.load_file("src/lua/core/server.lua"))() -- define BB_SERVER
assert(SMODS.load_file("src/lua/core/dispatcher.lua"))() -- define BB_DISPATCHER

-- Load gamestate and errors utilities
BB_GAMESTATE = assert(SMODS.load_file("src/lua/utils/gamestate.lua"))()
assert(SMODS.load_file("src/lua/utils/errors.lua"))()

-- Initialize Server
local server_success = BB_SERVER.init()
if not server_success then
  return
end

local dispatcher_ok = BB_DISPATCHER.init(BB_SERVER, BB_ENDPOINTS)
if not dispatcher_ok then
  return
end

-- Hook into love.update to run server update loop and detect GAME_OVER
local love_update = love.update
love.update = function(dt) ---@diagnostic disable-line: duplicate-set-field
  -- Check for GAME_OVER before game logic runs
  BB_GAMESTATE.check_game_over()
  love_update(dt)
  BB_SERVER.update(BB_DISPATCHER)
end

sendInfoMessage("BalatroBot loaded - version " .. SMODS.current_mod.version, "BB.BALATROBOT")
