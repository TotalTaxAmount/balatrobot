-- src/lua/endpoints/cash_out.lua

-- ==========================================================================
-- CashOut Endpoint Params
-- ==========================================================================

---@class Request.Endpoint.CashOut.Params

-- ==========================================================================
-- CashOut Endpoint
-- ==========================================================================

---@type Endpoint
return {

  name = "cash_out",

  description = "Cash out and collect round rewards",

  schema = {},

  requires_state = { G.STATES.ROUND_EVAL },

  ---@param _ Request.Endpoint.CashOut.Params
  ---@param send_response fun(response: Response.Endpoint)
  execute = function(_, send_response)
    sendDebugMessage("Init cash_out()", "BB.ENDPOINTS")

    local responded = false
    local cash_started = false
    local wait_since = nil
    local wait_logged = false
    local function respond()
      if responded then return end
      responded = true
      send_response(BB_GAMESTATE.get_gamestate())
    end

    -- Only the `base` queue holds the round-evaluation row/animation
    -- callbacks. The unlock/achievement/tutorial/other queues can stay
    -- pending for seconds (or until the player dismisses an overlay), and
    -- waiting on them here left the endpoint hanging on the cash-out screen.
    local function base_queue_idle(exclude)
      for _, event in ipairs(G.E_MANAGER.queues.base or {}) do
        if event ~= exclude and not event.complete then
          return false, event
        end
      end
      return true
    end

    -- Wait for the round-evaluation UI to finish its row/dollar callbacks
    -- before calling cash_out. Removing G.round_eval while those events are
    -- pending makes them index a nil G.round_eval and crash. Also wait for the
    -- shop after the cash-out so an empty shop cannot hang the endpoint.
    local cash_event
    cash_event = Event({
      trigger = "condition",
      blocking = false,
      created_on_pause = true,
      func = function()
        if responded then return true end
        if cash_started then
          -- The cash-out is in flight. Wait for the shop to be built and for
          -- its entrance callbacks to finish so the returned state contains
          -- the stocked shop (and `next_round` cannot race those callbacks).
          if G.STATE == G.STATES.SHOP then
            if G.STATE_COMPLETE and base_queue_idle(cash_event) then
              sendDebugMessage("Return cash_out() - reached SHOP state", "BB.ENDPOINTS")
              respond()
              return true
            end
            return false
          end
          if G.STATE == G.STATES.ROUND_EVAL then
            -- Still transitioning out of round eval.
            return false
          end
          -- The user or another action advanced past the shop.
          respond()
          return true
        end
        if G.STATE ~= G.STATES.ROUND_EVAL then
          -- The user or a previous action already advanced past round eval.
          respond()
          return true
        end
        if not G.round_eval or not G.STATE_COMPLETE or G.CONTROLLER.locked then
          return false
        end
        local idle, pending = base_queue_idle(cash_event)
        if not idle then
          wait_since = wait_since or G.TIMERS.REAL
          if not wait_logged and G.TIMERS.REAL - wait_since > 3 then
            wait_logged = true
            sendDebugMessage(
              "cash_out waiting for round-eval event: trigger="
                .. tostring(pending and pending.trigger),
              "BB.ENDPOINTS"
            )
          end
          return false
        end
        wait_since = nil
        G.FUNCS.cash_out({ config = {} })
        cash_started = true
        return false
      end,
    })
    G.E_MANAGER:add_event(cash_event)
  end,
}
