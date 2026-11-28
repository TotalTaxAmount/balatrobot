-- src/lua/endpoints/sort.lua

-- ==========================================================================
-- Sort Endpoint Params
-- ==========================================================================

---@class Request.Endpoint.Sort.Params
---@field by string "rank" or "suit"

-- ==========================================================================
-- Sort Endpoint
-- ==========================================================================

---@type Endpoint
return {

  name = "sort",

  description = "Sort the hand by rank or suit using the game's own comparator",

  schema = {
    by = {
      type = "string",
      required = true,
      description = 'Sort order: "rank" or "suit"',
    },
  },

  requires_state = { G.STATES.SELECTING_HAND },

  ---@param args Request.Endpoint.Sort.Params
  ---@param send_response fun(response: Response.Endpoint)
  execute = function(args, send_response)
    sendDebugMessage("Init sort()", "BB.ENDPOINTS")

    -- The client's hand buttons call CardArea:sort('desc') for rank and
    -- CardArea:sort('suit desc') for suit, so reuse those exact methods.
    local method
    if args.by == "rank" then
      method = "desc"
    elseif args.by == "suit" then
      method = "suit desc"
    else
      send_response({
        message = 'sort by must be "rank" or "suit"',
        name = BB_ERROR_NAMES.BAD_REQUEST,
      })
      return
    end

    if not G.hand or not G.hand.cards then
      send_response({
        message = "No hand available to sort",
        name = BB_ERROR_NAMES.NOT_ALLOWED,
      })
      return
    end

    G.hand:sort(method)

    G.E_MANAGER:add_event(Event({
      trigger = "condition",
      blocking = false,
      func = function()
        if G.STATE == G.STATES.SELECTING_HAND and G.hand ~= nil then
          sendDebugMessage("Return sort()", "BB.ENDPOINTS")
          send_response(BB_GAMESTATE.get_gamestate())
          return true
        end
        return false
      end,
    }))
  end,
}
