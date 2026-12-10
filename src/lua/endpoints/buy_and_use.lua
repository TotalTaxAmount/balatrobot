-- src/lua/endpoints/buy_and_use.lua

-- ==========================================================================
-- Buy And Use Endpoint Params
-- ==========================================================================

---@class Request.Endpoint.BuyAndUse.Params
---@field card integer 0-based index of consumable card to buy and use

-- ==========================================================================
-- Buy And Use Endpoint
-- ==========================================================================

---@type Endpoint
return {

  name = "buy_and_use",

  description = "Buy a targetless consumable card and use it immediately",

  schema = {
    card = {
      type = "integer",
      required = true,
      description = "0-based index of consumable card to buy and use",
    },
  },

  requires_state = { G.STATES.SHOP },

  ---@param args Request.Endpoint.BuyAndUse.Params
  ---@param send_response fun(response: Response.Endpoint)
  execute = function(args, send_response)
    sendDebugMessage("Init buy_and_use()", "BB.ENDPOINTS")
    local gamestate = BB_GAMESTATE.get_gamestate()
    local pos = args.card + 1
    local card = gamestate.shop.cards[pos]
    if not card then
      send_response({
        message = "Card index out of range. Index: " .. args.card,
        name = BB_ERROR_NAMES.BAD_REQUEST,
      })
      return
    end
    if card.set ~= "PLANET" and card.set ~= "SPECTRAL" and card.set ~= "TAROT" then
      send_response({
        message = "Buy and use requires a consumable card",
        name = BB_ERROR_NAMES.BAD_REQUEST,
      })
      return
    end
    if card.cost.buy > 0 and card.cost.buy > (G.GAME.dollars - G.GAME.bankrupt_at) then
      send_response({
        message = "Card is not affordable. Cost: " .. card.cost.buy,
        name = BB_ERROR_NAMES.BAD_REQUEST,
      })
      return
    end

    local buy_and_use = G.shop_jokers.cards[pos]
      and G.shop_jokers.cards[pos].children
      and G.shop_jokers.cards[pos].children.buy_and_use_button
      and G.shop_jokers.cards[pos].children.buy_and_use_button.definition
    if not buy_and_use then
      send_response({
        message = "No buy and use button found for card",
        name = BB_ERROR_NAMES.NOT_ALLOWED,
      })
      return
    end

    local initial_shop_count = gamestate.shop.count
    G.FUNCS.buy_from_shop(buy_and_use)

    G.E_MANAGER:add_event(Event({
      trigger = "condition",
      blocking = false,
      func = function()
        local shop_count = G.shop_jokers
          and G.shop_jokers.config
          and G.shop_jokers.config.card_count
          or 0
        if shop_count == initial_shop_count - 1 and G.STATE == G.STATES.SHOP then
          sendDebugMessage("Return buy_and_use()", "BB.ENDPOINTS")
          send_response(BB_GAMESTATE.get_gamestate())
          return true
        end
        return false
      end,
    }))
  end,
}
