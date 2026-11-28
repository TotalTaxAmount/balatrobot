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
    local shop_wait_since = nil
    local wait_logged = false
    local function respond()
      if responded then return end
      responded = true
      send_response(BB_GAMESTATE.get_gamestate())
    end

    -- The `base` queue also holds long-lived `immediate` events that never
    -- complete (e.g. the background-spin animation added by
    -- `Game:start_run`). Only the round-evaluation row callbacks use
    -- `after`/`before`, so wait for those and ignore everything else. The
    -- timeout keeps a stuck callback from wedging the single-client server.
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

    -- `evaluate_round` builds the rows asynchronously. The blind row is
    -- always added first; once it exists the remaining row callbacks (and the
    -- cash-out button) are queued and covered by the delayed-event wait below.
    local function round_eval_rows_ready()
      if not G.round_eval then
        return false
      end
      return G.round_eval:get_UIE_by_ID("dollar_blind1") ~= nil
    end

    -- Wait for the round-evaluation UI to finish its row/dollar callbacks
    -- before calling cash_out. Removing G.round_eval while those events are
    -- pending makes them index a nil G.round_eval and crash.
    local cash_event
    cash_event = Event({
      trigger = "condition",
      blocking = false,
      created_on_pause = true,
      func = function()
        if responded then return true end
        if cash_started then
          if G.STATE == G.STATES.SHOP then
            if G.STATE_COMPLETE then
              -- Let the shop entrance callbacks run so the returned state
              -- contains the stocked shop.
              local pending = pending_delayed_event(cash_event)
              if not pending then
                sendDebugMessage("Return cash_out() - reached SHOP state", "BB.ENDPOINTS")
                respond()
                return true
              end
              shop_wait_since = shop_wait_since or G.TIMERS.REAL
              if G.TIMERS.REAL - shop_wait_since >= WAIT_TIMEOUT then
                sendDebugMessage("Return cash_out() - reached SHOP state", "BB.ENDPOINTS")
                respond()
                return true
              end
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
        if not round_eval_rows_ready() then
          return false
        end
        local pending = pending_delayed_event(cash_event)
        if pending then
          wait_since = wait_since or G.TIMERS.REAL
          local waited = G.TIMERS.REAL - wait_since
          if not wait_logged and waited > 3 then
            wait_logged = true
            sendDebugMessage(
              "cash_out waiting for round-eval event: trigger=" .. tostring(pending.trigger),
              "BB.ENDPOINTS"
            )
          end
          if waited < WAIT_TIMEOUT then
            return false
          end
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
