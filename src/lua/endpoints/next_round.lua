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
    local shop_seen_at = nil
    local wait_since = nil
    local wait_logged = false

    local function respond()
      if responded then return end
      responded = true
      send_response(BB_GAMESTATE.get_gamestate())
    end

    -- The `base` queue also holds long-lived `immediate` events that never
    -- complete (e.g. the background-spin animation). The shop's entrance
    -- callback uses `after`, so wait for delayed events only.
    local WAIT_TIMEOUT = 5
    local function pending_delayed_event(exclude)
      for _, event in ipairs(G.E_MANAGER.queues.base or {}) do
        if
          event ~= exclude
          and not event.complete
          and (event.trigger == "after" or event.trigger == "before")
        then
          return event
        end
      end
      return nil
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
          shop_seen_at = nil
          return false
        end

        -- `toggle_shop` nils `G.shop` after 0.5s while the shop entrance
        -- callback still indexes it. Give that callback a moment to run, then
        -- wait for any remaining delayed shop events before leaving.
        shop_seen_at = shop_seen_at or G.TIMERS.REAL
        if G.TIMERS.REAL - shop_seen_at < 0.2 then
          return false
        end
        local pending = pending_delayed_event(leave_event)
        if pending then
          wait_since = wait_since or G.TIMERS.REAL
          local waited = G.TIMERS.REAL - wait_since
          if not wait_logged and waited > 3 then
            wait_logged = true
            sendDebugMessage(
              "next_round waiting for shop event: trigger=" .. tostring(pending.trigger),
              "BB.ENDPOINTS"
            )
          end
          if waited < WAIT_TIMEOUT then
            return false
          end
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
