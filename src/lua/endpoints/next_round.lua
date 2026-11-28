-- src/lua/endpoints/next_round.lua

-- ==========================================================================
-- NextRound Endpoint Params
-- ==========================================================================

---@class Request.Endpoint.NextRound.Params

-- ==========================================================================
-- NextRound Endpoint
-- ==========================================================================

---@type Endpoint
return {

  name = "next_round",

  description = "Leave the shop and advance to blind selection",

  schema = {},

  requires_state = { G.STATES.SHOP },

  ---@param _ Request.Endpoint.NextRound.Params
  ---@param send_response fun(response: Response.Endpoint)
  execute = function(_, send_response)
    sendDebugMessage("Init next_round()", "BB.ENDPOINTS")

    local responded = false
    local leaving = false
    local wait_since = nil
    local wait_logged = false

    local function respond()
      if responded then return end
      responded = true
      send_response(BB_GAMESTATE.get_gamestate())
    end

    -- Only the `base` queue holds the shop's entrance callbacks. Those
    -- callbacks index `G.shop`, and `toggle_shop` nils it out after 0.5s;
    -- calling it while they are still pending crashes the game with
    -- "attempt to index field 'shop' (a nil value)".
    local function base_queue_idle(exclude)
      for _, event in ipairs(G.E_MANAGER.queues.base or {}) do
        if event ~= exclude and not event.complete then
          return false, event
        end
      end
      return true
    end

    local leave_event
    leave_event = Event({
      trigger = "condition",
      blocking = false,
      created_on_pause = true,
      func = function()
        if responded then return true end

        if leaving then
          -- Wait for BLIND_SELECT and its UI to be fully initialized.
          if G.STATE == G.STATES.BLIND_SELECT then
            if not G.blind_select_opts then
              return false
            end
            local blind_key = string.lower(G.GAME.blind_on_deck)
            local blind_pane = G.blind_select_opts[blind_key]
            if not blind_pane then
              return false
            end
            local select_button = blind_pane:get_UIE_by_ID("select_blind_button")
            if not select_button then
              return false
            end
            sendDebugMessage("Return next_round() - reached BLIND_SELECT state", "BB.ENDPOINTS")
            respond()
            return true
          end
          -- Unexpected state during the transition: report rather than hang.
          if G.STATE ~= G.STATES.SHOP then
            respond()
            return true
          end
          return false
        end

        if G.STATE ~= G.STATES.SHOP then
          -- Already left the shop (manually or via a previous action).
          respond()
          return true
        end

        -- The shop may still be under construction right after a cash-out.
        if not G.shop or not G.STATE_COMPLETE or G.CONTROLLER.locked then
          return false
        end

        local idle, pending = base_queue_idle(leave_event)
        if not idle then
          wait_since = wait_since or G.TIMERS.REAL
          if not wait_logged and G.TIMERS.REAL - wait_since > 3 then
            wait_logged = true
            sendDebugMessage(
              "next_round waiting for shop event: trigger="
                .. tostring(pending and pending.trigger),
              "BB.ENDPOINTS"
            )
          end
          return false
        end
        wait_since = nil
        G.FUNCS.toggle_shop({})
        leaving = true
        return false
      end,
    })
    G.E_MANAGER:add_event(leave_event)
  end,
}
